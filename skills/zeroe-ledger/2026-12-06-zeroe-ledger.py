#!/usr/bin/env python3
"""Session numbers and the session counter for the Zeroe edition of Ledger.

The numbers come from this script, not from a model, so two tasks never share one.

  reserve ITEM SLUG   the coordinator, before it makes a workspace: hand out the next
                      free session number and the branch name session-NN-<item>-<slug>.
                      Records the number under ~/.zeroe-agentic/ledger/. Writes nothing
                      in the repo. Refuses an item another session holds, by next-id's
                      lookup: a reservation not abandoned or reconciled, or a session
                      branch. A Markdown mention never blocks: open items are reservable.
                      Refuses an ID a reconcile minted on another branch that has not
                      reached main yet, naming that branch and next-id's answer (KIT-311).
  next ITEM SLUG      the same answer as reserve, refusal included, recording nothing.
  check-branch        the worker, before it opens: read the session number from the
                      branch name. Refuses a branch with no number. In the migrated kit,
                      refuse numbers at or below the imported session floor.
  reconcile NN SHA    the reconcile step, after the merge, on its own branch: check the
                      merge, then raise the counter in .ledger/ledger.json.
  next-id KIND        the next free item ID of a kind (EX, OQ, V, VAR, BUG), counting the
                      Ledger's own files (not every Markdown file), every reservation's
                      item, every ID mint recorded, and session branch names. Records
                      nothing.
  mint KIND           the reconcile: next-id's answer, recorded under the lock, so a
                      next-id the coordinator runs before the reconcile merges skips it.
  reserve-decision T  the coordinator: the next free decision number for task T (a reserved
                      session's number or branch), recorded on that session's reservation.
                      Above the highest in the decisions file on main and above every live
                      reservation's. Released when the session is abandoned or reconciled.
  abandon NN          the coordinator: mark a reserved number as never merged. The number
                      is not handed out again.
  list                reservations, session branches, and merged sessions not reconciled.

Run it with python3 -I. Honours ZEROE_AGENTIC_DIR (default ~/.zeroe-agentic), looked up
and created the way the session register and restore-sessions do it: private, mode 700.
Exit 0 on success, 2 when it refuses (the reason is on stderr, starting REFUSED:).
A git call that takes longer than 30 seconds (ZEROE_LEDGER_GIT_TIMEOUT changes it, for the
test) counts as a failure.

Every value that reaches git is checked first: a merge commit must be a hex hash, a
remote and the main branch plain names. Git never reads one as an option.
"""

import argparse
import datetime
import fcntl
import json
import os
import re
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

BRIEFS_DIR = "docs/briefs"
LEDGER_JSON = ".ledger/ledger.json"
BRIEF_RE = re.compile(r"(?:^|/)BRIEF-session-(\d+)-[^/]*\.md$")
CLOSEOUT_RE = re.compile(r"(?:^|/)SESSION-(\d+)-close-out\.md$")
BRANCH_RE = re.compile(r"^session-(\d+)-([a-z0-9]+)-([a-z0-9][a-z0-9-]*)$")
BRANCH_NUM_RE = re.compile(r"^session-(\d+)-")
ITEM_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9-]{0,19}$")
SHA_RE = re.compile(r"^[0-9a-fA-F]{7,40}$")
REMOTE_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$")
BRANCH_NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._/-]{0,99}$")
PR_SUBJECT_RES = (re.compile(r"\(#(\d+)\)\s*$"), re.compile(r"pull request #(\d+)"))
PR_LINE_RE = re.compile(r"^[ \t>*_-]*PR:?[*_]*:?[ \t]*#(\d+)", re.M)
PROTECTED = {"main", "prod", "master"}


class Refuse(Exception):
    pass


# ---------------------------------------------------------------- checked input

def check_sha(value):
    if not SHA_RE.match(value or ""):
        raise Refuse("the merge commit must be a commit hash, 7 to 40 hex characters "
                     "(got %r)" % value)
    return value.lower()


def check_remote(value):
    if not REMOTE_RE.match(value or "") or ".." in value:
        raise Refuse("the remote must be a plain remote name such as origin: letters, "
                     "digits, dots, hyphens and underscores, not starting with one of "
                     "those signs (got %r)" % value)
    return value


def check_main(value):
    if (not BRANCH_NAME_RE.match(value or "") or ".." in value or "//" in value
            or value.endswith(("/", ".lock"))):
        raise Refuse("the main branch must be a plain branch name such as main (got %r)" % value)
    return value


# ---------------------------------------------------------------- git

def git_timeout():
    """Seconds a git call may take: 30, or ZEROE_LEDGER_GIT_TIMEOUT (the test sets it low)."""
    raw = os.environ.get("ZEROE_LEDGER_GIT_TIMEOUT") or ""
    try:
        value = float(raw)
    except ValueError:
        return 30
    return value if 0 < value <= 600 else 30


# Environment variables that point git at a repository or carry -c settings from whoever
# started the script: the list `git rev-parse --local-env-vars` prints. The ls-remote call
# drops them, so it finds no repository through them.
REPO_ENV_VARS = (
    "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_CONFIG", "GIT_CONFIG_PARAMETERS",
    "GIT_CONFIG_COUNT", "GIT_OBJECT_DIRECTORY", "GIT_DIR", "GIT_WORK_TREE",
    "GIT_IMPLICIT_WORK_TREE", "GIT_GRAFT_FILE", "GIT_INDEX_FILE", "GIT_NO_REPLACE_OBJECTS",
    "GIT_REPLACE_REF_BASE", "GIT_PREFIX", "GIT_SHALLOW_FILE", "GIT_COMMON_DIR",
)


def git(repo, *args, check=True, timeout=None, config=(), env_set=None, env_drop=()):
    """Run git in the repo. config: extra -c settings for this one call. env_set and
    env_drop: environment variables to set and to remove, for this one call."""
    if timeout is None:
        timeout = git_timeout()
    env = dict(os.environ)
    for name in env_drop:
        env.pop(name, None)
    env.update(env_set or {})
    env["GIT_TERMINAL_PROMPT"] = "0"
    env["GIT_OPTIONAL_LOCKS"] = "0"  # never refresh the index: reading writes nothing
    extra = [x for c in config for x in ("-c", c)]
    try:
        # core.fsmonitor off on every call: the repo's own config must not run a command
        # when git reads the working tree. The call that reaches a remote reads no repo
        # config at all (see remote_heads).
        p = subprocess.run(["git", "-c", "core.fsmonitor=false", "-C", repo, *extra, *args],
                           capture_output=True, text=True, env=env, timeout=timeout)
    except subprocess.TimeoutExpired:
        if check:
            raise Refuse("git %s took longer than %g seconds" % (args[0], timeout))
        return None
    if check and p.returncode != 0:
        raise Refuse("git %s failed: %s" % (" ".join(args[:2]), p.stderr.strip()))
    return p


def git_out(repo, *args):
    p = git(repo, *args, check=False)
    if p is None or p.returncode != 0:
        return None
    return p.stdout


def repo_root(path):
    out = git_out(path, "rev-parse", "--show-toplevel")
    if not out:
        raise Refuse("%s is not inside a git repository" % path)
    return out.strip()


def ref_exists(repo, ref):
    p = git(repo, "rev-parse", "--verify", "--quiet", "--end-of-options", ref + "^{commit}",
            check=False)
    return p is not None and p.returncode == 0


def current_branch(repo):
    out = git_out(repo, "symbolic-ref", "--quiet", "--short", "HEAD")
    return out.strip() if out else ""


def remote_url(repo, remote):
    """The remote's URL, from a plain config read (a read runs nothing), or None."""
    out = git_out(repo, "config", "--get", "remote.%s.url" % check_remote(remote))
    if out is None:
        return None
    return out[:-1] if out.endswith("\n") else out


# The URL forms ls-remote may use. A host or user may not start with "-", so ssh never
# reads one as an option.
URL_RES = (
    re.compile(r"^https://[^\s/-]"),
    re.compile(r"^ssh://(?:[^\s@/-][^\s@/]*@)?[^\s@/-]"),
    re.compile(r"^file://"),
    re.compile(r"^[^\s@/:-][^\s@/:]*@[A-Za-z0-9][A-Za-z0-9.-]*:"),    # user@host:path
)


def checked_url(repo, remote, url):
    """The remote's URL, checked before ls-remote uses it. Refuses anything that starts
    with -, names a remote helper (name::), or is not https://, ssh://, user@host:path,
    file:// or a local path. A relative local path is made absolute from the repo's top,
    where git would have read it. The URL itself is never printed: it may hold a token."""
    why = None
    if url.startswith("-"):
        why = "it starts with -"
    elif "::" in url:
        why = "it names a remote helper (it holds ::)"
    elif any(ord(c) < 32 or ord(c) == 127 for c in url):
        why = "it holds a control character"
    elif any(r.match(url) for r in URL_RES):
        return url
    elif url.startswith(("/", "./", "../")) or (url and ":" not in url):
        return url if url.startswith("/") else os.path.join(repo, url)
    else:
        why = "it is not an https://, ssh://, user@host:path or file:// URL, or a local path"
    raise Refuse("the URL of the remote '%s' is not one this script will reach: %s. Run "
                 "again with a remote whose URL is, or pass --offline to use the branches "
                 "last fetched." % (remote, why))


def remote_heads(repo, remote, url):
    """The branch names on the remote, from git ls-remote, read with no repo config at all.

    Reaching a remote can run commands that config names, so this call runs from a new
    empty folder outside any repo, against the checked URL, passed after --. A ceiling
    (GIT_CEILING_DIRECTORIES) stops git looking for a repo above that folder, and the
    environment variables that point git at a repo are dropped. So the repo's own config
    is never read: not its uploadpack, core.sshCommand, core.askPass, credential.helper,
    url.*.insteadOf, remote.*.vcs, proxy or protocol settings, nor anything it includes.
    That is why this call no longer needs --upload-pack, core.sshCommand=ssh or an empty
    credential.helper: none of the repo's settings is there to override.

    What is read: this Mac's own system and global git config, its sign-in helper
    included (so a private https repo still works), and the GIT_SSH, GIT_SSH_COMMAND and
    GIT_ASKPASS set by whoever started the script. On top, only https, ssh and file are
    allowed (protocol.allow=never, then always for those three), and no terminal prompt
    (GIT_TERMINAL_PROMPT=0). The only thing read from the repo is remote.<name>.url, by
    remote_url, as text."""
    try:
        with tempfile.TemporaryDirectory(prefix="zeroe-ledger-ls-remote-") as tmp:
            outside = os.path.realpath(tmp)
            p = git(outside, "ls-remote", "--heads", "--", url, check=False, timeout=20,
                    config=("protocol.allow=never", "protocol.https.allow=always",
                            "protocol.ssh.allow=always", "protocol.file.allow=always"),
                    env_set={"GIT_CEILING_DIRECTORIES": os.path.dirname(outside)},
                    env_drop=REPO_ENV_VARS)
    except OSError as e:
        raise Refuse("could not make a temporary folder to read the remote from: %s" % e)
    if p is None or p.returncode != 0:
        raise Refuse("could not reach the remote '%s' to read its branches. Run again "
                     "when it is reachable, or pass --offline to use the branches "
                     "last fetched." % remote)
    heads = []
    for line in p.stdout.splitlines():
        parts = line.split("\trefs/heads/", 1)
        if len(parts) == 2:
            heads.append(parts[1])
    return heads


def repo_key(repo, remote, override):
    if override:
        key = override
    else:
        url = (git_out(repo, "config", "--get", "remote.%s.url" % remote) or "").strip()
        if url:
            path = re.sub(r"^[a-z+]+://[^/]*/", "", url)   # https://host/owner/name
            path = re.sub(r"^[^@/]+@[^:]+:", "", path)     # git@host:owner/name
            path = re.sub(r"\.git/?$", "", path.rstrip("/"))
            parts = [x for x in path.split("/") if x]
            key = "-".join(parts[-2:]) if parts else ""
        else:
            common = (git_out(repo, "rev-parse", "--path-format=absolute",
                              "--git-common-dir") or "").strip()
            key = os.path.basename(os.path.dirname(common)) if common else ""
    key = re.sub(r"[^A-Za-z0-9._-]", "-", key).strip("-.")
    if not key:
        raise Refuse("cannot tell which repository this is; pass --repo-key")
    return key


# ---------------------------------------------------------------- state outside the repo

# The same lookup as hooks/2026-12-06-session-register.sh (${ZEROE_AGENTIC_DIR:-$HOME/...})
# and restore-sessions (os.environ.get(...) or Path.home() / ...): an empty value means unset.
def zeroe_dir():
    return Path(os.environ.get("ZEROE_AGENTIC_DIR") or Path.home() / ".zeroe-agentic")


def home_dir():
    """~/.zeroe-agentic/ledger, created private (mode 700) like the register's folder."""
    base = zeroe_dir()
    ledger = base / "ledger"
    base.mkdir(mode=0o700, parents=True, exist_ok=True)
    ledger.mkdir(mode=0o700, exist_ok=True)
    return str(ledger)


def write_atomic(path, text):
    """Write a whole file or nothing: a temporary file beside it, then a rename.

    The temporary file is removed if anything fails. A file that exists keeps its mode
    (a repo file stays as git checked it out); a new one is private (600)."""
    try:
        mode = stat.S_IMODE(os.stat(path).st_mode)
    except FileNotFoundError:
        mode = 0o600
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path) or ".", prefix=".tmp-zeroe-ledger-")
    try:
        with os.fdopen(fd, "w") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, mode)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except FileNotFoundError:
            pass
        raise


def is_int(v):
    return isinstance(v, int) and not isinstance(v, bool)


def wrong_type(path, what):
    return Refuse("%s has the wrong shape: %s. Fix the file by hand; this script will not "
                  "guess what it meant." % (path, what))


def check_reservations(data, path):
    if not isinstance(data, dict):
        raise wrong_type(path, "it must be a JSON object, not a %s" % type(data).__name__)
    rows = data.get("reservations", [])
    if not isinstance(rows, list):
        raise wrong_type(path, '"reservations" must be a list')
    for i, r in enumerate(rows):
        if not isinstance(r, dict):
            raise wrong_type(path, 'reservation %d must be an object' % (i + 1))
        if not is_int(r.get("session")) or r["session"] < 1:
            raise wrong_type(path, 'reservation %d has a "session" that is not a whole number '
                             'above 0' % (i + 1))
        for k in ("state", "item", "branch"):
            if k in r and not isinstance(r[k], str):
                raise wrong_type(path, 'reservation %d has a "%s" that is not text' % (i + 1, k))
        decs = r.get("decisions", [])
        if not isinstance(decs, list) or not all(is_int(d) and d > 0 for d in decs):
            raise wrong_type(path, 'reservation %d has "decisions" that are not a list of whole '
                             'numbers above 0' % (i + 1))
    minted = data.get("minted", [])
    if not isinstance(minted, list) or not all(
            isinstance(m, dict) and isinstance(m.get("id"), str) for m in minted):
        raise wrong_type(path, '"minted" must be a list of objects, each with an "id" that is text')
    data["reservations"] = rows
    return data


class Reservations:
    """~/.zeroe-agentic/ledger/<repo>.json, held under a lock while in use."""

    def __init__(self, key):
        self.dir = home_dir()
        self.path = os.path.join(self.dir, key + ".json")
        self.lock_path = os.path.join(self.dir, key + ".lock")
        self.key = key

    def __enter__(self):
        self.lock = open(self.lock_path, "a")
        fcntl.flock(self.lock, fcntl.LOCK_EX)
        try:
            if os.path.exists(self.path):
                with open(self.path) as f:
                    try:
                        data = json.load(f)
                    except ValueError:
                        raise Refuse("%s is not valid JSON; fix it by hand" % self.path)
            else:
                data = {"repo": self.key, "reservations": []}
            self.data = check_reservations(data, self.path)
        except BaseException:
            self.__exit__()
            raise
        return self

    def __exit__(self, *exc):
        fcntl.flock(self.lock, fcntl.LOCK_UN)
        self.lock.close()

    def save(self):
        write_atomic(self.path, json.dumps(self.data, indent=2) + "\n")

    def find(self, nn):
        for r in self.data["reservations"]:
            if r.get("session") == nn:
                return r
        return None


def now():
    return datetime.datetime.now().astimezone().isoformat(timespec="seconds")


# ---------------------------------------------------------------- numbers in use

def check_ledger_json(data, where):
    """The fields this script reads, with the types it needs. Anything else is left alone."""
    if not isinstance(data, dict):
        raise wrong_type(where, "it must be a JSON object, not a %s" % type(data).__name__)
    if "session" in data and not is_int(data["session"]):
        raise wrong_type(where, '"session" must be a whole number')
    zl = data.get("zeroeLedger")
    if zl is None:
        return data
    if not isinstance(zl, dict):
        raise wrong_type(where, '"zeroeLedger" must be an object')
    if "since" in zl and not is_int(zl["since"]):
        raise wrong_type(where, '"zeroeLedger.since" must be a whole number')
    rec = zl.get("reconciled")
    if rec is None:
        return data
    if not isinstance(rec, dict):
        raise wrong_type(where, '"zeroeLedger.reconciled" must be an object')
    for k, v in rec.items():
        if not re.match(r"^\d{1,6}$", k):
            raise wrong_type(where, '"zeroeLedger.reconciled" has the key %r, which is not a '
                             'session number' % k)
        if not isinstance(v, str) or not SHA_RE.match(v):
            raise wrong_type(where, '"zeroeLedger.reconciled.%s" must be a commit hash' % k)
    return data


def ledger_json_at(repo, ref):
    out = git_out(repo, "show", "--end-of-options", "%s:%s" % (ref, LEDGER_JSON))
    if out is None:
        return None
    where = "%s on %s" % (LEDGER_JSON, ref)
    try:
        data = json.loads(out)
    except ValueError:
        raise Refuse("%s is not valid JSON, so its session counter cannot be read. Fix it "
                     "on %s first." % (where, ref))
    return check_ledger_json(data, where)


def journal_at(repo, ref):
    """Session numbers of the briefs and close-outs in docs/briefs/ at a ref."""
    briefs, closeouts = {}, {}
    out = git_out(repo, "ls-tree", "-r", "--name-only", "--end-of-options", ref,
                  BRIEFS_DIR) or ""
    for line in out.splitlines():
        m = BRIEF_RE.search(line)
        if m:
            briefs.setdefault(int(m.group(1)), []).append(line)
        m = CLOSEOUT_RE.search(line)
        if m:
            closeouts.setdefault(int(m.group(1)), []).append(line)
    return briefs, closeouts


def main_refs(repo, remote, main):
    refs = ["refs/heads/%s" % main, "refs/remotes/%s/%s" % (remote, main)]
    return [r for r in refs if ref_exists(repo, r)]


def session_branches(repo, remote, offline):
    """(local, remote-tracking, on-the-remote) session branch names."""
    local = (git_out(repo, "for-each-ref", "--format=%(refname:short)", "refs/heads/") or "").split()
    tracking = []
    for name in (git_out(repo, "for-each-ref", "--format=%(refname)",
                         "refs/remotes/%s/" % remote) or "").split():
        tracking.append(name.split("refs/remotes/%s/" % remote, 1)[-1])
    on_remote = None
    url = None if offline else remote_url(repo, remote)
    if url is not None:
        # The repo's config is never read by this call: see remote_heads.
        on_remote = remote_heads(repo, remote, checked_url(repo, remote, url))
    keep = lambda names: [n for n in names if BRANCH_NUM_RE.match(n)]
    return keep(local), keep(tracking), (keep(on_remote) if on_remote is not None else None)


def used_numbers(repo, remote, main, branches, reservations):
    """Session numbers in use. branches is session_branches' answer, read once by the caller."""
    used = {}

    def add(n, why):
        used.setdefault(n, []).append(why)

    for ref in main_refs(repo, remote, main):
        briefs, closeouts = journal_at(repo, ref)
        for n in briefs:
            add(n, "brief on %s" % ref)
        for n in closeouts:
            add(n, "close-out on %s" % ref)
        lj = ledger_json_at(repo, ref)
        if lj:
            counter = lj.get("session")
            if isinstance(counter, int) and counter > 0:
                add(counter, "session counter on %s" % ref)
            for k in ((lj.get("zeroeLedger") or {}).get("reconciled") or {}):
                if str(k).isdigit():
                    add(int(k), "reconciled on %s" % ref)
    local, tracking, on_remote = branches
    for name in local:
        add(int(BRANCH_NUM_RE.match(name).group(1)), "local branch %s" % name)
    for name in tracking:
        add(int(BRANCH_NUM_RE.match(name).group(1)), "branch %s/%s (last fetched)" % (remote, name))
    for name in on_remote or []:
        add(int(BRANCH_NUM_RE.match(name).group(1)), "branch %s on the remote" % name)
    for r in reservations:
        if isinstance(r.get("session"), int):
            add(r["session"], "reserved (%s)" % r.get("state", "reserved"))
    return used


def fmt(n):
    return "%02d" % n


def normalise(item, slug):
    if not ITEM_RE.match(item or ""):
        raise Refuse("the item must be letters, digits and hyphens, like EX-12 (got %r)" % item)
    s = re.sub(r"[ _]+", "-", (slug or "").strip().lower())
    if not re.match(r"^[a-z0-9][a-z0-9-]{0,59}$", s) or s.endswith("-") or "--" in s:
        raise Refuse("the slug must be lower-case words joined by hyphens, like "
                     "fix-sample-warning (got %r)" % slug)
    return item.upper(), item.lower().replace("-", ""), s


# ---------------------------------------------------------------- commands

def cmd_reserve(args, record):
    repo = repo_root(args.repo)
    item, item_part, slug = normalise(args.item, args.slug)
    key = repo_key(repo, args.remote, args.repo_key)
    with Reservations(key) as res:
        branches = session_branches(repo, args.remote, args.offline)
        # An item another task holds is refused before any number is given (session 28's
        # new-1: session 27 took KIT-64, already reserved by session 26).
        check_item_free(repo, item, res.data["reservations"],
                        labelled_branches(args.remote, *branches))
        # KIT-311: an ID a reconcile minted on its own branch is a new item with its own
        # meaning until that branch reaches main (KIT-303 went to session 94 that way).
        check_not_minted_elsewhere(repo, args, item, res.data, branches)
        used = used_numbers(repo, args.remote, args.main, branches, res.data["reservations"])
        nn = max(used) + 1 if used else 1
        branch = "session-%s-%s-%s" % (fmt(nn), item_part, slug)
        if record:
            res.data["reservations"].append({
                "session": nn, "item": item, "slug": slug, "branch": branch,
                "reservedAt": now(), "state": "reserved"})
            res.save()
    if args.json:
        print(json.dumps({"session": fmt(nn), "branch": branch, "item": item,
                          "recorded": record, "file": res.path}))
    else:
        print("session: %s" % fmt(nn))
        print("branch: %s" % branch)
        print("item: %s" % item)
        print("recorded: %s" % ("yes, in %s" % res.path if record else "no (next only)"))
        if args.verbose:
            for n in sorted(used):
                print("in use: %s  %s" % (fmt(n), "; ".join(used[n])))
    return 0


def parse_branch(branch):
    m = BRANCH_RE.match(branch or "")
    if not m:
        raise Refuse("the branch '%s' carries no session number. A worker's branch must be "
                     "session-NN-<item>-<slug>, named by the coordinator's reserve. Ask the "
                     "coordinator for a reserved branch; do not pick a number." % (branch or "(none)"))
    return int(m.group(1)), m.group(2), m.group(3)


def cmd_check_branch(args):
    repo = repo_root(args.repo)
    branch = args.branch or current_branch(repo)
    nn, item, slug = parse_branch(branch)
    # Only this migrated kit has a closed archive. Other projects can still
    # have lower-numbered tasks open while newer sessions reconcile.
    refs = main_refs(repo, args.remote, args.main)
    floor = 0
    for ref in refs or ["HEAD"]:
        data = ledger_json_at(repo, ref) or {}
        if data.get("prefix") == "KIT" and data.get("slug") == "zeroe-agentic":
            floor = max(floor, (data.get("zeroeLedger") or {}).get("since", 0))
    if floor and nn <= floor:
        raise Refuse("session %s belongs to the archive through %s" % (fmt(nn), floor))
    for ref in refs:
        briefs, closeouts = journal_at(repo, ref)
        clash = briefs.get(nn, []) + closeouts.get(nn, [])
        if clash:
            raise Refuse("session %s is already used on %s (%s). Two tasks have the same "
                         "number: stop and tell the coordinator." % (fmt(nn), ref, ", ".join(clash)))
    print("session: %s" % fmt(nn))
    print("item: %s" % item)
    print("slug: %s" % slug)
    print("branch: %s" % branch)
    print("brief: %s/BRIEF-session-%s-%s.md" % (BRIEFS_DIR, fmt(nn), slug))
    print("close-out: %s/SESSION-%s-close-out.md" % (BRIEFS_DIR, fmt(nn)))
    return 0


def repo_file(repo, rel):
    """The path of a Ledger file inside the repo, safe to write.

    Refuses if any part of the path (.ledger, the file) is a symlink, or if it resolves
    to a place outside the repo, so a crafted repo cannot make the script write elsewhere."""
    root = os.path.realpath(repo)
    path = root
    for part in rel.split("/"):
        path = os.path.join(path, part)
        if os.path.islink(path):
            raise Refuse("%s is a symlink. Ledger files are written only as plain files "
                         "inside the repo; replace the link with the real file or folder."
                         % os.path.relpath(path, root))
    real = os.path.realpath(path)
    if os.path.commonpath([root, real]) != root or real == root:
        raise Refuse("%s resolves to %s, outside the repo %s; nothing was written"
                     % (rel, real, root))
    return real


def edit_ledger_json(text, nn, sha):
    data = check_ledger_json(json.loads(text), LEDGER_JSON)
    counter = data.get("session", 0)
    zl = data.get("zeroeLedger") or {}
    rec = dict(zl.get("reconciled") or {})
    key = fmt(nn)
    if key in rec:
        if rec[key] == sha:
            return None, counter, counter
        raise Refuse("session %s was already reconciled with merge %s, not %s" % (key, rec[key], sha))
    since = zl.get("since", counter)
    rec[key] = sha
    new_zl = {"since": since, "reconciled": {k: rec[k] for k in sorted(rec, key=int)}}
    new_counter = max(counter, nn)
    want = dict(data, session=new_counter, zeroeLedger=new_zl)

    out = re.sub(r'("session"\s*:\s*)-?\d+', lambda m: m.group(1) + str(new_counter), text, count=1)
    zl_json = '"zeroeLedger": ' + json.dumps(new_zl)
    line_re = re.compile(r'^([ \t]*)"zeroeLedger"\s*:\s*\{.*\}(,?)[ \t]*$', re.M)
    if line_re.search(out):
        out = line_re.sub(lambda m: m.group(1) + zl_json + m.group(2), out, count=1)
    else:
        sess_re = re.compile(r'^([ \t]*)("session"\s*:\s*\d+)(,?)[ \t]*$', re.M)
        m = sess_re.search(out)
        if m:
            if m.group(3):
                repl = "%s%s,\n%s%s," % (m.group(1), m.group(2), m.group(1), zl_json)
            else:
                repl = "%s%s,\n%s%s" % (m.group(1), m.group(2), m.group(1), zl_json)
            out = out[:m.start()] + repl + out[m.end():]
    try:
        ok = json.loads(out) == want
    except ValueError:
        ok = False
    if not ok:  # the file was laid out in a way the small edit cannot follow
        out = json.dumps(want, indent=2, ensure_ascii=False) + "\n"
    return out, counter, new_counter


def cmd_reconcile(args):
    repo = repo_root(args.repo)
    nn = args.session
    branch = current_branch(repo)
    if not branch:
        raise Refuse("HEAD is not on a branch. Reconcile on its own branch, made from %s "
                     "after the merge." % args.main)
    if branch in PROTECTED:
        raise Refuse("reconcile never writes on %s. Make a branch from %s after the merge, "
                     "for example ledger-reconcile-%s." % (branch, args.main, fmt(nn)))
    if nn < 1:
        raise Refuse("the session number must be 1 or more (got %d)" % nn)
    merge = check_sha(args.merge)
    p = git(repo, "rev-parse", "--verify", "--quiet", "--end-of-options", merge + "^{commit}",
            check=False)
    if p is None or p.returncode != 0:
        raise Refuse("%s is not a commit in this repository" % merge)
    sha = p.stdout.strip()
    p = git(repo, "merge-base", "--is-ancestor", "--", sha, "HEAD", check=False)
    if p is None:   # git took too long: a failure, never a pass
        raise Refuse("could not check that %s is in this branch's history: git merge-base "
                     "took longer than %g seconds. Nothing was written; run it again."
                     % (sha[:7], git_timeout()))
    if p.returncode != 0:
        raise Refuse("%s is not in this branch's history: the work is not merged here. Make "
                     "the reconcile branch from %s after the merge." % (sha[:7], args.main))
    closeout = "%s/SESSION-%s-close-out.md" % (BRIEFS_DIR, fmt(nn))

    def has_closeout(commit):
        p = git(repo, "cat-file", "-e", "--end-of-options", "%s:%s" % (commit, closeout), check=False)
        return p is not None and p.returncode == 0

    if not has_closeout(sha):
        raise Refuse("the merge %s has no %s, so session %s is not merged by it"
                     % (sha[:7], closeout, fmt(nn)))
    parents = (git_out(repo, "rev-list", "--parents", "-n", "1", "--end-of-options", sha)
               or "").split()[1:]
    # The merge must be the one that brought the close-out in: present in the merge,
    # missing in its first parent (main before the merge). A later merge also holds the
    # close-out, and must not be recorded as this session's.
    if parents and has_closeout(parents[0]):
        raise Refuse("%s was already on %s before %s (it is in the first parent, %s), so "
                     "this commit is a later merge, not session %s's. Give the merge commit "
                     "that brought session %s in: git log --format='%%h %%s' --first-parent "
                     "-- %s" % (closeout, args.main, sha[:7], parents[0][:7], fmt(nn), fmt(nn),
                                closeout))
    # The merge must also be one main made itself: on main's first-parent line. A commit
    # that merged main into a session branch can pass the check above (the close-out came
    # from main, its second parent), but it is not the merge into main.
    refs = main_refs(repo, args.remote, args.main)
    if not refs:
        raise Refuse("there is no %s branch here to check the merge against" % args.main)
    on_main = False
    for ref in refs:
        line = git_out(repo, "rev-list", "--first-parent", "--end-of-options", ref)
        if line is None:
            raise Refuse("could not read the first-parent line of %s. Nothing was written; "
                         "run it again." % ref)
        if sha in line.split():
            on_main = True
            break
    if not on_main:
        raise Refuse("%s is not on %s's first-parent line (%s), so it is not a merge into "
                      "%s: it may be a merge of %s into a session branch. Give the merge "
                      "commit that brought session %s into %s: git log --format='%%h %%s' "
                      "--first-parent %s -- %s"
                      % (sha[:7], args.main, ", ".join(refs), args.main, args.main, fmt(nn),
                         args.main, args.main, closeout))
    briefs, _ = journal_at(repo, sha)
    subject = (git_out(repo, "log", "-1", "--format=%s", "--end-of-options", sha) or "").strip()
    pr, pr_from = None, ""
    for rx in PR_SUBJECT_RES:
        m = rx.search(subject)
        if m:
            pr, pr_from = m.group(1), "from the merge subject"
            break
    if pr is None:   # decision 28's "Merge session NN: ..." names no pull request
        text_co = git_out(repo, "show", "--end-of-options", "%s:%s" % (sha, closeout)) or ""
        m = PR_LINE_RE.search(text_co)
        if m:
            pr, pr_from = m.group(1), "from the close-out's PR: line"
    path = repo_file(repo, LEDGER_JSON)
    if not os.path.isfile(path):
        raise Refuse("%s is missing: this repo has no Ledger" % LEDGER_JSON)
    with open(path) as f:
        text = f.read()
    try:
        new_text, before, after = edit_ledger_json(text, nn, sha)
    except ValueError:
        raise Refuse("%s is not valid JSON" % LEDGER_JSON)
    key = repo_key(repo, args.remote, args.repo_key)
    # Order, so a stop halfway leaves nothing a rerun cannot finish: every check above and
    # the reservations read (under their lock) come before any write. Then ledger.json, the
    # record in the repo, and last the reservation, the note outside it. If it stops between
    # the two, running the same reconcile again finds ledger.json done ("unchanged") and
    # marks the reservation.
    with Reservations(key) as res:
        if new_text is not None:
            write_atomic(path, new_text)
        r = res.find(nn)
        if r is not None and r.get("state") != "reconciled":
            r["state"] = "reconciled"
            r["merge"] = sha
            r["reconciledAt"] = now()
            res.save()
    print("session: %s" % fmt(nn))
    print("merge: %s (%s)" % (sha[:7], sha))
    print("merge subject: %s" % subject)
    print("pull request: %s" % ("#%s (%s)" % (pr, pr_from) if pr else
                                "not named in the merge subject or the close-out"))
    if len(parents) < 2:
        print("note: %s is not a merge commit; the loop merges with a merge commit (decision 16)" % sha[:7])
    print("close-out: %s" % closeout)
    print("brief: %s" % ", ".join(briefs.get(nn, ["none found"])))
    if new_text is None:
        print("counter: %d, unchanged (session %s was already reconciled with this merge)" % (before, fmt(nn)))
    else:
        print("counter: %d -> %d in %s" % (before, after, LEDGER_JSON))
    return 0


REL_PATH_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9._/-]{0,199}$")
PREFIX_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_-]{0,29}$")


def check_rel_path(value, what):
    """A plain path inside the repo: no leading - / or :, no .. part, no //."""
    if (not isinstance(value, str) or not REL_PATH_RE.match(value) or "//" in value
            or ".." in value.split("/")):
        raise Refuse("%s must be a plain path inside the repo, like docs/decisions.md "
                     "(got %r)" % (what, value))
    return value.rstrip("/")


def ledger_files(repo, journal=True):
    """The Ledger's own files, where item IDs live (KIT-251, item 6): the queue, the variance
    log, the scoreboard, the bugs log, .ledger/ledger.json, the journal under docs/briefs/,
    and the file or files .ledger/ledger.json's adopted map names as its tasks (a plan the
    Ledger reads). Never every Markdown file: an example ID in another doc (the wave 0 pass
    once wrote KIT-999) must not move next-id. With journal=False the briefs and close-outs
    are left out, so only the item files remain (KIT-470)."""
    path = repo_file(repo, LEDGER_JSON)
    if not os.path.isfile(path):
        raise Refuse("%s is missing: this repo has no Ledger, so it has no Ledger files to "
                     "read item IDs from" % LEDGER_JSON)
    with open(path) as f:
        try:
            data = check_ledger_json(json.load(f), LEDGER_JSON)
        except ValueError:
            raise Refuse("%s is not valid JSON" % LEDGER_JSON)
    prefix = data.get("prefix")
    if not isinstance(prefix, str) or not PREFIX_RE.match(prefix):
        raise Refuse('%s has no "prefix" of letters, digits, _ and -, so the Ledger files '
                     "cannot be named (got %r)" % (LEDGER_JSON, prefix))
    files = ["%s_OPEN_ITEMS.md" % prefix, "%s_VARIANCE_LOG.md" % prefix,
             "docs/%s_BUILD_STATUS.md" % prefix, "docs/bugs/bugs_log.md", LEDGER_JSON]
    if journal:
        files.append(BRIEFS_DIR)
    adopted = data.get("adopted")
    tasks = adopted.get("tasks") if isinstance(adopted, dict) else None
    for t in ([tasks] if isinstance(tasks, str) else tasks if isinstance(tasks, list) else []):
        files.append(check_rel_path(t, '%s\'s "adopted.tasks"' % LEDGER_JSON))
    return files


def items_in_use(repo, kind, reservations, branches, held_only=False, minted=()):
    """Item numbers of one kind already in use, each with where it was seen first.

    The one lookup for item IDs: next-id and mint count above it, reserve refuses what is
    in it. By default (next-id, mint) it counts the Ledger's item files in the working tree
    (ledger_files without the journal), the items of all reservations, every recorded mint
    and the session branch names (ex15 is EX-15), so a minted number is never one that
    exists. Briefs and close-outs do not count: a close-out citing an example ID in a test
    note once moved next-id from KIT-315 to KIT-470 (KIT-470). With
    held_only (reserve and next) it counts only what another session holds: a reservation
    that is reserved or merged but not reconciled, and a session branch, except the branch
    of an abandoned reservation. A file mention or a mint never counts then: an open item
    in the queue is what a session is reserved to work on.
    """
    found = {}

    def add(n, why):
        found.setdefault(n, why)

    if not held_only:
        # The Ledger's item files in the working tree, each pathspec literal and from the top.
        # git grep exits 1 when nothing matches. Anything else (a timeout, exit 2 or more)
        # means the files were not read, so the answer would be wrong: refuse instead.
        specs = [":(top,literal)" + f for f in ledger_files(repo, journal=False)]
        p = git(repo, "grep", "-h", "-o", "-I", "-E", r"(^|[^A-Za-z0-9])%s-[0-9]+" % kind,
                "--", *specs, check=False)
        if p is None or p.returncode > 1:
            raise Refuse("could not read the Ledger files for %s- items (git grep %s)" % (
                kind, "timed out" if p is None else "failed: %s" % p.stderr.strip()))
        for m in re.finditer(r"%s-(\d+)" % kind, p.stdout if p.returncode == 0 else ""):
            add(int(m.group(1)), "a Ledger file")
        for rec in minted:
            m = re.match(r"^%s-(\d+)$" % kind, rec.get("id", ""))
            if m:
                add(int(m.group(1)), "minted on %s" % rec.get("branch", "a branch"))
    dropped = set()
    for r in reservations:
        state = r.get("state", "reserved")
        if held_only and state in ("abandoned", "reconciled"):
            if state == "abandoned":
                dropped.add(r.get("branch"))
            continue
        m = re.match(r"^%s-?(\d+)$" % kind, str(r.get("item", "")).upper())
        if m:
            add(int(m.group(1)), "reserved for session %s (%s)" % (
                fmt(r.get("session", 0)), state))
    for name, where in branches:
        m = BRANCH_RE.match(name)
        if m and name not in dropped:
            im = re.match(r"^%s(\d+)$" % kind.lower(), m.group(2))
            if im:
                add(int(im.group(1)), where)
    return found


def labelled_branches(remote, local, tracking, on_remote):
    """session_branches' three lists as one list of (name, where it was seen)."""
    return ([(n, "local branch %s" % n) for n in local]
            + [(n, "branch %s/%s" % (remote, n)) for n in tracking]
            + [(n, "branch %s on the remote" % n) for n in (on_remote or [])])


def check_item_free(repo, item, reservations, branches):
    """Refuse an item like EX-12 that another session already holds: next-id's lookup,
    held_only. An item with no number is not an ID next-id hands out, so it is not checked."""
    m = re.match(r"^([A-Z]{1,10})-?(\d+)$", item)
    if not m:
        return
    kind, n = m.group(1), int(m.group(2))
    found = items_in_use(repo, kind, reservations, branches, held_only=True)
    if n in found:
        raise Refuse("the item %s is already in use: %s. Take a new item from next-id %s, "
                     "or an open item no other session holds." % (item, found[n], kind))


def id_on_main(repo, args, kind, n):
    """True when an item ID is in the Ledger's own files on main (local or origin/, as last
    fetched): a reconcile that minted it has merged, so it is an open item there. Only the
    item files count: a brief or close-out on main citing the ID is no proof the mint merged
    (KIT-472)."""
    specs = [":(top,literal)" + f for f in ledger_files(repo, journal=False)]
    pattern = r"(^|[^A-Za-z0-9])%s-%d([^0-9]|$)" % (kind, n)
    for ref in main_refs(repo, args.remote, args.main):
        p = git(repo, "grep", "-q", "-I", "-E", pattern, ref, "--", *specs, check=False)
        if p is None or p.returncode > 1:
            raise Refuse("could not read the Ledger files on %s for %s-%d (git grep %s)" % (
                ref, kind, n, "timed out" if p is None else "failed: %s" % p.stderr.strip()))
        if p.returncode == 0:
            return True
    return False


def minted_elsewhere(repo, args, kind, n, minted):
    """The branch that minted an item ID, when that mint has not reached main: recorded on a
    branch that is neither main nor the branch this runs on, and not in main's Ledger files.
    None otherwise."""
    here = current_branch(repo)
    for rec in minted:
        if rec.get("id") != "%s-%d" % (kind, n):
            continue
        branch = rec.get("branch") or "(no branch)"
        if branch in (args.main, here):
            continue
        if not id_on_main(repo, args, kind, n):
            return branch
    return None


def check_not_minted_elsewhere(repo, args, item, data, branches):
    """Refuse an item a reconcile minted on another branch that has not reached main
    (KIT-311). A Markdown mention still never blocks; a minted ID on main is an open item."""
    m = re.match(r"^([A-Z]{1,10})-?(\d+)$", item)
    if not m:
        return
    kind, n = m.group(1), int(m.group(2))
    branch = minted_elsewhere(repo, args, kind, n, data.get("minted", []))
    if branch is None:
        return
    found = items_in_use(repo, kind, data["reservations"],
                         labelled_branches(args.remote, *branches),
                         minted=data.get("minted", []))
    nxt = max(found) + 1 if found else 1
    raise Refuse("the item %s-%d was minted on the branch %s, which has not reached %s: it is "
                 "a new item with its own meaning. Take next-id %s's answer, %s-%d, or an open "
                 "item no other session holds." % (kind, n, branch, args.main, kind, kind, nxt))


def next_free_id(repo, args, kind, data):
    """next-id's answer, from the reservations file's data (read under its lock)."""
    try:
        branches = session_branches(repo, args.remote, args.offline)
    except Refuse:
        if not args.offline:
            raise
        branches = [], [], None
    found = items_in_use(repo, kind, data["reservations"],
                         labelled_branches(args.remote, *branches),
                         minted=data.get("minted", []))
    return (max(found) + 1 if found else 1), found


def check_kind(value):
    kind = (value or "").upper()
    if not re.match(r"^[A-Z]{1,10}$", kind):
        raise Refuse("the kind must be capital letters, like EX, OQ, V, VAR or BUG (got %r)" % value)
    return kind


def cmd_next_id(args, record):
    """The next free item ID of a kind (EX, OQ, V, VAR, BUG). With record (mint, the
    reconcile), the ID is written to the reservations file under its lock, so a next-id or
    mint run before the reconcile merges never gives it out again (W0-11: the reconcile
    minted KIT-170 on its branch while the coordinator handed KIT-170 to a task)."""
    repo = repo_root(args.repo)
    kind = check_kind(args.kind)
    key = repo_key(repo, args.remote, args.repo_key)
    with Reservations(key) as res:
        if record:
            # Held for the whole lookup, so two mints at once get two IDs.
            n, found = next_free_id(repo, args, kind, res.data)
            res.data.setdefault("minted", []).append({
                "id": "%s-%d" % (kind, n), "branch": current_branch(repo) or "(no branch)",
                "mintedAt": now()})
            res.save()
        else:
            data = {"reservations": list(res.data["reservations"]),
                    "minted": list(res.data.get("minted", []))}
    if not record:
        n, found = next_free_id(repo, args, kind, data)
    print("%s: %s-%d" % ("minted" if record else "next", kind, n))
    if found:
        top = max(found)
        print("highest in use: %s-%d (%s)" % (kind, top, found[top]))
    if record:
        print("recorded: yes, in %s" % res.path)
    return 0


# ---------------------------------------------------------------- decision numbers

DECISION_ROW_RE = re.compile(r"^\|\s*(\d{1,6})\s*\|")


def highest_decision(text):
    """The highest number in the first column of a table whose header's first cell is #.
    Other tables (the decisions log's "Pinned versions", for example) never count."""
    top, in_table, counting = 0, False, False
    for line in text.splitlines():
        s = line.strip()
        if not s.startswith("|"):
            in_table = counting = False
            continue
        if not in_table:
            in_table = True
            counting = s.strip("|").split("|")[0].strip() == "#"
            continue
        m = DECISION_ROW_RE.match(s) if counting else None
        if m:
            top = max(top, int(m.group(1)))
    return top


def decisions_file(repo, args, refs):
    """--decisions-file, else the adopted map's "decisions" in main's .ledger/ledger.json."""
    if args.decisions_file:
        return check_rel_path(args.decisions_file, "--decisions-file")
    for ref in refs:
        adopted = (ledger_json_at(repo, ref) or {}).get("adopted")
        name = adopted.get("decisions") if isinstance(adopted, dict) else None
        if name:
            return check_rel_path(name, '"adopted.decisions" in %s on %s' % (LEDGER_JSON, ref))
    raise Refuse('%s on %s names no decisions file (its "adopted.decisions"); pass '
                 "--decisions-file <path>" % (LEDGER_JSON, args.main))


def target_session(value):
    """A task named by its session number (81, 081) or its session branch."""
    if re.match(r"^\d{1,6}$", value or ""):
        return int(value), None
    if BRANCH_RE.match(value or ""):
        return int(BRANCH_RE.match(value).group(1)), value
    raise Refuse("name the task by its reserved session number, like 81, or its branch, "
                 "session-NN-<item>-<slug> (got %r)" % value)


def cmd_reserve_decision(args):
    repo = repo_root(args.repo)
    nn, branch = target_session(args.task)
    refs = main_refs(repo, args.remote, args.main)
    if not refs:
        raise Refuse("there is no %s branch here to read the decisions file from" % args.main)
    path = decisions_file(repo, args, refs)
    top, top_ref = None, None
    for ref in refs:
        text = git_out(repo, "show", "--end-of-options", "%s:%s" % (ref, path))
        if text is not None and (top is None or highest_decision(text) > top):
            top, top_ref = highest_decision(text), ref
    if top is None:
        raise Refuse("%s is not on %s (%s), so its highest decision cannot be read"
                     % (path, args.main, ", ".join(refs)))
    key = repo_key(repo, args.remote, args.repo_key)
    with Reservations(key) as res:
        r = res.find(nn)
        if r is None:
            raise Refuse("session %s has no reservation here, so it cannot hold a decision "
                         "number. Reserve the task first (reserve <item> <slug>), then give "
                         "its session number or branch." % fmt(nn))
        if branch is not None and r.get("branch") != branch:
            raise Refuse("session %s is reserved for the branch %s, not %s"
                         % (fmt(nn), r.get("branch"), branch))
        if r.get("state", "reserved") in ("abandoned", "reconciled"):
            raise Refuse("session %s is %s, so it holds no reservation of its own any more"
                         % (fmt(nn), r.get("state")))
        live = {}
        for other in res.data["reservations"]:
            if other.get("state", "reserved") in ("abandoned", "reconciled"):
                continue   # released: abandoned never merged; reconciled is on main
            for d in other.get("decisions", []):
                live.setdefault(d, fmt(other.get("session", 0)))
        n = max([top] + list(live)) + 1
        r.setdefault("decisions", []).append(n)
        res.save()
    print("decision: %d" % n)
    print("session: %s" % fmt(nn))
    print("branch: %s" % r.get("branch", ""))
    print("highest in %s: %d (%s)" % (path, top, top_ref))
    if live:
        print("held by live reservations: %s" % ", ".join(
            "%d (session %s)" % (d, live[d]) for d in sorted(live)))
    print("recorded: yes, in %s" % res.path)
    return 0


def cmd_abandon(args):
    repo = repo_root(args.repo)
    key = repo_key(repo, args.remote, args.repo_key)
    with Reservations(key) as res:
        r = res.find(args.session)
        if r is None:
            raise Refuse("session %s was never reserved here" % fmt(args.session))
        if r.get("state") == "reconciled":
            raise Refuse("session %s is merged and reconciled; it cannot be abandoned" % fmt(args.session))
        r["state"] = "abandoned"
        r["abandonedAt"] = now()
        if args.reason:
            r["reason"] = args.reason
        res.save()
    print("session: %s abandoned. The number is not handed out again." % fmt(args.session))
    return 0


def cmd_list(args):
    repo = repo_root(args.repo)
    key = repo_key(repo, args.remote, args.repo_key)
    with Reservations(key) as res:
        rows = list(res.data["reservations"])
        minted = list(res.data.get("minted", []))
    print("reservations (%s):" % res.path)
    for r in sorted(rows, key=lambda r: r.get("session", 0)):
        decs = r.get("decisions", [])
        print("  %s  %-10s %s%s" % (fmt(r.get("session", 0)), r.get("state", "?"),
                                    r.get("branch", ""),
                                    "  decisions %s" % " ".join(map(str, decs)) if decs else ""))
    if not rows:
        print("  none")
    if minted:
        print("minted by a reconcile: %s" % " ".join(
            "%s (%s)" % (m.get("id"), m.get("branch", "?")) for m in minted))
    try:
        local, tracking, on_remote = session_branches(repo, args.remote, args.offline)
    except Refuse as e:
        print("note: %s" % e)
        local, tracking, on_remote = session_branches(repo, args.remote, True)
    print("session branches: local %s; %s/ last fetched %s; on the remote %s" % (
        " ".join(local) or "none", args.remote, " ".join(tracking) or "none",
        "not read" if on_remote is None else (" ".join(on_remote) or "none")))
    refs = main_refs(repo, args.remote, args.main)
    if not refs:
        print("main: no %s branch found" % args.main)
        return 0
    ref = refs[-1] if len(refs) > 1 and not args.offline else refs[0]
    briefs, closeouts = journal_at(repo, ref)
    lj = ledger_json_at(repo, ref) or {}
    counter = lj.get("session", 0) if isinstance(lj.get("session", 0), int) else 0
    zl = lj.get("zeroeLedger")
    reconciled = {int(k) for k in ((zl or {}).get("reconciled") or {}) if str(k).isdigit()}
    since = (zl or {}).get("since", counter) if zl else counter
    waiting = [n for n in sorted(closeouts) if n not in reconciled and n > since]
    print("on %s: counter %d; reconciled %s" % (ref, counter, " ".join(fmt(n) for n in sorted(reconciled)) or "none"))
    print("merged, not reconciled: %s" % (" ".join(fmt(n) for n in waiting) or "none"))
    unpaired = [n for n in sorted(briefs) if n not in closeouts]
    if unpaired:
        print("brief with no close-out on %s: %s" % (ref, " ".join(fmt(n) for n in unpaired)))
    return 0


def main(argv):
    os.umask(0o077)   # as the register (umask 077) and restore-sessions (os.umask(0o077))
    ap = argparse.ArgumentParser(prog="zeroe-ledger", description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)

    def common(p):
        p.add_argument("--repo", default=".", help="the repository (default: here)")
        p.add_argument("--remote", default="origin")
        p.add_argument("--main", default="main", help="the branch where work is merged")
        p.add_argument("--repo-key", help="name of the file under ~/.zeroe-agentic/ledger/")

    for name in ("reserve", "next"):
        p = sub.add_parser(name)
        p.add_argument("item")
        p.add_argument("slug")
        p.add_argument("--offline", action="store_true",
                       help="do not ask the remote; use the branches last fetched")
        p.add_argument("--json", action="store_true")
        p.add_argument("--verbose", action="store_true", help="list every number in use")
        common(p)
    p = sub.add_parser("check-branch", description="Reject missing numbers, journal clashes and archived kit numbers. A reservation may be on another Mac.")
    p.add_argument("--branch", help="default: the current branch")
    common(p)
    p = sub.add_parser("reconcile")
    p.add_argument("session", type=int)
    p.add_argument("merge")
    common(p)
    for name in ("next-id", "mint"):
        p = sub.add_parser(name)
        p.add_argument("kind", help="EX, OQ, V, VAR, BUG, or the project's own")
        p.add_argument("--offline", action="store_true")
        common(p)
    p = sub.add_parser("reserve-decision")
    p.add_argument("task", help="the reserved session's number (81) or its branch")
    p.add_argument("--decisions-file",
                   help='default: "adopted.decisions" in main\'s .ledger/ledger.json')
    common(p)
    p = sub.add_parser("abandon")
    p.add_argument("session", type=int)
    p.add_argument("--reason")
    common(p)
    p = sub.add_parser("list")
    p.add_argument("--offline", action="store_true")
    common(p)

    args = ap.parse_args(argv)
    try:
        args.remote = check_remote(args.remote)
        args.main = check_main(args.main)
        if args.cmd == "reserve":
            return cmd_reserve(args, True)
        if args.cmd == "next":
            return cmd_reserve(args, False)
        if args.cmd == "check-branch":
            return cmd_check_branch(args)
        if args.cmd == "reconcile":
            return cmd_reconcile(args)
        if args.cmd == "abandon":
            return cmd_abandon(args)
        if args.cmd == "next-id":
            return cmd_next_id(args, False)
        if args.cmd == "mint":
            return cmd_next_id(args, True)
        if args.cmd == "reserve-decision":
            return cmd_reserve_decision(args)
        return cmd_list(args)
    except Refuse as e:
        print("REFUSED: %s" % e, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
