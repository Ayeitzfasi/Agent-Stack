#!/usr/bin/env python3
"""Decide whether the round makes a workspace with `--setup run` or `--setup skip` (KIT-167).

    python3 -I skills/coordinate/2026-12-12-setup-choice.py decide --repo <main checkout> --branch <branch>
        [--base origin/main] [--template <orca.yaml>] [--approved <file>]
    python3 -I skills/coordinate/2026-12-12-setup-choice.py fingerprint --repo <main checkout> [--ref origin/main]

Orca runs a repo's orca.yaml setup script in every new workspace, outside Claude Code, where the
guard does not see it. So the round lets it run only for a setup someone has checked:

  run   when the base's (main's) orca.yaml is byte for byte the starter template's
        (templates/project/orca.yaml beside this plugin, or --template), or its fingerprint is
        in the approved file because it passed the /adopt-repo check; and the branch's
        orca.yaml, and every repo file it names, directly or through the files they name, is
        the same as the base's. A branch that does not exist yet starts from the base, so it
        counts as unchanged.
  skip  otherwise: no orca.yaml on the base, an orca.yaml nobody checked, a branch that changed
        orca.yaml or a file it names, or anything this helper could not read (fail closed).

A "named file" is any word in orca.yaml (or in a named file, up to MAX_DEPTH steps) that is the
path of a file in the base's or the branch's tree, such as scripts/setup.sh, then
scripts/check.sh and package.json, which setup.sh names. Erring wide only means more skips.

The approved file (default: setup-approved.json in $ZEROE_AGENTIC_DIR, or ~/.zeroe-agentic) is
JSON: {"<fingerprint>": "<one line: repo, date, who checked>"}. The coordinator adds a line,
with the Write tool, only after the /adopt-repo check passes; `fingerprint` prints the value to
record. The fingerprint is a SHA-256 over orca.yaml and every file it names, at that ref, so
any later change to them needs a new check.

Prints one line of JSON, {"setup": "run"|"skip", "reason": "..."}, and exits 0, also for a
skip. Exit 2: wrong arguments.
"""

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_TEMPLATE = os.path.normpath(os.path.join(HERE, "..", "..", "templates", "project", "orca.yaml"))
MAX_DEPTH = 4
WORD = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_./-]*")


class ReadError(Exception):
    pass


def git(repo, *args):
    try:
        p = subprocess.run(["git", "-C", repo, *args], capture_output=True, timeout=60)
    except (OSError, subprocess.SubprocessError) as e:
        raise ReadError(f"git {args[0]} failed: {e}")
    return p


def ref_exists(repo, ref):
    return git(repo, "rev-parse", "--verify", "-q", ref + "^{commit}").returncode == 0


def tree_files(repo, ref):
    p = git(repo, "ls-tree", "-r", "-z", "--name-only", ref)
    if p.returncode != 0:
        raise ReadError(f"cannot list the files of {ref}")
    return set(x.decode("utf-8", "replace") for x in p.stdout.split(b"\0") if x)


def blob(repo, ref, path):
    """The file's bytes at ref, or None when it is not there."""
    p = git(repo, "cat-file", "blob", f"{ref}:{path}")
    return p.stdout if p.returncode == 0 else None


def named_files(repo, ref, files, start="orca.yaml"):
    """orca.yaml and every file it names, through the files they name, up to MAX_DEPTH."""
    seen = {start}
    frontier = [start]
    for _ in range(MAX_DEPTH):
        nxt = []
        for path in frontier:
            data = blob(repo, ref, path)
            if data is None:
                continue
            for word in WORD.findall(data.decode("utf-8", "replace")):
                w = word[2:] if word.startswith("./") else word
                w = w.rstrip(".,")
                if w in files and w not in seen:
                    seen.add(w)
                    nxt.append(w)
        frontier = nxt
        if not frontier:
            break
    return seen


def fingerprint(repo, ref):
    files = tree_files(repo, ref)
    if "orca.yaml" not in files:
        raise ReadError(f"{ref} has no orca.yaml")
    h = hashlib.sha256()
    for path in sorted(named_files(repo, ref, files)):
        data = blob(repo, ref, path)
        if data is None:
            continue
        h.update(path.encode() + b"\0" + str(len(data)).encode() + b"\0" + data + b"\0")
    return h.hexdigest()


def approved_set(path):
    if not path or not os.path.isfile(path):
        return {}
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError) as e:
        raise ReadError(f"cannot read the approved file {path}: {e}")
    if not isinstance(data, dict):
        raise ReadError(f"the approved file {path} is not a JSON object")
    return data


def branch_refs(repo, branch):
    refs = []
    for ref in (f"refs/remotes/origin/{branch}", f"refs/heads/{branch}"):
        if ref_exists(repo, ref):
            refs.append(ref)
    return refs


def decide(args):
    repo, base = args.repo, args.base
    if not ref_exists(repo, base):
        return "skip", f"cannot read {base} in {repo}"
    base_files = tree_files(repo, base)
    if "orca.yaml" not in base_files:
        return "skip", f"{base} has no orca.yaml"
    base_yaml = blob(repo, base, "orca.yaml")

    template = None
    try:
        with open(args.template, "rb") as f:
            template = f.read()
    except OSError:
        pass
    if template is not None and base_yaml == template:
        why = "orca.yaml is the starter template's"
    else:
        fp = fingerprint(repo, base)
        if fp in approved_set(args.approved):
            why = f"orca.yaml and its scripts passed the adopt check (fingerprint {fp[:12]})"
        else:
            return "skip", f"orca.yaml on {base} is not the template's and has no passed adopt check (fingerprint {fp})"

    for ref in branch_refs(repo, args.branch):
        files = tree_files(repo, ref)
        names = named_files(repo, base, base_files) | named_files(repo, ref, files)
        for path in sorted(names):
            if blob(repo, base, path) != blob(repo, ref, path):
                return "skip", f"{ref} changes {path}, which orca.yaml runs; an unreviewed change never runs outside the guard"
    return "run", why


def main(argv):
    ap = argparse.ArgumentParser(prog="setup-choice", description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    d = sub.add_parser("decide")
    d.add_argument("--repo", required=True)
    d.add_argument("--branch", required=True)
    d.add_argument("--base", default="origin/main")
    d.add_argument("--template", default=DEFAULT_TEMPLATE)
    state = os.environ.get("ZEROE_AGENTIC_DIR") or os.path.join(os.path.expanduser("~"), ".zeroe-agentic")
    d.add_argument("--approved", default=os.path.join(state, "setup-approved.json"))
    f = sub.add_parser("fingerprint")
    f.add_argument("--repo", required=True)
    f.add_argument("--ref", default="origin/main")
    args = ap.parse_args(argv)

    if args.cmd == "fingerprint":
        try:
            print(fingerprint(args.repo, args.ref))
        except ReadError as e:
            print(f"setup-choice: {e}", file=sys.stderr)
            return 1
        return 0

    if not re.fullmatch(r"[A-Za-z0-9._/-]+", args.branch) or ".." in args.branch:
        print("setup-choice: --branch must be a plain branch name", file=sys.stderr)
        return 2
    try:
        setup, reason = decide(args)
    except ReadError as e:
        setup, reason = "skip", f"could not decide, so skip: {e}"
    print(json.dumps({"setup": setup, "reason": reason}))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
