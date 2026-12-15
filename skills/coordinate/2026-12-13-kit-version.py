#!/usr/bin/env python3
"""Is the installed kit behind its install source? Run with python3 -I.

  kit-version.py installed
        the commit of the installed kit, the 12 hex characters its plugin folder is named after
  kit-version.py source --repo <owner/name> [--branch <b>]
        the head commit of the install source's branch on GitHub (default branch: main)
  kit-version.py check --repo <owner/name> [--branch <b>]
        exit 0, "kit current at <sha12>", when the installed commit is the start of the source head;
        exit 4, "kit behind: installed <sha12>, <branch> at <sha12>", when they differ

Exit 2: the installed commit cannot be read (the script does not run from an installed plugin
folder) or the arguments are wrong. Exit 3: the source head cannot be read; for check, either side.

The caller selects the branch. Use main for the initial pre-release source.
The release procedure switches checks to prod. This script only compares.
The coordinator follows 2026-12-12-coordinator-session.md and applies updates
within the owner's approval.
"""
import argparse
import re
import subprocess
import sys
from pathlib import Path

SHA12_RE = re.compile(r"^[0-9a-f]{12}$")
SHA40_RE = re.compile(r"^[0-9a-f]{40}$")
REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
# A branch name as a URL path part: no leading '-' or '/', no '..', nothing that needs quoting.
BRANCH_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_./-]{0,199}$")
GH_TIMEOUT = 30  # seconds for the one gh call


def installed():
    """(sha12, None) or (None, why). Claude Code installs a plugin into a folder named after the
    first 12 characters of the commit it was installed from, for example
    .../plugins/cache/zeroe/zeroe-agentic/2ae43b55e8ea/. This script sits at
    <that folder>/skills/coordinate/, so the folder two levels above its own is the plugin's root,
    and its name is the installed commit. Run from a repo checkout, the name is the checkout's
    folder, which is not 12 hex characters, so the commit cannot be read."""
    root = Path(__file__).resolve().parent.parent.parent
    name = root.name
    if not SHA12_RE.match(name):
        return None, ("the plugin folder %s is not named after a commit (12 hex characters), so "
                      "this is not an installed kit" % root)
    return name, None


def source(repo, branch):
    """(sha40, None) or (None, why): the head commit of <branch> on GitHub, one gh call."""
    if not REPO_RE.match(repo or ""):
        return None, "not an owner/name repo: %r" % repo
    if not BRANCH_RE.match(branch or "") or ".." in branch:
        return None, "not a branch name: %r" % branch
    try:
        p = subprocess.run(["gh", "api", "repos/%s/git/ref/heads/%s" % (repo, branch), "--jq", ".object.sha"],
                           capture_output=True, text=True, timeout=GH_TIMEOUT)
    except FileNotFoundError:
        return None, "gh is not installed"
    except subprocess.TimeoutExpired:
        return None, "gh took longer than %d seconds" % GH_TIMEOUT
    except OSError as e:
        return None, "gh could not run: %s" % e
    if p.returncode != 0:
        err = (p.stderr or "").strip().splitlines()
        return None, "gh failed (exit %d): %s" % (p.returncode, err[-1] if err else "no message")
    sha = (p.stdout or "").strip()
    if not SHA40_RE.match(sha):
        return None, "gh gave no commit for %s at %s: %r" % (repo, branch, sha[:80])
    return sha, None


def main(argv):
    ap = argparse.ArgumentParser(prog="kit-version.py", description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("installed")
    for name in ("source", "check"):
        s = sub.add_parser(name)
        s.add_argument("--repo", required=True)
        s.add_argument("--branch", default="main")
    a = ap.parse_args(argv)

    if a.cmd == "installed":
        sha, why = installed()
        if not sha:
            print("kit-version: " + why, file=sys.stderr)
            return 2
        print(sha)
        return 0

    if a.cmd == "source":
        sha, why = source(a.repo, a.branch)
        if not sha:
            print("kit-version: the install source cannot be read: " + why, file=sys.stderr)
            return 3
        print(sha)
        return 0

    # check: exit 3 when either side cannot be read.
    have, why = installed()
    if not have:
        print("kit-version: the installed kit cannot be read: " + why, file=sys.stderr)
        return 3
    head, why = source(a.repo, a.branch)
    if not head:
        print("kit-version: the install source cannot be read: " + why, file=sys.stderr)
        return 3
    if head.startswith(have):
        print("kit current at %s" % have)
        return 0
    print("kit behind: installed %s, %s at %s" % (have, a.branch, head[:12]))
    return 4


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
