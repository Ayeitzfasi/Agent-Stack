#!/usr/bin/env python3
"""Read-only setup check for /adopt-repo and /new-project (decision 33, KIT-190, session 61).

It reports each piece of the loop's setup in a repo as present, missing or differs, and
lists the writes it would plan. It never writes anything: not in the repo, not in .git,
not anywhere else. The command's own text does each write, and only after the person's yes.

  python3 -I 2026-12-12-repo-setup-check.py check <repo> [--template DIR] [--screens auto|yes|no]
                                            [--remote] [--format table|json|both]
  python3 -I 2026-12-12-repo-setup-check.py mirror-pages <repo>
  python3 -I 2026-12-12-repo-setup-check.py overlap <repo> --pages <id>[,<id>...]

check         the pieces, the production hold, the planned writes and the person's steps.
mirror-pages  the Confluence page IDs the Ledger's mirror owns in this repo (decision 82):
              every ID under mirror.confluence in .ledger/ledger.json when the mirror is on.
overlap       which of the given page IDs (status-sync's list from the owner's profile) the
              mirror owns. status-sync drops those, so two writers never touch one page.

Exit 0 on success, 2 when it refuses (the path is not a folder, a bad option).
"""
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_TEMPLATE = os.path.normpath(os.path.join(HERE, "..", "..", "templates", "project"))

# Pieces with a row of their own; every other template file is in "template-files".
CLAUDE_MD = "CLAUDE.md"
README = "README.md"
PRE_PUSH = "hooks/pre-push"
ORCA_YAML = "orca.yaml"
WORKFLOW_DIR = ".github/workflows/"

WORKER_RULES_HEADING = "# Working rules"
LEDGER_HEADING = "## Project Ledger — rules of engagement"
# Match complete rules, not conditional bans, questions or a preference for PRs.
MAIN_ALLOWED = "Direct pushes to main are allowed"
MAIN_BANNED = re.compile(
    r"(?:(?:agents |workers )?(?:never|do not) push (?:directly )?to|no direct pushes to)"
    r" main(?: or (?:to )?prod)?(?: themselves| directly)?"
    r"|direct pushes to main are (?:forbidden|not allowed|prohibited)", re.IGNORECASE)
OLD_GUARD = (
    "| hooks/pre-push | Guard that stops a push to main or prod from this computer",
    "The pre-push guard refuses a direct push to main or to prod, so ",
    "Do it in this order: the guard refuses any push to main or prod, so ",
)
SCREEN_EXT = (".tsx", ".jsx", ".vue", ".svelte", ".html", ".css", ".scss", ".astro")
HOST_FILES = ("vercel.json", "netlify.toml", "wrangler.toml", "wrangler.json", "wrangler.jsonc",
              "fly.toml", "render.yaml", "app.yaml", "firebase.json", ".vercel")
DEPLOY_WORDS = re.compile(
    r"(\bdeploy\b|\bdeploys\b|\bdeployment\b|environment:\s*['\"]?production|vercel\s+.*--prod"
    r"|wrangler\s+(deploy|publish)|netlify\s+deploy|fly\s+deploy|firebase\s+deploy|gh-pages)",
    re.IGNORECASE)


def refuse(msg):
    sys.stderr.write("REFUSED: " + msg + "\n")
    sys.exit(2)


def git(repo, *args):
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_OPTIONAL_LOCKS="0")
    try:
        p = subprocess.run(["git", "-C", repo] + list(args), capture_output=True, text=True,
                           env=env, timeout=60)
    except (OSError, subprocess.TimeoutExpired):
        return 1, ""
    return p.returncode, p.stdout.strip()


def read_text(path):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return None


def read_bytes(path):
    try:
        with open(path, "rb") as f:
            return f.read()
    except OSError:
        return None


def inside(repo_real, path):
    """True when path, links followed, stays inside the repo."""
    real = os.path.realpath(path)
    return real == repo_real or real.startswith(repo_real + os.sep)


def file_state(repo, repo_real, rel, template):
    """present, missing or differs for one file, compared with the template's copy."""
    path = os.path.join(repo, rel)
    if not os.path.lexists(path):
        return "missing", ""
    if os.path.islink(path) or not inside(repo_real, path):
        return "differs", "a link; left as it is"
    if not os.path.isfile(path):
        return "differs", "not a file; left as it is"
    if template is None:
        return "present", ""
    if read_bytes(path) == read_bytes(os.path.join(template, rel)):
        return "present", ""
    return "differs", "the repo's own version; left as it is"


def template_files(template):
    out = []
    for root, dirs, files in os.walk(template):
        dirs.sort()
        for name in sorted(files):
            if name == ".DS_Store":
                continue
            rel = os.path.relpath(os.path.join(root, name), template).replace(os.sep, "/")
            out.append(rel)
    return out


def strip_comment(line):
    s = line.split(" #", 1)[0]
    return "" if s.lstrip().startswith("#") else s


def push_branches(text):
    """None when the workflow does not run on push; [] when it runs on every push;
    else the branch names its push trigger lists."""
    lines = [strip_comment(l).rstrip() for l in text.splitlines()]
    for l in lines:
        m = re.match(r"^\s*['\"]?on['\"]?:\s*(.+)$", l)
        if m:
            v = m.group(1).strip()
            if re.fullmatch(r"['\"]?push['\"]?", v) or re.search(r"\[.*\bpush\b.*\]", v):
                return []
    for i, l in enumerate(lines):
        m = re.match(r"^(\s*)-?\s*push:\s*(.*)$", l)
        if not m:
            continue
        indent = len(m.group(1))
        inline = m.group(2).strip()
        if inline and inline not in ("{}", "null", "~"):
            bm = re.search(r"branches:\s*\[([^\]]*)\]", inline)
            return [b.strip(" '\"") for b in bm.group(1).split(",")] if bm else []
        names, in_branches, b_indent = [], False, None
        for l2 in lines[i + 1:]:
            if not l2.strip():
                continue
            ind = len(l2) - len(l2.lstrip())
            if ind <= indent:
                break
            bm = re.match(r"^\s*branches:\s*(.*)$", l2)
            if bm:
                v = bm.group(1).strip()
                if v.startswith("["):
                    names += [b.strip(" '\"") for b in v.strip("[]").split(",") if b.strip()]
                    in_branches = False
                else:
                    in_branches, b_indent = True, ind
                continue
            if in_branches:
                im = re.match(r"^\s*-\s*(.+)$", l2)
                if im and ind > b_indent - 1:
                    names.append(im.group(1).strip(" '\""))
                    continue
                in_branches = False
        return names
    return None


def deploy_jobs_on_main(text):
    """True when a job with a deploy step can run on main: no job-level if, or an if that
    does not limit it to prod. With no jobs block, the whole file is read as one job."""
    lines = [strip_comment(l).rstrip() for l in text.splitlines()]
    start = next((i for i, l in enumerate(lines) if re.match(r"^jobs:\s*$", l)), None)
    if start is None:
        return bool(DEPLOY_WORDS.search("\n".join(lines)))
    jobs, cur, job_indent = [], None, None
    for l in lines[start + 1:]:
        if not l.strip():
            continue
        ind = len(l) - len(l.lstrip())
        if ind == 0:
            break
        if job_indent is None:
            job_indent = ind
        if ind == job_indent:
            cur = []
            jobs.append(cur)
        elif cur is not None:
            cur.append(l)
    for body in jobs:
        if not DEPLOY_WORDS.search("\n".join(body)):
            continue
        content = min((len(l) - len(l.lstrip()) for l in body), default=0)
        cond = next((l.split("if:", 1)[1] for l in body
                     if len(l) - len(l.lstrip()) == content and l.lstrip().startswith("if:")), "")
        if "prod" in cond and "main" not in cond:
            continue
        return True
    return False


def production_check(repo, repo_real):
    """deploys, no or unknown, with the evidence."""
    evidence, hosts = [], []
    wf_dir = os.path.join(repo, ".github", "workflows")
    if os.path.isdir(wf_dir) and inside(repo_real, wf_dir):
        for name in sorted(os.listdir(wf_dir)):
            if not name.endswith((".yml", ".yaml")):
                continue
            path = os.path.join(wf_dir, name)
            if os.path.islink(path) or not inside(repo_real, path):
                continue
            text = read_text(path) or ""
            branches = push_branches(text)
            if branches is None:
                continue
            on_main = branches == [] or any(b in ("main", "master", "*", "**") for b in branches)
            if on_main and deploy_jobs_on_main(text):
                evidence.append(".github/workflows/" + name + " deploys on a push to main")
    for h in HOST_FILES:
        if os.path.lexists(os.path.join(repo, h)):
            hosts.append(h)
    if evidence:
        return "deploys", evidence
    if hosts:
        return "unknown", ["host settings in " + ", ".join(hosts) +
                           " may deploy main from outside the repo"]
    return "no", ["no workflow deploys on a push to main, and no host settings file"]


def has_screens(repo, repo_real):
    rc, out = git(repo, "ls-files")
    names = out.splitlines() if rc == 0 else []
    if not names:
        for root, dirs, files in os.walk(repo):
            dirs[:] = [d for d in dirs if d not in (".git", "node_modules", "dist", "build")]
            names += [os.path.join(root, f) for f in files]
    return any(n.endswith(SCREEN_EXT) for n in names)


def branch_state(repo, remote):
    is_git = git(repo, "rev-parse", "--is-inside-work-tree")[1] == "true"
    found = {}
    remote_heads = None
    if is_git and remote:
        rc, out = git(repo, "ls-remote", "--heads", "origin")
        if rc == 0:
            remote_heads = {l.split("refs/heads/", 1)[1] for l in out.splitlines() if "refs/heads/" in l}
    for b in ("main", "prod"):
        local = is_git and git(repo, "rev-parse", "--verify", "--quiet", "refs/heads/" + b)[0] == 0
        if remote_heads is not None:
            on_remote = b in remote_heads
        else:
            on_remote = is_git and git(repo, "rev-parse", "--verify", "--quiet",
                                       "refs/remotes/origin/" + b)[0] == 0
        found[b] = {"local": bool(local), "remote": bool(on_remote)}
    has_origin = is_git and git(repo, "remote", "get-url", "origin")[0] == 0
    return is_git, has_origin, found


def mirror_info(repo, repo_real):
    path = os.path.join(repo, ".ledger", "ledger.json")
    if not os.path.lexists(path):
        return None, None, []
    if os.path.islink(path) or os.path.islink(os.path.dirname(path)) or not inside(repo_real, path):
        return "link", None, []
    try:
        data = json.loads(read_text(path) or "")
    except ValueError:
        return "unreadable", None, []
    mirror = data.get("mirror") if isinstance(data, dict) else None
    adapter = (mirror or {}).get("adapter", "none") if isinstance(mirror, dict) else "none"
    pages = []

    def walk(v):
        if isinstance(v, dict):
            for x in v.values():
                walk(x)
        elif isinstance(v, (str, int)) and str(v).strip():
            pages.append(str(v).strip())

    if adapter != "none" and isinstance(mirror, dict):
        walk(mirror.get("confluence", {}))
    return "ok", adapter, sorted(set(pages))


def row(piece, step, status, found, plan, you):
    return {"piece": piece, "step": step, "status": status, "found": found, "plan": plan,
            "you": you}


def policy_sentences(lines):
    """Keep the line number even for a rule at the end of a longer paragraph."""
    fenced = history = False
    for n, line in enumerate(lines, 1):
        if line.lstrip().startswith(("```", "~~~")):
            fenced = not fenced
            continue
        if fenced:
            continue
        if line.startswith("#"):
            history = line.lstrip("# ").lower() in ("history", "examples")
            continue
        if not history:
            rule = line.strip().lstrip("-* ").replace("`", "").rstrip(".")
            yield n, rule.split(". ")


def rule_findings(repo, repo_real, workflows, template):
    """Known starter wording only. Report locations, never propose a file overwrite."""
    markers = {
        CLAUDE_MD: ("Coordinator review: PASS", "The review runs them too",
                    "the coordinator's independent review", "then the reviewer agents above"),
        README: ("The coordinator merges it once the checks pass and an independent review",),
        ".github/dependabot.yml": ("scripts/check.sh runs on it, it is reviewed",),
        ".github/pull_request_template.md": ("- reuse-reviewer agent:", "- security-reviewer agent:",
                                             "- qa-reviewer agent:"),
        "playwright.config.ts": ("and the design reviewer reads them",),
    }
    for name in workflows:
        markers[name] = ("The coordinator merges a change to it after review", "and the design reviewer reads them")
    hits, bans = [], []
    allows_main = False
    for name, phrases in markers.items():
        state = file_state(repo, repo_real, name, None)[0]
        if state == "differs":
            continue
        lines = (read_text(os.path.join(repo, name)) or "").splitlines() if state == "present" else []
        append_rules = name == CLAUDE_MD and WORKER_RULES_HEADING not in lines
        in_rules = name != CLAUDE_MD or append_rules
        # Include rules that setup would copy or append, even before the first run.
        if append_rules or (name == README and state == "missing"):
            source = read_text(os.path.join(template, name)) or ""
            if name == CLAUDE_MD and state == "present":
                source = source.partition(WORKER_RULES_HEADING)[2]
            allows_main = allows_main or any(MAIN_ALLOWED in parts for _, parts in policy_sentences(source.splitlines()))
        if name in (CLAUDE_MD, README):
            for n, parts in policy_sentences(lines):
                allows_main = allows_main or MAIN_ALLOWED in parts
                if any(MAIN_BANNED.fullmatch(s) or s.startswith(OLD_GUARD) for s in parts):
                    bans.append("%s:%d" % (name, n))
        for n, line in enumerate(lines, 1):
            if name == CLAUDE_MD and line.startswith("#"):
                in_rules = line == WORKER_RULES_HEADING
                continue
            if in_rules and any(phrase in line for phrase in phrases):
                hits.append("%s:%d" % (name, n))
    return hits, bans if allows_main else []


def instruction_gaps(repo, repo_real, template):
    """Offer append-only changes for missing blocks. Hold ambiguous edits for review."""
    gaps = []
    for name in ("AGENTS.md", CLAUDE_MD):
        source = read_text(os.path.join(DEFAULT_TEMPLATE, name)) or ""
        marker = "<!-- jscpd:ignore-start — Agents load"
        expected = source.partition(marker)
        block = (expected[1] + expected[2] if name == CLAUDE_MD else source).strip()
        candidate = os.path.join(template, name)
        if not block or os.path.islink(candidate) or block not in (read_text(candidate) or ""):
            gaps.append((name, "review outdated template"))
            continue
        path = os.path.join(repo, name)
        if not os.path.lexists(path):
            continue  # copied by the starter plan
        if not inside(repo_real, path) or os.path.islink(path) or not os.path.isfile(path):
            gaps.append((name, "review link or special file"))
            continue
        text = read_text(path)
        if not text:
            gaps.append((name, "review empty or unreadable instructions"))
        elif name == "AGENTS.md":
            if block not in text:
                gaps.append((name, "review custom pointer" if "Core rules for every session" in text
                             else "append starter pointer"))
        elif block not in text:
            if "Core rules for every session" in text or "Zeroe core rules" in text:
                gaps.append((name, "review changed rules"))
            elif WORKER_RULES_HEADING in text.splitlines():
                gaps.append((name, "append core rules"))
            # Otherwise appending the whole worker section includes the rules.
    if os.path.lexists(os.path.join(repo, "AGENTS.override.md")):
        gaps.append(("AGENTS.override.md", "review active override"))
    return gaps


def check(repo, template, screens_opt, remote):
    repo_real = os.path.realpath(repo)
    rows, writes, person = [], [], []
    is_git, has_origin, br = branch_state(repo, remote)

    # 1. Template files (everything but the pieces with their own row).
    special = {CLAUDE_MD, PRE_PUSH, ORCA_YAML}
    starter = template_files(template)
    wfs = [f for f in starter if f.startswith(WORKFLOW_DIR)]
    outdated, conflicts = rule_findings(repo, repo_real, wfs, template)
    ok, adapter, pages = mirror_info(repo, repo_real)
    files = [f for f in starter if f not in special and not f.startswith(WORKFLOW_DIR)]
    states = {f: file_state(repo, repo_real, f, template) for f in files}
    missing = [f for f, s in states.items() if s[0] == "missing"]
    differs = [f for f, s in states.items() if s[0] == "differs"]
    append_readme = ok is None and file_state(repo, repo_real, README, None)[0] != "differs"
    present = len(files) - len(missing) - len(differs)
    status = "missing" if missing else ("differs" if differs else "present")
    found = "%d of %d starter files present, %d missing, %d the repo's own" % (
        present, len(files), len(missing), len(differs))
    if append_readme and README in differs:
        plan = ("Copy only the %d missing starter files." % len(missing) if missing else "Nothing to copy.")
        plan += " Keep existing files. See the Ledger row for the README.md append."
    elif missing:
        plan = "Copy the %d missing files from the template. The %d that differ stay as they are." % (
            len(missing), len(differs))
    else:
        plan = "Nothing to copy. Files that differ are the repo's own and stay as they are." if differs \
            else "Nothing: every starter file is there."
    for f in missing:
        writes.append({"piece": "template-files", "action": "copy", "path": f})
    r = row("template-files", "Starter files", status, found, plan, "Nothing")
    r["files"] = {f: s[0] for f, s in states.items()}
    rows.append(r)

    # 2. main and prod.
    def where(b):
        x = br[b]
        return "local and on GitHub" if x["local"] and x["remote"] else (
            "local only" if x["local"] else ("on GitHub only" if x["remote"] else "missing"))
    both_remote = br["main"]["remote"] and br["prod"]["remote"]
    found = "main: %s; prod: %s" % (where("main"), where("prod"))
    you, plan = "Nothing", "Nothing: both branches are on GitHub."
    if not is_git:
        found = "not a git repo yet"
        plan = "Make it a git repo on main and commit the starter files on a branch of their own."
        you = "Nothing yet"
        writes.append({"piece": "branches", "action": "git-init-main", "path": "."})
    if is_git and not br["main"]["remote"]:
        if br["main"]["local"]:
            plan = "main is not on GitHub. Confirm the production split before publishing the existing branch."
            you = "Run `git push -u origin main` in your own terminal"
            person.append({"piece": "branches", "action": "push-main", "command": "git push -u origin main"})
        else:
            plan = "There is no main branch. I change nothing here: renaming a default branch is your call."
            you = "Tell me which branch is main, or make main yourself"
            person.append({"piece": "branches", "action": "decide-main", "command": ""})
    if is_git and br["main"]["remote"] and not br["prod"]["remote"]:
        plan = "prod is missing. prod is what goes live, so a person makes it (decision 23); I never push it."
        you = "Run `git push origin main:prod` in your own terminal"
        person.append({"piece": "branches", "action": "push-prod", "command": "git push origin main:prod"})
    status = "present" if both_remote else "missing"
    rows.append(row("branches", "main and prod", status, found, plan, you))

    # 3. The pre-push hook and core.hooksPath.
    st, note = file_state(repo, repo_real, PRE_PUSH, template)
    hooks_path = git(repo, "config", "--get", "core.hooksPath")[1] if is_git else ""
    on = hooks_path in ("hooks", "./hooks", os.path.join(repo_real, "hooks"))
    found = "hooks/pre-push %s; core.hooksPath %s" % (
        {"present": "matches the template", "missing": "missing", "differs": "differs (" + note + ")"}[st],
        "is hooks" if on else ("is " + hooks_path if hooks_path else "not set"))
    plans = []
    if st == "missing":
        plans.append("Copy hooks/pre-push from the template.")
        writes.append({"piece": "pre-push-hook", "action": "copy", "path": PRE_PUSH})
    elif st == "differs":
        plans.append("Leave the repo's own hooks/pre-push as it is; check it refuses prod.")
    if not on and hooks_path:
        plans.append("core.hooksPath points elsewhere; I leave it and you decide.")
    elif not on:
        if both_remote:
            plans.append("Switch the guard on with `git config core.hooksPath hooks` (this checkout only).")
            writes.append({"piece": "pre-push-hook", "action": "set-hooks-path", "path": "hooks"})
        else:
            plans.append("Switch the guard on only once main and prod are on GitHub: it would refuse the initial prod push.")
    status = "present" if st == "present" and on else ("missing" if st == "missing" or not hooks_path else "differs")
    rows.append(row("pre-push-hook", "Pre-push guard", status, found,
                    " ".join(plans) or "Nothing: the guard is on.", "Nothing"))

    # 4. The Ledger.
    if ok is None:
        plan = ("Run `/zeroe-ledger bootstrap`. It creates the Ledger files, seeds each once "
                "from the repo and leaves the mirror off (decision 82).")
        writes.append({"piece": "ledger", "action": "zeroe-ledger-bootstrap", "path": ".ledger/ledger.json"})
        if append_readme:
            plan += ' It appends the "Where are we?" block to README.md and changes or removes nothing else there.'
            writes.append({"piece": "ledger", "action": "append", "path": README, "what": "Where are we?"})
        else:
            plan += " Leave README.md alone because it is a link or not a regular file."
        rows.append(row("ledger", "Ledger", "missing", "no .ledger/ledger.json", plan, "Nothing"))
    elif ok != "ok":
        rows.append(row("ledger", "Ledger", "differs", ".ledger/ledger.json is " + ok,
                        "Leave it as it is; I cannot read it safely.", "Look at .ledger/ledger.json"))
    elif adapter == "none":
        rows.append(row("ledger", "Ledger", "present", "Ledger set up, mirror off",
                        "Nothing.", "Nothing"))
    else:
        rows.append(row("ledger", "Ledger", "differs",
                        "Ledger set up, mirror on (%s), owning %d Confluence pages" % (adapter, len(pages)),
                        "Leave the mirror as it is. status-sync never writes the pages the mirror owns (decision 82).",
                        "Nothing, unless you want the mirror off"))

    # 5. CLAUDE.md lines.
    screens = has_screens(repo, repo_real) if screens_opt == "auto" else screens_opt == "yes"
    path = os.path.join(repo, CLAUDE_MD)
    if not os.path.lexists(path):
        rows.append(row("claude-md", "CLAUDE.md", "missing", "no CLAUDE.md",
                        "Copy the template's CLAUDE.md; the Ledger bootstrap adds its section.", "Fill in the Project blanks"))
        writes.append({"piece": "claude-md", "action": "copy", "path": CLAUDE_MD})
    elif os.path.islink(path) or not inside(repo_real, path):
        rows.append(row("claude-md", "CLAUDE.md", "differs", "CLAUDE.md is a link",
                        "Leave it as it is.", "Nothing"))
    else:
        text = read_text(path) or ""
        lines = text.splitlines()
        need = [("worker rules", WORKER_RULES_HEADING in lines)]
        need.append(("Ledger section", LEDGER_HEADING in lines))
        if screens:
            need.append(("Design system: line", any(l.lstrip("-* ").startswith("Design system:") for l in lines)))
            need.append(("super-designer rule", "super-designer" in text))
        lacking = [n for n, have in need if not have]
        found = "CLAUDE.md is there; " + ("has " + ", ".join(n for n, _ in need) if not lacking
                                         else "lacks " + ", ".join(lacking))
        if lacking:
            todo = [n for n in lacking if n != "Ledger section"]
            plan = "Append the missing parts at the end of CLAUDE.md; nothing in it is changed or removed."
            if "Ledger section" in lacking:
                plan += " The Ledger bootstrap adds its own section."
            for n in todo:
                writes.append({"piece": "claude-md", "action": "append", "path": CLAUDE_MD, "what": n})
            you = "Fill in the Design system line" if "Design system: line" in todo else "Nothing"
        else:
            plan, you = "Nothing.", "Nothing"
        stale = any(hit.startswith(CLAUDE_MD + ":") for hit in outdated)
        if stale:
            found += ". Old review instructions remain."
            plan = (plan + " " if lacking else "") + "See the proposed pull request below."
        rows.append(row("claude-md", "CLAUDE.md", "differs" if lacking or stale else "present", found, plan, you))

    gaps = instruction_gaps(repo, repo_real, template)
    if outdated or conflicts:
        gaps = [(name, "review conflicting rules" if action.startswith("append") else action)
                for name, action in gaps]
    # A conflicting or redirected entry point makes the pair unsafe to patch automatically.
    if any(action.startswith("review") for _, action in gaps):
        writes = [w for w in writes if w["path"] not in ("AGENTS.md", CLAUDE_MD)]
        gaps = [(name, "review instructions together" if action.startswith("append") else action)
                for name, action in gaps]
    for name, action in gaps:
        if action.startswith("append"):
            writes.append({"piece": "instructions", "action": "append", "path": name, "what": action[7:]})
        else:
            person.append({"piece": "instructions", "action": action, "path": name, "command": ""})

    # 6. orca.yaml.
    st, note = file_state(repo, repo_real, ORCA_YAML, template)
    plan = {"present": "Nothing.", "missing": "Copy orca.yaml from the template.",
            "differs": "Leave the repo's own orca.yaml as it is."}[st]
    if st == "missing":
        writes.append({"piece": "orca-yaml", "action": "copy", "path": ORCA_YAML})
    rows.append(row("orca-yaml", "orca.yaml", st,
                    {"present": "matches the template", "missing": "missing", "differs": "differs (" + note + ")"}[st],
                    plan, "Nothing"))

    # 7. The workflow.
    wst = {f: file_state(repo, repo_real, f, template)[0] for f in wfs}
    own_dir = os.path.join(repo, ".github", "workflows")
    own = sorted(n for n in os.listdir(own_dir) if n.endswith((".yml", ".yaml")) and
                 ".github/workflows/" + n not in wfs) if os.path.isdir(own_dir) else []
    if all(s == "present" for s in wst.values()):
        st, plan = "present", "Nothing."
    elif any(s == "missing" for s in wst.values()):
        st = "missing"
        plan = "Copy the template's workflow through a pull request. Follow merge-check after green CI."
        for f, s in wst.items():
            if s == "missing":
                writes.append({"piece": "workflow", "action": "copy", "path": f})
    else:
        st, plan = "differs", "Leave the repo's own copy as it is."
    found = ", ".join("%s %s" % (os.path.basename(f), s) for f, s in wst.items())
    if own:
        found += "; the repo's own workflows: " + ", ".join(own)
    rows.append(row("workflow", "Checks workflow", st, found, plan, "Nothing"))

    # The production hold (decision 23).
    deploy, evidence = production_check(repo, repo_real)
    hold = deploy in ("deploys", "unknown")
    hold_row = {
        "deploys_main": deploy, "hold": hold, "evidence": evidence,
        "plan": ("Agents do not merge into main until the owner agrees how to split main and prod (decision 23)."
                 if hold else "Agents may merge into main once the setup is done."),
        "you": ("Agree how to split it: main merged and checked, prod what goes live" if hold else "Nothing"),
    }
    if hold:
        person.append({"piece": "production", "action": "agree-split", "command": ""})
    if conflicts:
        person.append({"piece": "push-rules", "action": "resolve-push-conflict", "command": ""})

    counts = {"present": 0, "missing": 0, "differs": 0}
    for r in rows:
        counts[r["status"]] += 1
    return {"repo": repo_real, "template": template, "screens": screens, "git": is_git,
            "origin": has_origin, "pieces": rows, "counts": counts, "production": hold_row,
            "writes": writes, "instruction_gaps": gaps, "person_steps": person, "outdated_rules": outdated,
            **({"push_conflicts": conflicts} if conflicts else {})}


def cell(s):
    return str(s).replace("|", "\\|").replace("\n", " ")


def table(rep):
    out = ["| Step | What I found | What I'll do and why | What you need to do |",
           "|---|---|---|---|"]
    for r in rep["pieces"]:
        out.append("| %s | %s: %s | %s | %s |" % (cell(r["step"]), r["status"], cell(r["found"]),
                                                  cell(r["plan"]), cell(r["you"])))
    for name, action in rep["instruction_gaps"]:
        out.append("| Agent instructions | %s | %s | Resolve before work. Preserve custom text. |" %
                   (name, action))
    if rep.get("push_conflicts"):
        out.append("| Push rule conflict | %s | These lines forbid direct pushes to `main`. "
                   "The kit allows them. Leave both rules untouched. | Decide which rule applies. |" %
                   cell(", ".join(rep["push_conflicts"])))
    if rep["outdated_rules"]:
        out.append("| Old review rules | %s | Offer one pull request for these lines only. "
                   "Client repos stay read-only. | Review the proposed changes first |" %
                   cell(", ".join(rep["outdated_rules"])))
    p = rep["production"]
    out.append("| Does main deploy to production? | %s: %s | %s | %s |" % (
        p["deploys_main"], cell("; ".join(p["evidence"])), cell(p["plan"]), cell(p["you"])))
    c = rep["counts"]
    out.append("")
    out.append("Pieces: %d present, %d missing, %d differ. Planned writes: %d. Your steps: %d. Hold: %s." % (
        c["present"], c["missing"], c["differs"], len(rep["writes"]), len(rep["person_steps"]),
        "yes" if p["hold"] else "no"))
    return "\n".join(out)


def main(argv):
    if len(argv) < 2 or argv[0] not in ("check", "mirror-pages", "overlap"):
        refuse("usage: check <repo> [--template DIR] [--screens auto|yes|no] [--remote] "
               "[--format table|json|both] | mirror-pages <repo> | overlap <repo> --pages <ids>")
    mode, repo, rest = argv[0], argv[1], argv[2:]
    if not os.path.isdir(repo):
        refuse("not a folder: " + repo)
    opts = {"--template": DEFAULT_TEMPLATE, "--screens": "auto", "--format": "table", "--pages": ""}
    remote = False
    i = 0
    while i < len(rest):
        a = rest[i]
        if a == "--remote":
            remote = True
            i += 1
        elif a in opts and i + 1 < len(rest):
            opts[a] = rest[i + 1]
            i += 2
        else:
            refuse("unknown option: " + a)
    repo = os.path.abspath(repo)
    if mode == "mirror-pages":
        ok, adapter, pages = mirror_info(repo, os.path.realpath(repo))
        print(json.dumps({"ledger": ok or "missing", "adapter": adapter or "none", "pages": pages}))
        return 0
    if mode == "overlap":
        ok, adapter, pages = mirror_info(repo, os.path.realpath(repo))
        given = [p.strip() for p in opts["--pages"].split(",") if p.strip()]
        owned = set(pages)
        print(json.dumps({"adapter": adapter or "none",
                          "keep": [p for p in given if p not in owned],
                          "mirror_owns": [p for p in given if p in owned]}))
        return 0
    if opts["--screens"] not in ("auto", "yes", "no"):
        refuse("--screens takes auto, yes or no")
    if opts["--format"] not in ("table", "json", "both"):
        refuse("--format takes table, json or both")
    template = os.path.abspath(opts["--template"])
    if not os.path.isdir(template):
        refuse("no template folder: " + template)
    rep = check(repo, template, opts["--screens"], remote)
    if opts["--format"] in ("json", "both"):
        print(json.dumps(rep, indent=2))
    if opts["--format"] in ("table", "both"):
        print(table(rep))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
