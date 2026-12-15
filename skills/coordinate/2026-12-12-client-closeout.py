#!/usr/bin/env python3
"""Close out a finished client project: list what its run left on this Mac, and remove exactly that
list only after the owner's yes (G40, the plan task "Close out a client project: clear client copies
off the Mac"). The coordinator runs it as /coordinate close <run id>; the steps are in
2026-12-12-coordinate-client-closeout.md beside this file.

Run it with python3 -I. Python standard library only.

  list <run> (--contract WHERE | --no-retention-terms) [--keep PATH]... [--client]
      Lists, and only lists, what belongs to the run: its worktrees, its review folders, the scratch
      folders of that run only (checks/, trial/), the coordinator's notes and state for the run, the
      Claude Code transcripts of the project's sessions (matched by the checkout's and the
      workspaces' paths, in ~/.claude and every account's config folder the profile names), the
      Ledger's reservations for the repo, and the local clone. Each line: path, size, why it
      belongs to this run. A path under or holding a --keep path (what the contract says to keep)
      is left off and recorded. It writes the list to
      ${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/closeouts/<run>.json and prints the yes digest: the
      list file's sha256. It removes nothing.
      Exit 0 listed; 4 an internal project (nothing written; --client when the owner says it is a
      client's); 2 a usage error or missing state.
  remove <run> --yes DIGEST
      Only with the digest of the list the owner said yes to. Every entry is re-checked first: a
      path that is gone, changed since the list (its fingerprint), now a link, or holding the
      current folder is skipped and reported. Then worktrees go through `git worktree remove`
      (never --force) and their branches through `git branch -d`; the clone goes last, and only
      when every listed worktree and branch of it went; the rest is removed as listed, never
      following a link. The run's state.json goes last, and stays when anything was skipped, so
      the run can be listed again. The report is written to closeouts/<run>-report-<digest>.json
      (one per yes: a yes is used once) and printed.
      Exit 0 every entry removed; 1 some skipped (listed in the report); 3 no yes for this list.
  show <run>   print the list file

Nothing of another run: a path any other run's state records (its clone or a worker's workspace),
or a transcript whose sessions ran there, is never listed. Nothing outside the named roots, and no
path through a link out of them: a root that is a link is not read; a path inside one is listed
only when no part of it is a link.
"""

import argparse
import hashlib
import json
import os
import re
import shutil
import stat
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

HOME = Path(os.path.expanduser("~"))
BASE = Path(os.environ.get("ZEROE_AGENTIC_DIR") or HOME / ".zeroe-agentic")
COORD = BASE / "coordinator"
OUT = BASE / "closeouts"
RUN_ID_RE = re.compile(r"^[A-Za-z0-9_.-]{1,80}$")
PROFILE_PY = Path(__file__).resolve().parent / "2026-12-11-profile.py"
CLIENT_RE = re.compile(r"^Client:[ \t]*(.*?)[ \t]*$", re.M)
NOT_A_CLIENT = {"", "internal", "none", "n/a", "-"}
STATE_REASONS = {
    "reviews": "review folders of this run (the reviewers' inputs and reports)",
    "checks": "scratch folder of this run (check output)",
    "trial": "scratch folder of this run (trial merges)",
}
# Removal order: worktrees (and their branches), then everything else, the clone last.
ORDER = {"worktree": 0, "transcript": 1, "state": 2, "ledger": 3, "clone": 9}


def die(msg, code=2):
    sys.stderr.write("client-closeout: %s\n" % msg)
    sys.exit(code)


def stamp():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def real(p):
    return os.path.realpath(str(p))


def under(p, root):
    p, root = os.path.normpath(p), os.path.normpath(root)
    return p == root or p.startswith(root.rstrip("/") + "/")


def link_free(p):
    """True when no part of the absolute path p is a link: its real path is itself."""
    p = os.path.normpath(os.path.abspath(str(p)))
    return real(p) == p


def walk(p):
    """(relative path, kind, size, mtime_ns) for p and everything under it, never following a link."""
    out = []
    st = os.lstat(p)
    out.append((".", stat.S_IFMT(st.st_mode), st.st_size, st.st_mtime_ns))
    if stat.S_ISDIR(st.st_mode):
        for top, dirs, files in os.walk(p, followlinks=False):
            dirs.sort()
            for n in sorted(dirs) + sorted(files):
                q = os.path.join(top, n)
                try:
                    s = os.lstat(q)
                except OSError:
                    continue
                out.append((os.path.relpath(q, p), stat.S_IFMT(s.st_mode), s.st_size, s.st_mtime_ns))
    return out


def fingerprint(p):
    rows = walk(p)
    h = hashlib.sha256()
    for r in sorted(rows):
        h.update(("%s\0%d\0%d\0%d\n" % r).encode("utf-8", "surrogateescape"))
    size = sum(r[2] for r in rows if r[1] != stat.S_IFDIR)
    return h.hexdigest(), size, len(rows)


def git(repo, *args):
    r = subprocess.run(["git", "--no-pager", "-C", str(repo)] + list(args),
                       capture_output=True, text=True, timeout=120)
    return r.returncode, r.stdout, r.stderr.strip()


def load_state(run):
    if not RUN_ID_RE.fullmatch(run):
        die("not a run id: %r" % run)
    d = COORD / run
    if os.path.islink(d):
        die("the run's state folder is a link; nothing is read through it")
    f = d / "state.json"
    if not f.is_file() or os.path.islink(f):
        die("no state for run %s at %s" % (run, f))
    return d, json.loads(f.read_text())


def other_runs(run):
    """Every path another run's state records: its clone and its workers' workspaces."""
    paths, repos = [], set()
    if not COORD.is_dir():
        return paths, repos
    for d in sorted(COORD.iterdir()):
        if d.name == run or os.path.islink(d) or not (d / "state.json").is_file():
            continue
        try:
            st = json.loads((d / "state.json").read_text())
        except (OSError, ValueError):
            continue
        if st.get("repo"):
            repos.add(str(st["repo"]).lower())
        for p in [st.get("repo_path")] + [w.get("worktree") for w in (st.get("workers") or {}).values()]:
            if p:
                paths.append(os.path.normpath(p))
    return paths, repos


def client_kind(repo_path):
    """client or internal, with the evidence (file and line, never the client's name).
    The rule prd-ready-check and discovery use: a filled-in `Client:` line in the repo's CLAUDE.md
    or in a PRD under docs/; blank, a <<...>> placeholder or "internal" means internal."""
    if not repo_path or not os.path.isdir(repo_path):
        return "unknown", ["the clone is not there to read"]
    files = [Path(repo_path) / "CLAUDE.md"]
    docs = Path(repo_path) / "docs"
    if docs.is_dir() and not os.path.islink(docs):
        for top, dirs, names in os.walk(docs, followlinks=False):
            files += [Path(top) / n for n in sorted(names) if n.endswith(".md")]
    found, evidence = False, []
    for f in files:
        if not f.is_file() or os.path.islink(f):
            continue
        try:
            text = f.read_text(errors="replace")
        except OSError:
            continue
        for m in CLIENT_RE.finditer(text):
            line = text.count("\n", 0, m.start()) + 1
            v = m.group(1).strip().strip("`*_").strip()
            rel = os.path.relpath(f, repo_path)
            if v.lower() in NOT_A_CLIENT or v.startswith("<"):
                evidence.append("%s:%d says internal or is blank" % (rel, line))
            else:
                found = True
                evidence.append("%s:%d names a client" % (rel, line))
    if not evidence:
        evidence.append("no Client: line in CLAUDE.md or docs/")
    return ("client" if found else "internal"), evidence


def config_dirs():
    """~/.claude, CLAUDE_CONFIG_DIR when set, and every account's config folder the profile names."""
    dirs = [HOME / ".claude"]
    if os.environ.get("CLAUDE_CONFIG_DIR"):
        dirs.append(Path(os.environ["CLAUDE_CONFIG_DIR"]))
    try:
        import importlib.util
        spec = importlib.util.spec_from_file_location("zeroe_profile", str(PROFILE_PY))
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        for a in mod.load()["settings"].get("accounts") or []:
            if a.get("orcaProfileHome"):
                dirs.append(Path(os.path.expanduser(a["orcaProfileHome"])))
    except Exception as e:   # the profile cannot be read: say so, list ~/.claude only
        sys.stderr.write("client-closeout: the profile could not be read (%s); only ~/.claude and "
                         "CLAUDE_CONFIG_DIR are searched\n" % e.__class__.__name__)
    out, seen = [], set()
    for d in dirs:
        r = real(d)
        if r not in seen:
            seen.add(r)
            out.append(d)
    return out


def encode(p):
    """Claude Code's folder name for a session's working folder: every character but a letter or a
    digit becomes '-'."""
    return re.sub(r"[^A-Za-z0-9]", "-", p)


def session_cwds(folder):
    """The first cwd each transcript in the folder records."""
    cwds = []
    for f in sorted(Path(folder).glob("*.jsonl")):
        if os.path.islink(f):
            continue
        try:
            with open(f, errors="replace") as fh:
                for n, line in enumerate(fh):
                    if n > 200:
                        break
                    if '"cwd"' not in line:
                        continue
                    try:
                        c = json.loads(line).get("cwd")
                    except ValueError:
                        continue
                    if isinstance(c, str):
                        cwds.append(c)
                        break
        except OSError:
            continue
    return cwds


class Lister:
    def __init__(self, run, keeps):
        self.run = run
        self.keeps = [os.path.normpath(os.path.abspath(os.path.expanduser(k))) for k in keeps]
        self.entries, self.kept, self.held = [], [], []
        self.seen = set()

    def hold(self, path, why):
        self.held.append({"path": str(path), "why": why})

    def add(self, kind, path, reason, **extra):
        path = os.path.normpath(str(path))
        if path in self.seen:
            return
        self.seen.add(path)
        for k in self.keeps:
            if under(path, k):
                self.kept.append({"path": path, "why": "the contract keeps %s" % k})
                return
            if under(k, path):
                self.kept.append({"path": path, "why": "it holds %s, which the contract keeps" % k})
                return
        try:
            fp, size, count = fingerprint(path)
        except OSError as e:
            self.hold(path, "cannot be read: %s" % e.strerror)
            return
        e = {"kind": kind, "path": path, "size": size, "files": count, "reason": reason,
             "fingerprint": fp}
        e.update(extra)
        self.entries.append(e)


def build(run, args):
    sdir, st = load_state(run)
    repo, repo_path = st.get("repo") or "", st.get("repo_path")
    foreign, foreign_repos = other_runs(run)
    kind, evidence = client_kind(repo_path)
    if kind != "client" and not args.client:
        return None, {"run": run, "kind": kind, "evidence": evidence,
                      "action": "skip: an internal project needs no close-out (--client when the owner "
                                "says it is a client's)"}
    L = Lister(run, args.keep)

    def foreign_hit(p):
        return any(under(p, f) or under(f, p) for f in foreign)

    ws_root = (st.get("settings") or {}).get("workspaces_root") or str(HOME / "orca" / "workspaces")
    ws_real = real(ws_root)

    # 1. The run's worktrees: the workers' recorded workspaces and the clone's own worktree list.
    worktrees = {}   # path -> branch
    for w in (st.get("workers") or {}).values():
        if w.get("worktree"):
            worktrees.setdefault(os.path.normpath(w["worktree"]), w.get("branch"))
    clone_ok = bool(repo_path) and os.path.isdir(repo_path) and not os.path.islink(repo_path) \
        and link_free(repo_path)
    if clone_ok:
        code, out, _ = git(repo_path, "worktree", "list", "--porcelain")
        if code == 0:
            cur = None
            for line in out.splitlines():
                if line.startswith("worktree "):
                    cur = os.path.normpath(line[len("worktree "):])
                    if cur != os.path.normpath(repo_path):
                        worktrees.setdefault(cur, None)
                elif line.startswith("branch refs/heads/") and cur and cur != os.path.normpath(repo_path):
                    if not worktrees.get(cur):
                        worktrees[cur] = line[len("branch refs/heads/"):]
    for p, branch in sorted(worktrees.items()):
        if not os.path.exists(p):
            continue
        if foreign_hit(p):
            L.hold(p, "another run records this path")
        elif os.path.islink(p) or not link_free(p):
            L.hold(p, "the path goes through a link; not followed")
        elif not under(real(p), ws_real):
            L.hold(p, "outside the workspaces root %s" % ws_root)
        else:
            L.add("worktree", p, "a worktree of this run's repo %s" % repo, branch=branch,
                  clone=repo_path if clone_ok else None)

    # 2. Claude Code transcripts of the project's sessions, in every account's config folder.
    project_paths = [os.path.normpath(p) for p in [repo_path] + list(worktrees) if p]
    for cfg in config_dirs():
        proj = Path(cfg) / "projects"
        if not proj.is_dir():
            continue
        if os.path.islink(cfg) or os.path.islink(proj):
            L.hold(proj, "the transcripts folder is a link; not followed")
            continue
        root = real(proj)
        for child in sorted(os.listdir(root)):
            c = os.path.join(root, child)
            names = [encode(p) for p in project_paths]
            exact = child in names
            prefix = any(child.startswith(n + "-") for n in names)
            if not (exact or prefix):
                continue
            if os.path.islink(c) or not os.path.isdir(c):
                L.hold(c, "a link or not a folder; not followed")
                continue
            cwds = session_cwds(c)
            mine = [x for x in cwds if any(under(os.path.normpath(x), p) for p in project_paths)]
            if any(foreign_hit(os.path.normpath(x)) for x in cwds):
                continue   # another run's sessions: not this run's, and not named in its list
            if cwds and len(mine) != len(cwds):
                if mine:
                    L.hold(c, "only some of its sessions ran in this project's folders")
                continue   # its sessions ran elsewhere: a name that only looks alike
            if not cwds and not exact:
                continue   # a longer name with nothing to confirm it
            L.add("transcript", c, "Claude Code transcripts of this project's sessions (%s)" %
                  ("their cwd is this project's checkout or workspace" if cwds
                   else "folder named for this project's path; no cwd recorded"))

    # 3. The coordinator's notes and state for this run, its review folders and its scratch folders.
    for child in sorted(os.listdir(sdir)):
        c = sdir / child
        if os.path.islink(c):
            L.add("state", c, "a link in this run's state folder (the link alone; its target is not "
                              "touched)", link=True)
            continue
        L.add("state", c, STATE_REASONS.get(child, "the coordinator's notes and state for this run"))

    # 4. The Ledger's reservations for the repo, when no other run records the same repo.
    # The helper names them <owner>-<name>.json and .lock, from the clone's origin url.
    ldir = BASE / "ledger"
    key = repo.replace("/", "-").lower()
    if repo and "/" in repo and ldir.is_dir() and not os.path.islink(ldir):
        for name in sorted(os.listdir(ldir)):
            if name.lower() not in (key + ".json", key + ".lock"):
                continue
            lf = ldir / name
            if repo.lower() in foreign_repos:
                L.hold(lf, "another run records the same repo")
            elif os.path.islink(lf):
                L.hold(lf, "a link; not followed")
            else:
                L.add("ledger", lf, "the Ledger's session reservations for %s" % repo)

    # 5. The local clone, last.
    if repo_path and os.path.exists(repo_path):
        code, url, _ = git(repo_path, "remote", "get-url", "origin") if clone_ok else (1, "", "")
        url = url.strip().lower()
        names_repo = bool(repo) and (url.endswith("/" + repo.lower()) or url.endswith("/" + repo.lower() + ".git")
                                     or url.endswith(":" + repo.lower()) or url.endswith(":" + repo.lower() + ".git"))
        if not clone_ok:
            L.hold(repo_path, "the clone's path goes through a link; not followed")
        elif foreign_hit(repo_path):
            L.hold(repo_path, "another run records this path")
        elif os.path.normpath(repo_path) in (os.path.normpath(str(HOME)), os.path.normpath(str(BASE)), "/") \
                or under(str(BASE), repo_path) or under(str(HOME), repo_path):
            L.hold(repo_path, "too wide to be a project's clone")
        elif not names_repo:
            L.hold(repo_path, "its origin does not name %s" % repo)
        else:
            L.add("clone", repo_path, "the local clone of %s, this run's repo" % repo)

    L.entries.sort(key=lambda e: (ORDER[e["kind"]], e["path"]))
    doc = {
        "run": run, "repo": repo, "made_at": stamp(), "kind": kind, "evidence": evidence,
        "client_by_owner": bool(args.client and kind != "client"),
        "retention": {"contract": args.contract, "terms": "none" if args.no_retention_terms else "see contract",
                      "keep": L.keeps, "kept": L.kept},
        "entries": L.entries, "held": L.held,
        "total_size": sum(e["size"] for e in L.entries),
    }
    return doc, None


def human(n):
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024 or unit == "GB":
            return ("%d %s" % (n, unit)) if unit == "B" else ("%.1f %s" % (n, unit))
        n /= 1024.0


def write_private(path, text):
    OUT.mkdir(mode=0o700, parents=True, exist_ok=True)
    if os.path.islink(path):
        die("%s is a link; refusing to write through it" % path)
    tmp = Path(str(path) + ".tmp")
    fd = os.open(str(tmp), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as fh:
        fh.write(text)
    os.replace(tmp, path)


def cmd_list(a):
    if bool(a.contract) == bool(a.no_retention_terms):
        die("say where the client's contract is (--contract WHERE) or that it has no retention terms "
            "(--no-retention-terms): check it first, then list")
    doc, skip = build(a.run, a)
    if skip:
        print(json.dumps(skip))
        return 4
    text = json.dumps(doc, indent=2, sort_keys=True) + "\n"
    path = OUT / ("%s.json" % a.run)
    write_private(path, text)
    digest = hashlib.sha256(text.encode()).hexdigest()
    print("Close-out list for run %s (%s project): %d paths, %s. Nothing is removed until the owner says yes."
          % (a.run, doc["kind"] if not doc["client_by_owner"] else "client, by the owner's word",
             len(doc["entries"]), human(doc["total_size"])))
    for e in doc["entries"]:
        print("%s\t%s\t%s" % (e["path"], human(e["size"]), e["reason"]))
    for k in doc["retention"]["kept"]:
        print("KEPT\t%s\t%s" % (k["path"], k["why"]))
    for h in doc["held"]:
        print("NOT LISTED\t%s\t%s" % (h["path"], h["why"]))
    print("List file: %s" % path)
    print("Yes digest: %s" % digest)
    return 0


def recheck(e):
    p = e["path"]
    if not os.path.lexists(p):
        return "gone since the list"
    if e.get("link"):
        return None if os.path.islink(p) and link_free(os.path.dirname(p)) else "no longer the listed link"
    if os.path.islink(p) or not link_free(p):
        return "now goes through a link"
    if under(os.path.normpath(os.getcwd()), p):
        return "the current folder is inside it"
    try:
        fp, _, _ = fingerprint(p)
    except OSError as err:
        return "cannot be read: %s" % err.strerror
    return None if fp == e["fingerprint"] else "changed since the yes"


def drop(p, is_link=False):
    if is_link or not os.path.isdir(p):
        os.unlink(p)
    else:
        shutil.rmtree(p)


PROTECTED_BRANCHES = ("main", "master", "prod")


def on_a_ref(clone, commit):
    """True when some branch or remote-tracking ref already holds the commit."""
    code, out, _ = git(clone, "for-each-ref", "--contains", commit, "--count=1",
                       "--format=%(refname)", "refs/heads", "refs/remotes")
    return code == 0 and bool(out.strip())


def pushed(clone, branch):
    """True when the branch's tip is contained in some remote-tracking ref (its upstream's included).
    A local default branch, or a branch merged into one, counts for nothing until it is pushed."""
    code, out, _ = git(clone, "for-each-ref", "--contains", "refs/heads/" + branch, "--count=1",
                       "--format=%(refname)", "refs/remotes")
    return code == 0 and bool(out.strip())


def clone_holds_work(clone):
    """Why the clone must not be removed (work that exists nowhere else), or None. Read-only git checks."""
    code, out, err = git(clone, "status", "--porcelain")
    if code:
        return "git status failed: %s" % err.splitlines()[-1:]
    if out.strip():
        return "the working tree has changes or untracked files"
    code, out, err = git(clone, "stash", "list")
    if code:
        return "git stash list failed: %s" % err.splitlines()[-1:]
    if out.strip():
        return "it has a stash"
    code, out, err = git(clone, "for-each-ref", "--format=%(refname)", "refs/remotes")
    if code:
        return "git for-each-ref failed: %s" % err.splitlines()[-1:]
    if not out.strip():
        return "nothing pushed anywhere (no remote-tracking refs)"
    code, out, err = git(clone, "for-each-ref", "--format=%(refname:short)", "refs/heads")
    if code:
        return "git for-each-ref failed: %s" % err.splitlines()[-1:]
    for name in out.splitlines():
        if not pushed(clone, name):
            return "branch %s has commits that are not pushed" % name
    code, head, _ = git(clone, "rev-parse", "-q", "--verify", "HEAD")
    if code == 0 and git(clone, "symbolic-ref", "-q", "HEAD")[0] != 0 and not on_a_ref(clone, head.strip()):
        return "its detached HEAD holds a commit on no branch"
    return None


def cmd_remove(a):
    path = OUT / ("%s.json" % a.run)
    if not path.is_file() or os.path.islink(path):
        die("no close-out list for run %s: run list first" % a.run, 3)
    text = path.read_text()
    if hashlib.sha256(text.encode()).hexdigest() != (a.yes or "").strip().lower():
        die("no yes for this list (the digest does not match): nothing removed", 3)
    report_path = OUT / ("%s-report-%s.json" % (a.run, a.yes.strip().lower()[:12]))
    if os.path.lexists(report_path):
        die("this list was already acted on (%s): list again for a new yes" % report_path, 3)
    doc = json.loads(text)
    removed, skipped = [], []
    ok = {}
    for e in doc["entries"]:          # every entry re-checked before anything is removed
        why = recheck(e)
        if why:
            skipped.append({"path": e["path"], "why": why})
        else:
            ok[e["path"]] = e
    left_in_clone = set()             # clones that keep a worktree or branch: never removed
    state_json = str(COORD / a.run / "state.json")
    for e in sorted(ok.values(), key=lambda e: (e["path"] == state_json, ORDER[e["kind"]], e["path"])):
        p = e["path"]
        if p == state_json and skipped:
            # Last, and only when nothing was skipped: the run's state is what lists it again.
            skipped.append({"path": p, "why": "kept so the run can be listed again for what was skipped"})
            continue
        if e["kind"] == "worktree":
            clone = e.get("clone")
            if not clone:
                skipped.append({"path": p, "why": "no clone to remove the worktree through"})
                continue
            code, head, _ = git(p, "rev-parse", "-q", "--verify", "HEAD")
            if code == 0 and git(p, "symbolic-ref", "-q", "HEAD")[0] != 0 and not on_a_ref(clone, head.strip()):
                skipped.append({"path": p, "why": "detached HEAD holds a commit on no branch or remote ref"})
                left_in_clone.add(clone)
                continue
            br = e.get("branch")
            if br and (br in PROTECTED_BRANCHES or br.startswith("-")):
                skipped.append({"path": p, "why": "branch %s is protected or not a plain name" % br})
                left_in_clone.add(clone)
                continue
            if br and not pushed(clone, br):
                skipped.append({"path": p, "why": "branch %s is not pushed (on no remote-tracking ref)" % br})
                left_in_clone.add(clone)
                continue
            code, _, err = git(clone, "worktree", "remove", p)
            if code:
                skipped.append({"path": p, "why": "git worktree remove refused: %s" % err.splitlines()[-1:]})
                left_in_clone.add(clone)
                continue
            removed.append(p)
            if e.get("branch"):
                code, _, err = git(clone, "branch", "-d", "--", e["branch"])
                if code:
                    skipped.append({"path": "%s (branch %s)" % (clone, e["branch"]),
                                    "why": "git branch -d refused: %s" % err.splitlines()[-1:]})
                    left_in_clone.add(clone)
            continue
        if e["kind"] == "clone":
            pending = [x["path"] for x in doc["entries"] if x["kind"] == "worktree" and x.get("clone") == p
                       and x["path"] not in removed]
            if p in left_in_clone or pending:
                skipped.append({"path": p, "why": "a worktree or branch of it is still there"})
                continue
            why = clone_holds_work(p)
            if why:
                skipped.append({"path": p, "why": "kept, it holds work that exists nowhere else: %s" % why})
                continue
        try:
            drop(p, e.get("link", False))
            removed.append(p)
        except OSError as err:
            skipped.append({"path": p, "why": "removal failed: %s" % err.strerror})
    sdir = COORD / a.run
    if sdir.is_dir() and not os.path.islink(sdir) and not any(sdir.iterdir()):
        sdir.rmdir()
        removed.append(str(sdir))
    report = {"run": a.run, "done_at": stamp(), "list": str(path), "removed": removed, "skipped": skipped,
              "kept": doc["retention"]["kept"]}
    write_private(report_path, json.dumps(report, indent=2) + "\n")
    print("Removed %d, skipped %d, kept %d. Report: %s" % (len(removed), len(skipped),
                                                           len(report["kept"]), report_path))
    for p in removed:
        print("REMOVED\t%s" % p)
    for s in skipped:
        print("SKIPPED\t%s\t%s" % (s["path"], s["why"]))
    return 1 if skipped else 0


def cmd_show(a):
    path = OUT / ("%s.json" % a.run)
    if not path.is_file():
        die("no close-out list for run %s" % a.run)
    sys.stdout.write(path.read_text())
    return 0


def main(argv):
    p = argparse.ArgumentParser(prog="2026-12-12-client-closeout.py")
    sub = p.add_subparsers(dest="cmd", required=True)
    l = sub.add_parser("list")
    l.add_argument("run")
    l.add_argument("--contract", help="where the client's contract is (a path or a link), already checked")
    l.add_argument("--no-retention-terms", action="store_true")
    l.add_argument("--keep", action="append", default=[], help="a path the contract says to keep")
    l.add_argument("--client", action="store_true", help="the owner says it is a client's project")
    r = sub.add_parser("remove")
    r.add_argument("run")
    r.add_argument("--yes", required=True, help="the yes digest of the list the owner agreed to")
    s = sub.add_parser("show")
    s.add_argument("run")
    a = p.parse_args(argv)
    if not RUN_ID_RE.fullmatch(a.run):
        die("not a run id: %r" % a.run)
    return {"list": cmd_list, "remove": cmd_remove, "show": cmd_show}[a.cmd](a)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
