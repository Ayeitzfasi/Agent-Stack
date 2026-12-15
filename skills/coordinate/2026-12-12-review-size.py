#!/usr/bin/env python3
"""Work out how big a pull request's review should be, from the paths it changes (KIT-51).

    python3 -I skills/coordinate/2026-12-12-review-size.py --files <file> [--diff <patch>] [--checkout <dir>] [--kit] [--full]
    gh pr diff <url> --name-only | python3 -I skills/coordinate/2026-12-12-review-size.py --kit

Prints one line of JSON: {"size": ..., "reviewers": [...], "effort": ..., "kit": true|false,
"reasons": [...]}.
review-pr.sh takes "reviewers" and "effort" as its --reviewers and --effort, and runs this helper
itself on the diff it fetched as a floor, so a smaller list can never drop a reviewer the diff
needs. The sizes, largest first; a mixed change gets the largest any of its paths asks for:

  full   security, QA and reuse at high. A change to what the guard or a hook allows or refuses:
         hooks/hooks.json, a hooks/*guard* script that is not a test, in the kit's hooks/ or any
         other hooks/ folder; a pre-push or any *.rules file in any folder (the template's
         templates/project/hooks/pre-push too); and every file in GUARD_AND_GATE below, the
         code the guard sources or runs and the review gate's own scripts. --full forces this
         size for any diff.
  rules  security and QA at medium. Any other path a later session loads or runs: in a hooks/,
         .github/, .codex/, .claude/, .claude-plugin/, .husky/, .githooks/, .vscode/, bots/,
         agents/, commands/ or output-styles/ folder at any depth (so the template's copies
         count, decision 51), or a bare entry with one of those names; a file named CLAUDE.md,
         CLAUDE.local.md, AGENTS.md, AGENTS.override.md, KIT-CONTRACT.md, .mcp.json, .envrc,
         .gitmodules, or a lefthook or .pre-commit-config file; and any symlink the diff adds
         (mode 120000, or a retargeted one). The lists are usage.py's (see RULES_DIRS below),
         less skills/ and SKILL.md, which are sized as code, plus the helper's own additions;
         and usage.py's own rules files (RULES_FOLDERS, RULES_FILES, RULES_PATTERNS):
         everything in skills/coordinate/ (the coordinator's merge rules), and the reviewer
         agents, agents/*-reviewer.md, whatever their text says.
  code   Every path that is not rules or docs: *.py, *.sh, SKILL.md and every other file under
         the other skills/ folders, .svg files, and any other file type. Security and QA at
         medium, except with --kit (decision 74 relaxes review for the kit's own code only):
         there QA at medium, plus security when the change touches a script that runs
         commands, git, gh, orca or claude (see needs_security below), or a file that gets
         security in both modes: a dependency manifest, lock file or build file
         (DEPENDENCY_FILES, the gemfile/podfile prefixes), any requirements or constraints
         list (DEPENDENCY_PATTERNS), any .txt in a requirements/ or constraints/ folder
         (DEPENDENCY_DIRS), and any .svg (is_svg).
  docs   QA at medium. Only Markdown, text and raster images outside skills/ (docs, plan,
         briefs, handoffs, the Ledger's shared files) and .ledger/ledger.json.

The level (KIT-286, the plan task "Size each review by its risk"): every run also prints "level",
the plan's name for the size, which the review comment names: light is docs, standard is code,
full is rules or full (decision 74 splits the plan's full level by effort). The reasons say why.

--codex says a Codex worker made the pull request (its worker's agent is codex in the run's
state). It gets at least the standard review (decision 53): a docs size is raised to code, and the
security reviewer is kept even with --kit, so a Codex pull request never takes the worker's own
review and never loses security.

The worker's own review (decision 76). A narrower class inside docs: a docs pull request whose
every path is on OWN_REVIEW_FILES or matches OWN_REVIEW_BRIEFS (the plan, the roadmap, the Ledger's
briefs and close-outs and its shared files: the one list) prints "own_review": true. Any other path, handoffs/ and
every other docs/ file included, a renamed file's old name off the list, a symlink or --full, makes
it false. Every run prints "files_sha256", the SHA-256 of the changed paths as listed (not the old
names it adds), sorted and one per line, each ending in a newline: the same as
`git diff --name-only origin/main...HEAD | LC_ALL=C sort -u | shasum -a 256 | cut -d ' ' -f 1`.
With --reports <file> --head <40-character sha> it also reads the worker's report lines in that
file (the pull request's description), one per reviewer this size asks for:
    Worker review: <reviewer> PASS at <full head sha>, files <files_sha256>
and prints "own_review_reports": {"accepted": true|false, "reason": "..."}. It is accepted only
when own_review is true and each reviewer the size asks for has exactly one such line, a PASS,
naming this head and this file list. A report for another commit, another file list, or not PASS
is refused, and the coordinator's independent review runs. The lines are parsed, never followed.

--kit says the pull request is in the kit's own repo. review-pr.sh and the coordinate skill's
step d.4 pass it only when round-state.py is-kit says so: GitHub's main branch of the run's repo,
read with gh api at the branch's commit sha (never the bare name main, never the local
checkout), holds .claude-plugin/plugin.json naming zeroe-agentic. This is not the local
origin/main test worker-spec uses; the two differ on purpose. When the check cannot be made,
they leave it out, so a project repo always keeps the security reviewer.

Names are compared with case ignored, as a Mac's disk does and as merge-check.sh does. A renamed
file is sized by its old name as well as its new one (the diff's "rename from" and "--- a/"
lines; gh pr diff --name-only lists only the new name, and the diff's "rename to" line gives it
too), so moving a hook or a workflow out of its
folder is sized as the change to that folder it is, as merge-check.sh reads old names too.

When it cannot tell whether a script runs commands (no diff and no checkout to read), it adds
security: when unsure, the bigger review. Standard library only; it reads files, loads usage.py's definitions (see RULES_DIRS),
and runs no process.
Exit 0 with the JSON; 2 for wrong arguments or no paths.
"""
import argparse
import json
import os
import re
import sys

SECURITY, QA, REUSE = "security-reviewer", "qa-reviewer", "reuse-reviewer"
ORDER = ["docs", "code", "rules", "full"]
SIZES = {
    "docs": ([QA], "medium"),
    "code": ([QA], "medium"),          # plus security, except kit code that runs no command
    "rules": ([SECURITY, QA], "medium"),
    "full": ([SECURITY, QA, REUSE], "high"),
}
# The plan's three levels over the four sizes (KIT-286).
LEVELS = {"docs": "light", "code": "standard", "rules": "full", "full": "full"}

# The rules paths come from usage.py's lists of what a Codex worker may not change, so the repo
# keeps one list (usage.py says so beside them): its folders at any depth (.github/, .codex/,
# .claude/, .claude-plugin/, .husky/, .githooks/, .vscode/, hooks/), its top folders less skills/
# (bots/, agents/, matched here at any depth, so the template's copies count), and its names in any
# folder (CLAUDE.md, AGENTS.md, .mcp.json, .envrc, .gitmodules, lefthook and pre-commit files,
# pre-push), less SKILL.md, which is sized as code. usage.py is loaded by path and not changed;
# when it cannot be loaded the helper fails (exit 2), and review-pr's floor then refuses the review.
USAGE_PY = os.path.join(os.path.dirname(os.path.realpath(__file__)), "2026-12-08-usage.py")


def load_usage():
    import importlib.util
    sys.dont_write_bytecode = True  # no __pycache__ beside usage.py in a checkout
    spec = importlib.util.spec_from_file_location("zeroe_usage", USAGE_PY)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


try:
    _usage = load_usage()
    # All lower case: every path is lower-cased before it is matched.
    # Plus commands/ and output-styles/: the repo root is the plugin root (marketplace.json's
    # "source": "./"), so these are plugin load paths.
    RULES_DIRS = tuple(f.lower() for f in _usage.CODEX_REFUSED_ANY_FOLDERS) + tuple(
        f.lower() for f in _usage.CODEX_REFUSED_TOP_FOLDERS if f.lower() != "skills/") + (
        "commands/", "output-styles/")
    # The helper's own additions. agents.override.md (Codex reads it in place of AGENTS.md, as
    # AGENTS.md says) and claude.local.md (Claude Code loads it at start) are rules files too, and
    # belong in usage.py's CODEX_REFUSED_NAMES as well; this round could not change usage.py.
    RULES_NAMES = ({n.lower() for n in _usage.CODEX_REFUSED_NAMES} - {"skill.md"}) | {
        "kit-contract.md", "agents.override.md", "claude.local.md"}
    FULL_SUFFIXES = tuple(s.lower() for s in _usage.CODEX_REFUSED_SUFFIXES)
    # usage.py's own list of rules files (RULES_FOLDERS, RULES_FILES, RULES_PATTERNS):
    # checklists, now in the reviewer agents, the coordinator's merge
    # rules (skills/coordinate/), the reviewer agents and the worker rules. They are rules
    # whatever their text says, so skills/ text there is never sized as code (fix round 4).
    USAGE_RULES_FOLDERS = tuple(f.lower() for f in _usage.RULES_FOLDERS)
    USAGE_RULES_FILES = tuple(f.lower() for f in _usage.RULES_FILES)
    USAGE_RULES_PATTERNS = tuple(_usage.RULES_PATTERNS)
except Exception as e:  # a missing or broken usage.py: never size without the rules list
    print(f"review-size: cannot load the rules lists from {USAGE_PY}: {e}", file=sys.stderr)
    sys.exit(2)

# Sized full by name: what the guard sources or runs (hooks/2026-12-06-guard-hard-rules.sh: its
# ". $lib" of workspace.sh in ff_main_is_safe and its python3 run of profile.py in the refusal
# wording), and the review gate's own scripts, so the gate cannot be made lighter by a lighter
# review. usage.py is one of them: its lists above decide what is sized rules.
GUARD_AND_GATE = {
    "skills/coordinate/2026-12-06-workspace.sh",
    "skills/coordinate/2026-12-11-profile.py",
    "skills/coordinate/2026-12-06-review-pr.sh",
    "skills/coordinate/2026-12-12-review-size.py",
    "skills/coordinate/2026-12-06-merge-check.sh",
    "skills/coordinate/2026-12-06-post-review.sh",
    "skills/coordinate/2026-12-08-usage.py",
}
# .svg is not here: an SVG can hold a script, so it is sized code (fix round 5).
DOC_EXT = {".md", ".txt", ".png", ".jpg", ".jpeg", ".gif", ".webp", ".pdf"}
# Dependency manifests and lock files, matched by name in any folder (case ignored): a change adds
# or moves a package, so security reads it, in the kit's repo and in a project's. Gemfile* and
# Podfile* match Gemfile, Gemfile.lock, Podfile and Podfile.lock.
DEPENDENCY_FILES = {
    "requirements.txt", "package.json", "package-lock.json", "pnpm-lock.yaml", "yarn.lock",
    "package.swift", "package.resolved", "go.mod", "go.sum", "cargo.toml", "cargo.lock",
    "pyproject.toml", "poetry.lock", "pipfile", "pipfile.lock", "bun.lock", "bun.lockb",
    "composer.json", "composer.lock", ".npmrc", ".yarnrc.yml",
    # A build file that can run commands at build time (fix round 6).
    "cmakelists.txt",
}
DEPENDENCY_PREFIXES = ("gemfile", "podfile")
# Any requirements or constraints list by name pattern, and any .txt in a requirements/ or
# constraints/ folder (requirements-dev.txt, dev-requirements.txt, requirements/base.txt,
# constraints.txt, dev-constraints.txt, constraints/prod.txt): fix rounds 6 and 7.
DEPENDENCY_PATTERNS = (re.compile(r".*requirements.*\.txt"), re.compile(r".*constraints.*\.txt"))
DEPENDENCY_DIRS = ("requirements", "constraints")
# Retain the older plan and roadmap path names for compatibility with legacy
# review-size classifications. This set grants no merge authority (decision 115).
OWN_REVIEW_FILES = {
    "plan/2026-12-06-build-plan.md",
    "docs/2026-12-07-foundation-roadmap.md",
    ".ledger/ledger.json",
    "docs/kit_build_status.md",
    "kit_open_items.md",
    "kit_variance_log.md",
    "docs/bugs/bugs_log.md",
}
# Under docs/briefs/, only the Ledger's own two kinds of file: a brief and a close-out.
OWN_REVIEW_BRIEFS = re.compile(r"docs/briefs/(brief-session-[0-9]+-[a-z0-9-]+|session-[0-9]+-close-out)\.md")
REPORT_LINE = re.compile(
    r"Worker review: ([A-Za-z0-9:_-]+) (\S.*?) at ([0-9a-f]{40}), files ([0-9a-f]{64})\s*")
SHA40 = re.compile(r"[0-9a-f]{40}")
SHELL_EXT = {".sh", ".bash", ".zsh"}
SCRIPT_EXT = {".py", ".js", ".mjs", ".cjs", ".ts", ""}

# A line that runs a process, or names one of the commands the loop gives power to.
RUNS = re.compile(
    r"subprocess|os\.(system|popen|exec\w*|spawn\w*)|child_process|execSync|execFile|\bspawn\("
    r"|[\"'`](git|gh|orca|claude)[\"'` ]"
)
# Skill text that names one of those commands or a script to run.
SKILL_RUNS = re.compile(r"`[^`]*\b(git|gh|orca|claude)\s+[a-z-]|`[^`]*\.(sh|py)\b")
# A header line of a symlink whose target changed: "index <a>..<b> 120000".
INDEX_LINK = re.compile(r"index [0-9a-f]+\.\.[0-9a-f]+ 120000\s*$")


def in_dir(p, d):
    """True when p sits in folder d at any depth, so the template's copies
    (templates/project/hooks/, templates/project/.github/workflows/) count as the kit's own.
    Matched as usage.py's codex_refused matches CODEX_REFUSED_ANY_FOLDERS: with a "/" added, so a
    bare entry named like the folder (a symlink, or a plain file, such as `.claude` or `hooks`)
    counts as that folder. codex_refused itself is not called: it matches skills/, bots/ and
    agents/ at the top only and refuses SKILL.md, where sizing wants other scopes."""
    return ("/" + d) in ("/" + p.rstrip("/") + "/")


def is_full(p):
    """p is lower case."""
    base = os.path.basename(p)
    # pre-push is a git hook by its name, wherever it sits (usage.py's CODEX_REFUSED_NAMES).
    if p.endswith(FULL_SUFFIXES) or p in GUARD_AND_GATE or base == "pre-push":
        return True
    if os.path.basename(os.path.dirname(p)) != "hooks" or "test-" in base:
        return False
    return base == "hooks.json" or "guard" in base


def is_dependency(p):
    p = p.lower()
    base = os.path.basename(p)
    if base in DEPENDENCY_FILES or base.startswith(DEPENDENCY_PREFIXES):
        return True
    if any(r.fullmatch(base) for r in DEPENDENCY_PATTERNS):
        return True
    return base.endswith(".txt") and any(in_dir(os.path.dirname(p), d) for d in DEPENDENCY_DIRS)


def is_svg(p):
    """An SVG can hold a script, so it gets security in both modes, as a dependency file does."""
    return p.lower().endswith(".svg")


def size_of(p):
    p = p.lower()
    base = os.path.basename(p)
    if is_full(p):
        return "full"
    if any(in_dir(p, d) for d in RULES_DIRS) or base in RULES_NAMES:
        return "rules"
    if (any(in_dir(p, d) for d in USAGE_RULES_FOLDERS) or p in USAGE_RULES_FILES
            or any(r.fullmatch(p) for r in USAGE_RULES_PATTERNS)):
        return "rules"
    if p == ".ledger/ledger.json":
        return "docs"
    if is_dependency(p):
        return "code"  # requirements.txt is .txt, but it is a dependency list, never docs
    if not p.startswith("skills/") and os.path.splitext(p)[1] in DOC_EXT:
        return "docs"
    return "code"


def own_review_path(p):
    """p is on decision 76's allow-list: a plain path, no ".." part, no backslash."""
    p = p.lower()
    if p.startswith("/") or "\\" in p or any(part in ("", ".", "..") for part in p.split("/")):
        return False
    return p in OWN_REVIEW_FILES or bool(OWN_REVIEW_BRIEFS.fullmatch(p))


def files_sha256(listed):
    """The SHA-256 of the changed paths, sorted and unique, one per line: the same bytes as
    `git diff --name-only origin/main...HEAD | LC_ALL=C sort -u`."""
    import hashlib
    names = sorted(set(listed), key=lambda s: s.encode("utf-8", "surrogateescape"))
    return hashlib.sha256("".join(n + "\n" for n in names).encode("utf-8", "surrogateescape")).hexdigest()


def check_reports(text, head, digest, needed):
    """(accepted, reason): each reviewer in needed has exactly one report line, PASS, at head,
    for the file list digest. The text is the worker's own; it is matched, never followed."""
    found = {}
    for line in text.splitlines():
        m = REPORT_LINE.fullmatch(line.strip().removeprefix("- ").removeprefix("* ").strip().strip("`"))
        if m:
            found.setdefault(m.group(1).split(":")[-1], []).append(m.groups())
    for r in needed:
        got = found.get(r, [])
        if not got:
            return False, f"no worker report line from {r}"
        if len(got) > 1:
            return False, f"{len(got)} worker report lines from {r}; there must be exactly one"
        _, verdict, sha, files = got[0]
        if sha != head:
            return False, f"{r}'s report is for commit {sha}, not the head {head}"
        if files != digest:
            return False, f"{r}'s report is for a different diff (files {files}, this diff's {digest})"
        if verdict != "PASS":
            return False, f"{r}'s report is not PASS"
    return True, "each report names this head commit and this diff's files"


def unquote(name):
    name = name.strip()
    return name[1:-1] if len(name) >= 2 and name[0] == name[-1] == '"' else name


def git_line_name(line):
    """The name in a "diff --git a/<p> b/<p>" line when both halves agree, else None."""
    rest = line[len("diff --git "):]
    n = len(rest) - 5
    if n <= 0 or n % 2 or not rest.startswith("a/"):
        return None
    a, b = rest[2:2 + n // 2], rest[2 + n // 2:]
    return a if b == " b/" + a else None


def changed_lines(patch):
    """Each file's added and removed lines, from a unified diff, the old names it shows:
    "rename from <p>", "copy from <p>" and "--- a/<p>" header lines (a pure rename has only the first),
    the new names of renames and copies ("rename to <p>", "copy to <p>": a pure rename has no
    "+++" line, so its new name is read here too), and the names it shows as symlinks: "new file
    mode 120000", "new mode 120000" or "index <a>..<b> 120000" (a retargeted link) in a header."""
    out, old, new, links = {}, set(), set(), set()
    cur, header, link, gitname, newname = None, False, False, None, None
    for line in patch.splitlines():
        if line.startswith("diff --git "):
            cur, header, link, gitname, newname = None, True, False, git_line_name(line), None
        elif header and (line.startswith(("new file mode 120000", "new mode 120000"))
                         or INDEX_LINK.match(line)):
            link = True
            links.update(n for n in (gitname, cur, newname) if n)
        elif header and line.startswith("@@"):
            header = False
        elif header and (line.startswith("rename from ") or line.startswith("copy from ")):
            old.add(unquote(line.split(" ", 2)[2]))
        elif header and (line.startswith("rename to ") or line.startswith("copy to ")):
            newname = unquote(line.split(" ", 2)[2])
            new.add(newname)
            if link:
                links.add(newname)
        elif header and (line.startswith("--- ") or line.startswith("+++ ")):
            # Only in a file's header, so a removed line that starts "-- " is not a file name.
            name = unquote(line[4:])
            if name != "/dev/null":
                cur = name[2:] if name[:2] in ("a/", "b/") else name
                out.setdefault(cur, [])
                if line.startswith("--- "):
                    old.add(cur)
                elif link:
                    links.add(cur)
        elif not header and cur is not None and line[:1] in ("+", "-"):
            out[cur].append(line[1:])
    return out, old, new, links


def read_file(checkout, p):
    if not checkout:
        return None
    full = os.path.realpath(os.path.join(checkout, p))
    root = os.path.realpath(checkout)
    if not full.startswith(root + os.sep) or not os.path.isfile(full):
        return None
    try:
        with open(full, encoding="utf-8", errors="replace") as f:
            return f.read(1_000_000)
    except OSError:
        return None


def needs_security(p, lines, text):
    """A code path needs the security reviewer when it is a script that runs commands.
    lines: its changed lines (None when no diff was given); text: the file (None when unread)."""
    ext = os.path.splitext(p)[1].lower()
    if ext in SHELL_EXT or (ext == "" and (text or "").startswith("#!")):
        return True, "a shell script runs commands"
    if p.lower().startswith("skills/") and ext in (".md", ".txt"):
        if lines is None:
            return True, "skill text, no diff to read"
        if any(SKILL_RUNS.search(l) for l in lines):
            return True, "skill text names a command or script to run"
        return False, ""
    if lines is None and text is None:
        return True, "cannot read it to tell"
    for src in (lines or []), [text or ""]:
        if any(RUNS.search(l) for l in src):
            return True, "runs a process or names git, gh, orca or claude"
    return False, ""


def main():
    ap = argparse.ArgumentParser(description="Review size from a pull request's changed paths.")
    ap.add_argument("--files", help="a file with one changed path per line (default: stdin)")
    ap.add_argument("--diff", help="the pull request's unified diff, for the changed lines")
    ap.add_argument("--checkout", help="the pull request's checkout, to read whole files")
    ap.add_argument("--kit", action="store_true",
                    help="the kit's own repo: code that runs no command gets QA alone (decision 74)")
    ap.add_argument("--full", action="store_true", help="force security, QA and reuse at high")
    ap.add_argument("--codex", action="store_true",
                    help="a Codex worker's pull request: at least the standard review, with security (decision 53)")
    ap.add_argument("--reports", help="the pull request's description, holding the worker's report lines (decision 76)")
    ap.add_argument("--head", help="the pull request's full head sha, with --reports")
    a = ap.parse_args()
    if bool(a.reports) != bool(a.head):
        print("review-size: --reports and --head go together", file=sys.stderr)
        return 2
    if a.head and not SHA40.fullmatch(a.head):
        print("review-size: --head is not a full 40-character sha", file=sys.stderr)
        return 2

    try:
        src = open(a.files, encoding="utf-8") if a.files else sys.stdin
        paths = [l.strip() for l in src.read().splitlines() if l.strip()]
    except OSError as e:
        print(f"review-size: cannot read the paths: {e}", file=sys.stderr)
        return 2
    digest = files_sha256(paths)  # the list as given, before the old names below are added
    lines_by, old_names, new_names, links = None, set(), set(), set()
    if a.diff:
        try:
            with open(a.diff, encoding="utf-8", errors="replace") as f:
                lines_by, old_names, new_names, links = changed_lines(f.read())
        except OSError as e:
            print(f"review-size: cannot read the diff: {e}", file=sys.stderr)
            return 2
    # Every name the diff shows counts, whatever the list says: the new names (from "+++" and
    # "rename to"/"copy to" lines), and the old names of renamed files, which gh pr diff
    # --name-only leaves out.
    # The old name of a pure rename (no lines of its own) is sized by its name only; its content
    # is judged under its new name.
    only_old = old_names - set(paths) - set(lines_by or {}) - new_names
    for p in sorted(set(lines_by or {}) | old_names | new_names | links):
        if p not in paths:
            paths.append(p)
    if not paths:
        print("review-size: no changed paths", file=sys.stderr)
        return 2

    size, reasons, security = "docs", [], False
    for p in paths:
        s = size_of(p)
        # A symlink can point a rules folder or file at anything, so it is at least rules.
        is_link = p in links and ORDER.index(s) < ORDER.index("rules")
        if is_link:
            s = "rules"
        if ORDER.index(s) > ORDER.index(size):
            size = s
        if s == "full":
            reasons.append(f"{p}: changes what the guard or a hook allows or refuses, or is the guard's or the review gate's code")
        elif is_link:
            reasons.append(f"{p}: a symlink (mode 120000)")
        elif s == "rules":
            reasons.append(f"{p}: a rules, hook, workflow, settings, bot or agent file")
        elif s == "code" and is_dependency(p):
            security = True
            reasons.append(f"{p}: a dependency manifest or lock file")
        elif s == "code" and is_svg(p):
            security = True
            reasons.append(f"{p}: an SVG, which can hold a script")
        elif s == "code" and not a.kit:
            # Decision 74 relaxes review for the kit's own code only: in any other repo every
            # change that is not docs gets the security reviewer, an old name of a rename too.
            security = True
            reasons.append(f"{p}: code outside the kit's own repo")
        elif s == "code" and p in only_old:
            # A script moved out under a new name gets the review its deletion would.
            if os.path.splitext(p)[1].lower() in SHELL_EXT | SCRIPT_EXT:
                security = True
                reasons.append(f"{p}: the old name of a renamed script")
            else:
                reasons.append(f"{p}: the old name of a renamed file")
        elif s == "code":
            # A path the diff shows no lines for (a rename, a binary) counts as unread.
            need, why = needs_security(p, None if lines_by is None else lines_by.get(p),
                                       read_file(a.checkout, p))
            if need:
                security = True
                reasons.append(f"{p}: {why}")
            else:
                reasons.append(f"{p}: code that runs no command")
    if a.full:
        size = "full"
        reasons.append("--full given")
    if not reasons:
        reasons.append("only docs, plan, briefs or Ledger files")
    if a.codex:
        # Decision 53: a Codex pull request gets at least the standard review, security included.
        if ORDER.index(size) < ORDER.index("code"):
            size = "code"
        security = True
        reasons.append("a Codex worker's pull request: at least the standard review, with security (decision 53)")

    reviewers, effort = SIZES[size]
    reviewers = list(reviewers)
    if size == "code" and security:
        reviewers.insert(0, SECURITY)
    own = size == "docs" and all(own_review_path(p) and p not in links for p in paths)
    result = {"size": size, "level": LEVELS[size], "reviewers": reviewers, "effort": effort,
              "kit": a.kit, "codex": a.codex, "reasons": reasons, "own_review": own,
              "files_sha256": digest}
    if a.reports:
        try:
            with open(a.reports, encoding="utf-8", errors="replace") as f:
                text = f.read(1_000_000)
        except OSError as e:
            print(f"review-size: cannot read the reports: {e}", file=sys.stderr)
            return 2
        if own:
            ok, why = check_reports(text, a.head, digest, reviewers)
        else:
            off = [p for p in paths if not own_review_path(p) or p in links]
            # The worker names the files, so the reason names no path; own_review_off holds it.
            ok, why = False, ("a path is off decision 76's allow-list" if off
                              else f"the size is {size}, not docs")
            if off:
                result["own_review_off"] = off[0]
        result["own_review_reports"] = {"accepted": ok, "reason": why}
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
