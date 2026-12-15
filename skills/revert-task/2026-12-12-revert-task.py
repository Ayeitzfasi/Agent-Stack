#!/usr/bin/env python3
"""Find and revert the merge commit of a merged pull request (KIT-221).

  revert-task.py check  <pull request> [--base REF] [--pr-json FILE]
  revert-task.py revert <pull request> [--base REF] [--pr-json FILE] [--date YYYY-MM-DD]

<pull request> is a number, "#52" or a pull request URL.

check   reads the pull request (gh pr view, or the JSON stand-in --pr-json) and refuses
        unless it is merged into main, its merge commit is on --base (default origin/main)
        and is a true merge commit with two parents, and no commit on --base reverts it
        already. It prints key: value lines: pr, title, merge, first_parent, base, branch,
        pr_title, and session, brief and close_out when the merge added a Ledger close-out.
revert  runs check, then on a clean working tree makes the branch revert-<number>-<slug>
        from --base and runs git revert -m 1 on the merge commit, committed as
        "Revert: <title>". If the merge added a Ledger brief and close-out, a second commit
        puts them back (they are append-only) with a "**Reverted**" line on the close-out.
        It never pushes, never touches main, never forces.

Exit codes: 0 done, 2 refused (reason on stderr after REFUSED:), 3 the revert conflicts
(the conflicting files on stderr after CONFLICT:; the revert is aborted, the tree is clean,
and the person decides what to do).
"""
import datetime
import json
import os
import re
import subprocess
import sys


def refuse(msg):
    sys.stderr.write("REFUSED: " + msg + "\n")
    sys.exit(2)


def git(*args, check=True):
    p = subprocess.run(["git", *args], capture_output=True, text=True)
    if check and p.returncode != 0:
        refuse("git " + " ".join(args) + " failed: " + (p.stderr.strip() or p.stdout.strip()))
    return p


def pr_number(arg):
    m = re.fullmatch(r"#?(\d+)", arg.strip()) or re.search(r"/pull/(\d+)(?:[/?#].*)?$", arg.strip())
    if not m:
        refuse(f"'{arg}' is not a pull request number or URL")
    return int(m.group(1))


def read_pr(number, pr_json):
    if pr_json:
        try:
            with open(pr_json, encoding="utf-8") as f:
                data = json.load(f)
        except (OSError, ValueError) as e:
            refuse(f"cannot read {pr_json}: {e}")
    else:
        p = subprocess.run(
            ["gh", "pr", "view", str(number), "--json", "number,title,state,mergeCommit,baseRefName,url"],
            capture_output=True, text=True)
        if p.returncode != 0:
            refuse(f"gh could not read pull request {number}: {p.stderr.strip()}")
        data = json.loads(p.stdout)
    if not isinstance(data, dict):
        refuse("the pull request data is not a JSON object")
    return data


def slugify(title):
    s = re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")
    s = s[:40].rstrip("-")
    return s or "task"


def check(argv):
    import argparse
    ap = argparse.ArgumentParser(prog="revert-task.py")
    ap.add_argument("pr")
    ap.add_argument("--base", default="origin/main")
    ap.add_argument("--pr-json")
    ap.add_argument("--date")
    a = ap.parse_args(argv)
    number = pr_number(a.pr)
    data = read_pr(number, a.pr_json)
    if data.get("number") not in (None, number):
        refuse(f"the pull request data is for #{data.get('number')}, not #{number}")
    title = str(data.get("title") or "").strip()
    state = str(data.get("state") or "")
    base_ref = str(data.get("baseRefName") or "")
    if state != "MERGED":
        refuse(f"pull request #{number} is not merged (state {state or 'unknown'}); there is nothing to revert. "
               "To drop it, close it instead.")
    if base_ref == "prod":
        refuse(f"pull request #{number} went into prod. Undoing a release is the rollback runbook "
               "(docs/runbooks/rollback.md), which only a person runs.")
    if base_ref != "main":
        refuse(f"pull request #{number} was merged into '{base_ref}', not main; this skill reverts merges into main only")
    merge = (data.get("mergeCommit") or {}).get("oid") if isinstance(data.get("mergeCommit"), dict) else None
    if not merge or not re.fullmatch(r"[0-9a-f]{40}", str(merge)):
        refuse(f"pull request #{number} has no merge commit")
    if git("cat-file", "-e", merge + "^{commit}", check=False).returncode != 0:
        refuse(f"merge commit {merge} is not in this clone; run git fetch origin main first")
    if git("rev-parse", "--verify", "--quiet", a.base + "^{commit}", check=False).returncode != 0:
        refuse(f"base {a.base} not found")
    if git("merge-base", "--is-ancestor", merge, a.base, check=False).returncode != 0:
        refuse(f"merge commit {merge} is not on {a.base}")
    parents = git("rev-list", "--parents", "-n", "1", merge).stdout.split()[1:]
    if len(parents) != 2:
        refuse(f"{merge} has {len(parents)} parent(s), so it is not a merge commit (a squash or rebase merge). "
               "The kit merges with merge commits; stop and ask before reverting it another way.")
    done = git("log", a.base, "--format=%H", "--fixed-strings", "--grep", "This reverts commit " + merge).stdout.split()
    if done:
        refuse(f"merge commit {merge} is reverted already, by {done[0]}")
    branch = f"revert-{number}-{slugify(title)}"
    if git("rev-parse", "--verify", "--quiet", "refs/heads/" + branch, check=False).returncode == 0:
        refuse(f"branch {branch} exists already; finish or remove that revert first")
    info = {"pr": str(number), "title": title, "merge": merge, "first_parent": parents[0],
            "base": a.base, "branch": branch, "pr_title": "Revert: " + title}
    added = git("diff", "--name-only", "--diff-filter=A", parents[0], merge).stdout.split("\n")
    for path in added:
        m = re.fullmatch(r"docs/briefs/SESSION-(\d+)-close-out\.md", path)
        if m:
            info["session"] = m.group(1)
            info["close_out"] = path
            briefs = [b for b in added if re.fullmatch(rf"docs/briefs/BRIEF-session-{m.group(1)}-[^/]+\.md", b)]
            if briefs:
                info["brief"] = briefs[0]
    return a, info


def show(info):
    for k in ("pr", "title", "merge", "first_parent", "base", "branch", "pr_title", "session", "brief", "close_out"):
        if k in info:
            print(f"{k}: {info[k]}")


def revert(argv):
    a, info = check(argv)
    if git("status", "--porcelain", "--untracked-files=no").stdout.strip():
        refuse("the working tree has uncommitted changes; commit or set them aside first")
    git("switch", "--no-track", "-c", info["branch"], a.base)
    merge = info["merge"]
    p = git("revert", "-m", "1", "--no-commit", merge, check=False)
    if p.returncode != 0:
        files = [f for f in git("diff", "--name-only", "--diff-filter=U").stdout.split("\n") if f]
        git("revert", "--abort", check=False)
        sys.stderr.write("CONFLICT: " + " ".join(files) + "\n")
        sys.stderr.write(f"A later change touched the same lines. The revert is aborted; branch {info['branch']} "
                         "is left at the base, clean. Stop, report these files and ask. Never force.\n")
        sys.exit(3)
    if not git("diff", "--cached", "--name-only").stdout.strip():
        git("revert", "--abort", check=False)
        refuse(f"reverting {merge} changes nothing on {a.base}; it may be undone already")
    body = (f"This reverts commit {merge}, the merge of pull request #{info['pr']}, "
            f"reversing changes made to {info['first_parent']}.\n\n"
            "Why: the owner asked to undo this task; the revert goes through the normal review and merge.")
    git("commit", "-q", "-m", info["pr_title"], "-m", body)
    info["revert_commit"] = git("rev-parse", "HEAD").stdout.strip()
    if "close_out" in info:
        date = a.date or datetime.date.today().isoformat()
        keep = [info[k] for k in ("brief", "close_out") if k in info]
        git("checkout", merge, "--", *keep)
        with open(info["close_out"], "a", encoding="utf-8") as f:
            f.write(f"\n**Reverted** ({date}): by the pull request \"{info['pr_title']}\" on branch "
                    f"`{info['branch']}`. The reconcile after that merge undoes this session's entries.\n")
        git("add", "--", *keep)
        git("commit", "-q", "-m", f"Keep session {info['session']}'s brief and close-out after the revert",
            "-m", "Briefs and close-outs are append-only; the close-out records the revert instead.")
        info["ledger_commit"] = git("rev-parse", "HEAD").stdout.strip()
    show(info)
    for k in ("revert_commit", "ledger_commit"):
        if k in info:
            print(f"{k}: {info[k]}")


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in ("check", "revert"):
        sys.stderr.write(__doc__)
        sys.exit(2)
    if sys.argv[1] == "check":
        _, info = check(sys.argv[2:])
        show(info)
    else:
        revert(sys.argv[2:])


if __name__ == "__main__":
    main()
