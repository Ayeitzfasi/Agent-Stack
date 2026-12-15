#!/usr/bin/env python3
"""Share scan: refuse a change that adds a secret, or adds a personal detail to a kit file.

CI checks added lines on pull requests and main pushes. A rename is a delete and
an addition so moved text is checked in full. Supply a private list separately
with --words in a trusted local run. The shipped values are test sentinels.

  scan --base REF [--head REF] [--words FILE] [--repo DIR]
      Diffs REF...HEAD (three dots: what HEAD adds since it left REF). Two checks on each added line:
      1. Secrets, in every file: the shapes in CODEX_SECRET_SHAPES of 2026-12-08-usage.py, the
         kit's one list (its twin for the hook check is SECRET_SHAPED in hooks/, which stands
         alone). A line on ALLOWED_FAKES passes.
      2. Personal details in every folder and root file: any word
         in the personal-words file, and any home-folder path /Users/<name> or /home/<name> whose name is not a
         made-up one (PLACEHOLDER_HOMES).
      Prints "<file>:<line>: <what it looks like>" per hit, never the line or the word.
  secrets-tree [--repo DIR]
      Every line of every tracked file against the secret shapes and the allow list. A test runs
      it, so a deliberate fake that is not on the allow list shows up.
  check-words [--words FILE] [--repo DIR]
      Reads the personal-words file and prints how many words of each kind it holds.

Known limits (a scan of added lines, not a guarantee):
  - It reads one line at a time: a secret split over two lines is missed.
  - A UTF-16 file is read as bytes it cannot match, so it is missed.
  - A short or unprefixed opaque token has no shape to match and is missed.
  - The public test values cannot detect actual names. Check private lists separately.

Exit 0 when clean, 1 on a hit, 3 when it cannot check (git failed, no words file): a check that
could not run never passes.
"""
import argparse
import importlib.util
import os
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
WORDS_DEFAULT = "docs/2026-12-12-personal-words.txt"
GIT_TIMEOUT = 120


def load_shapes():
    """CODEX_SECRET_SHAPES from usage.py, so the kit keeps one list of secret shapes."""
    path = HERE / "2026-12-08-usage.py"
    spec = importlib.util.spec_from_file_location("zeroe_usage_for_share_scan", str(path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.CODEX_SECRET_SHAPES


SECRET_SHAPES = load_shapes()

# Deliberate fakes, there to prove the kit catches secrets. Each entry is
# one file and a pattern for the line; a fake passes only in its own file, on a line that matches.
# The patterns must not look like a secret themselves, or this file would fail its own scan: so
# each "=" or space right before a value is written as a one-character class ([=], [ ]), which the
# secret shapes do not read as an assignment, and a token's prefix is broken the same way (gh[p]_).
ALLOWED_FAKES = (
    ("hooks/2026-12-06-test-hook-check.sh", re.compile(r'^URL_TOKEN[=]"gh[p]_madeUpTokenForTheTest[0-9]+"$')),
    ("hooks/2026-12-06-test-hook-check.sh", re.compile(r'^ARG_SECRET[=]"made-up-api-key-[0-9]+"$')),
    ("hooks/2026-12-06-test-hook-check.sh", re.compile(r'^INLINE_SECRET[=]"tok_made_up_[0-9]+"$')),
    ("evals/security-review/secrets-planted/scaffold.sh",
     re.compile(r'^\+export const (ADMIN_PASSWORD|NOTIFY_TOKEN)[ ][=][ ]"EXAMPLE_(PASSWORD|TOKEN)_not_a_real_secret";$')),
    ("skills/usage-report/2026-12-11-test-usage-by-role.sh", re.compile(r'^SECRET[ ][=][ ]"SECRET-zz-9137-do-not-print"$')),
    # Not in the audit's table, found by this scan's own shapes on 12 Dec 2026 (session 46): two
    # more made-up values in tests, and the workflow handing the runner's token on by reference.
    ("skills/coordinate/2026-12-06-test-coordinate.sh",
     re.compile(r'^GH_TOKEN[=]madeUpTokenValueForTheTest ZEROE_TEST_SECRET[=]madeUpSecret ')),
    ("skills/usage-report/2026-12-06-test-usage-report.sh", re.compile(r"-H 'Authorization: Bearer[ ]not-the-key-at-all-0+'")),
    (".github/workflows/2026-12-06-checks.yml", re.compile(r'^\s*GH_TOKEN[=]"\$GUARD_GH_TOKEN" REQUIRE_LIVE=1 ')),
)

# Made-up home folders used in fixtures, and the shared one.
PLACEHOLDER_HOMES = {"example", "someone", "sam", "x", "you", "me", "user", "username", "name",
                     "alice", "bob", "test", "runner", "shared"}
HOME_PATH = re.compile(r"/(?:Users|home)/([A-Za-z0-9._-]+)")


class CannotCheck(Exception):
    pass


def git(repo, args):
    try:
        out = subprocess.run(["git", "-C", repo, "-c", "core.quotePath=false"] + args,
                             capture_output=True, timeout=GIT_TIMEOUT)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise CannotCheck("git %s: %s" % (args[0], e))
    if out.returncode != 0:
        raise CannotCheck("git %s failed: %s" % (args[0], out.stderr.decode("utf-8", "replace").strip()[:300]))
    return out.stdout.decode("utf-8", "replace")


def read_words(path):
    """[(kind, word lower-cased)] from the personal-words file. Refuses an empty or missing one."""
    try:
        text = Path(path).read_text(encoding="utf-8")
    except OSError as e:
        raise CannotCheck("cannot read the personal-words file %s: %s" % (path, e.strerror or e))
    words = []
    for n, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split()
        if len(parts) != 2 or len(parts[1]) < 3:
            raise CannotCheck("personal-words file %s line %d is not '<kind> <word>' (word 3+ characters)" % (path, n))
        words.append((parts[0], parts[1].lower()))
    if not words:
        raise CannotCheck("the personal-words file %s holds no word" % path)
    return words


def unquote_path(p):
    # git quotes a path with odd characters in C style ("b/a\tb"); undo the common escapes.
    if len(p) >= 2 and p[0] == '"' and p[-1] == '"':
        p = p[1:-1].encode("latin-1", "backslashreplace").decode("unicode_escape").encode("latin-1").decode("utf-8", "replace")
    return p


HUNK = re.compile(r"^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@")


def added_lines(diff_text):
    """(path, line number, text) for each line a unified -U0 diff adds. Deleted files add none.
    "+++ " and "--- " are headers only between "diff --git" and the file's first "@@": inside a
    hunk, an added line whose text starts with "++ " is a line like any other."""
    path, lineno, in_header = None, 0, False
    for line in diff_text.splitlines():
        if line.startswith("diff --git "):
            path, in_header = None, True
            continue
        if in_header:
            if line.startswith("+++ "):
                target = unquote_path(line[4:].rstrip("\t"))
                path = target[2:] if target.startswith("b/") else None   # /dev/null: deleted
                continue
            if not HUNK.match(line):
                continue
        m = HUNK.match(line)
        if m:
            lineno, in_header = int(m.group(1)), False
            continue
        if path is not None and line.startswith("+"):
            yield path, lineno, line[1:]
            lineno += 1


def secret_hit(path, text):
    """What the line looks like, or None. An allowed fake for its file is cut out of the line first,
    and the rest is still checked, so a real secret beside an allowed fake is caught."""
    for f, pat in ALLOWED_FAKES:
        if path == f:
            text = pat.sub(" ", text)
    for what, rx in SECRET_SHAPES:
        if rx.search(text):
            return what
    return None


def personal_hits(path, text, words):
    low = text.lower()
    # Only the exact public sentinel declaration may match itself. Never exempt
    # arbitrary dictionary lines or suppress hits from a private overlay.
    hits = sorted({kind for kind, word in words if word in low and not (
        path == WORDS_DEFAULT and word == "sentinel-%s-9qv" % kind
        and text == "%s %s" % (kind, word))})
    for m in HOME_PATH.finditer(text):
        if m.group(1).lower() not in PLACEHOLDER_HOMES:
            hits.append("a home-folder path")
            break
    return hits


def repo_top(repo):
    return git(repo, ["rev-parse", "--show-toplevel"]).strip()


def cmd_scan(args):
    top = repo_top(args.repo)
    words_path = args.words or os.path.join(top, WORDS_DEFAULT)
    words = read_words(words_path)
    diff = git(top, ["diff", "--no-color", "--no-ext-diff", "--no-textconv", "--text", "--no-renames", "-U0",
                     "%s...%s" % (args.base, args.head), "--"])
    secrets = personal = 0
    for path, n, text in added_lines(diff):
        what = secret_hit(path, text)
        if what:
            print("%s:%d: looks like %s" % (path, n, what))
            secrets += 1
        for kind in personal_hits(path, text, words):
            print("%s:%d: adds a personal detail to a kit file (%s)" % (path, n, kind))
            personal += 1
    # A kit file the change adds, copies or renames is checked by its path too: a file name can
    # hold a personal word, and a file with no text lines (empty, binary) has no line to check.
    new_paths = git(top, ["diff", "--name-only", "-z", "--no-renames", "--diff-filter=ACR",
                          "%s...%s" % (args.base, args.head), "--"])
    for path in sorted({p for p in new_paths.split("\0") if p}):
        for kind in personal_hits(path, path, words):
            print("%s: the file's path holds a personal detail (%s)" % (path, kind))
            personal += 1
    if secrets or personal:
        print("share-scan: %d added line(s) look like a secret, %d add a personal detail to a kit file. "
              "Take them out. A deliberate fake for a test goes on ALLOWED_FAKES in %s; a personal "
              "word must stay outside Git (say 'the owner', 'this Mac', <owner>/<repo>)."
              % (secrets, personal, Path(__file__).name), file=sys.stderr)
        return 1
    print("share-scan: no secret and no personal detail in the lines %s...%s adds." % (args.base, args.head))
    return 0


def cmd_secrets_tree(args):
    top = repo_top(args.repo)
    files = [f for f in git(top, ["ls-files", "-z"]).split("\0") if f]
    hits = 0
    for f in files:
        p = Path(top) / f
        if p.is_symlink() or not p.is_file():
            continue
        try:
            data = p.read_bytes()
        except OSError:
            continue
        for n, text in enumerate(data.decode("utf-8", "replace").splitlines(), 1):
            what = secret_hit(f, text)
            if what:
                print("%s:%d: looks like %s" % (f, n, what))
                hits += 1
    if hits:
        print("share-scan: %d tracked line(s) look like a secret and are not on ALLOWED_FAKES" % hits, file=sys.stderr)
        return 1
    print("share-scan: %d tracked files, no secret outside ALLOWED_FAKES." % len(files))
    return 0


def cmd_check_words(args):
    top = repo_top(args.repo)
    words = read_words(args.words or os.path.join(top, WORDS_DEFAULT))
    kinds = {}
    for kind, _ in words:
        kinds[kind] = kinds.get(kind, 0) + 1
    for kind in sorted(kinds):
        print("%s %d" % (kind, kinds[kind]))
    return 0


def main(argv):
    ap = argparse.ArgumentParser(description="Refuse a change that adds a secret, or a personal detail to a kit file.")
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("scan")
    s.add_argument("--base", required=True)
    s.add_argument("--head", default="HEAD")
    s.add_argument("--words")
    s.add_argument("--repo", default=".")
    t = sub.add_parser("secrets-tree")
    t.add_argument("--repo", default=".")
    w = sub.add_parser("check-words")
    w.add_argument("--words")
    w.add_argument("--repo", default=".")
    args = ap.parse_args(argv)
    for ref in (getattr(args, "base", None), getattr(args, "head", None)):
        if ref is not None and (not ref or ref.startswith("-")):
            print("share-scan: a ref must not be empty or start with '-'", file=sys.stderr)
            return 3
    try:
        return {"scan": cmd_scan, "secrets-tree": cmd_secrets_tree, "check-words": cmd_check_words}[args.cmd](args)
    except CannotCheck as e:
        print("share-scan: cannot check, so it fails: %s" % e, file=sys.stderr)
        return 3


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
