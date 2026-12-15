#!/usr/bin/env python3
"""Where the plan's usage goes: weighted token counts by role in the loop, account, model and
effort, this repo's task and merged pull request (plan task "Find where the usage goes, then cut
it", G102).

  usage-by-role.py --projects DIR --run-dir DIR [--run-dir DIR ...] [--reviews DIR ...]
                   [--since DATE] [--until DATE] [--format md|json]
  usage-by-role.py --projects DIR --run-dir DIR [--reviews DIR ...] [--until DATE] --weekly-line

  --projects    the folder of Claude Code's session logs (on a Mac, ~/.claude/projects). Every
                path is the caller's: this script has no default folder.
  --run-dir     a coordinator run folder, holding state.json and reviews/ (repeatable). Pass
                runs of this repo only: every pull request of a run is counted as this repo's task
  --reviews     another folder of review runs, such as a stand-in run's reviews/, added to the
                first --run-dir's own (repeatable). A review folder reached twice counts once
  --since       start of the window, an ISO date or time (UTC when no zone is given).
                Default: 7 days before --until
  --until       end of the window. A bare date means the end of that day. Default: now
  --weekly-line one line for the morning summary: the 7 days to --until against the 7 before

What it reads, and nothing else:
  - session logs, <projects>/<folder>/<session id>.jsonl, and a session's subagents' logs,
    <projects>/<folder>/<session id>/subagents/*.jsonl. From each line: type, timestamp,
    requestId, uuid, cwd, gitBranch, entrypoint, effort, message.model and the four counts in
    message.usage. To tell a person's own prompt from a tool result (for active time) it reuses
    /usage-report's _is_person, which looks only at the types of content blocks. Each line is
    parsed as JSON, so its text passes through memory, but the script never uses, keeps or prints
    the text of a message. The same requestId on several lines counts once.
  - <run-dir>/state.json: repo_path, settings.workspaces_root, and each worker's worktree,
    branch, task_id, pr, parent and started_at, and each pull request's branch, fix_rounds and
    status.
  - <run-dir>/reviews/pr-<N>-<time>.<random>/claude-<reviewer>.json, one per reviewer, such as
    claude-security.json and claude-qa.json, written by the kit's review runner (review runs use
    claude -p --no-session-persistence, so they leave no session log): usage, num_turns and the
    model names in modelUsage. Each file is one reviewer run; the folder is the pull request's
    review run. Its .err files and anything else are not read. A folder with no
    claude-<reviewer>.json is listed as skipped, with a count, never counted as zero.
It opens no file outside the folders given, skips a file whose real path leads out of them, and
opens the real path it checked.

Roles, one per session:
  coordinator       an interactive session (entrypoint cli) in a run's main checkout (repo_path)
  worker build      a session in a worker's worktree, matched through state.json's worktree and
                    branch, and the started_at closest before the session's start
  worker fix round  the same, when the worker has a parent, or when its pull request has
                    fix_rounds > 0 and the session is not the first of its worker
  review run        a review folder's claude-<reviewer>.json files
  helper            a claude -p session (entrypoint sdk-...) in a run's main checkout, which is
                    not a review, such as a Confluence sync, and the coordinator's own subagents
  temp folder       a session in /tmp, /private/tmp or /var/folders
  other projects (hands-on)   any other folder: shown as that one line, never by name
  unclassified      a session in a run's folders that fits none of these, or with no folder
Any other session's subagents show under its role as "<role> > subagents", so a worker's stay
with its worker (folded into the hands-on and unclassified lines).

Weighted usage = input x1 + cache write x1.25 + cache read x0.1 + output x5: the API's relative
prices. It is a relative measure, not the plan's limit and not money.

Account: both Claude accounts write into the same projects folder, and none of the fields above
says which account a session ran on, so the report shows "account: unknown" and says so.

A merged pull request counts in the window that holds its last activity (its last call or
review run), with all of its usage, so its cost per pull request is whole.

Run it with python3 -I. Bad input never stops it: a line or file it cannot read is skipped and
counted.
"""

import argparse
import datetime as dt
import importlib.util
import json
import os
import re
import stat
import sys
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True


def _load_usage_report():
    """/usage-report's script, loaded as a module (its main() does not run): the session-log
    reader and its helpers are shared, not copied."""
    path = HERE / "2026-12-06-usage-report.py"
    spec = importlib.util.spec_from_file_location("zeroe_usage_report", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


U = _load_usage_report()
R = U.R

TYPES = U.TOKEN_TYPES
WEIGHTS = {"input": 1.0, "cacheCreation": 1.25, "cacheRead": 0.1, "output": 5.0}
WEIGHT_NOTE = ("Weighted usage is a relative measure: input x1, cache write x1.25, cache read "
               "x0.1, output x5, the API's relative prices. It is not the plan's limit, and not money.")
ACCOUNT_NOTE = ("Account: unknown. Both Claude accounts write into the same projects folder, and "
                "no field this report reads says which account a session ran on, so it cannot "
                "split usage by account.")
PR_NOTE = ("A merged pull request is counted in the window that holds its last activity, with "
           "all of its usage, before the window too.")

COORD, BUILD, FIX, REVIEW = "coordinator", "worker build", "worker fix round", "review run"
HELPER, TEMP, HANDS_ON, UNCLASSIFIED = "helper", "temp folder", "other projects (hands-on)", "unclassified"
SUB = " > subagents"
ROLES = [COORD, BUILD, FIX, REVIEW, HELPER, TEMP, HANDS_ON, UNCLASSIFIED]
NO_SUB_ROW = (HANDS_ON, UNCLASSIFIED)   # their subagents fold into the one line
TEMP_ROOTS = ("/tmp", "/private/tmp", "/var/folders", "/private/var/folders")
NOT_RECORDED = "(not recorded)"
NO_TASK = "(no task: coordinator, helpers, temp folders)"

BRANCH = re.compile(r"^[A-Za-z0-9._/-]{1,120}$")
REVIEW_DIR = re.compile(r"^pr-(\d{1,6})-(\d{8}T\d{6}Z)\.[A-Za-z0-9]{1,40}$")
PR_URL = re.compile(r"/pull/(\d{1,6})/?$")
RUN_ID = re.compile(r"^run_[A-Za-z0-9]{1,40}$")
START_SLACK = 600   # a worker's session may start a little before its record in state.json
WEEK = 7 * 86400
SESSIONS_SHOWN = 30


def die(msg):
    print("usage-by-role: " + msg, file=sys.stderr)
    sys.exit(2)


# ---------- small helpers

def new_counts():
    return {t: 0 for t in TYPES}


def add_counts(a, b):
    for t in TYPES:
        a[t] += b[t]


def weighted(c):
    return sum(c[t] * WEIGHTS[t] for t in TYPES)


def context(c):
    """The size of one call's prompt: everything it read in, cached or not."""
    return c["input"] + c["cacheCreation"] + c["cacheRead"]


def inside(path, root):
    """True when path is root or a folder in it. Plain strings: nothing is opened."""
    if not isinstance(path, str) or not isinstance(root, str) or not path or not root:
        return False
    p, r = os.path.normpath(path), os.path.normpath(root)
    return p == r or p.startswith(r.rstrip("/") + "/")


def within(path, root):
    """The file's real path when it is inside the folder's real path, else None. The caller
    opens the path returned, the one that was checked: a link that leads out of a folder the
    caller gave is never opened."""
    rp, rr = os.path.realpath(path), os.path.realpath(root)
    return rp if rp.startswith(rr.rstrip(os.sep) + os.sep) else None


def stamp(text):
    """A state.json time (2026-12-08T13:20:00Z) as seconds, or None."""
    return U._ts(text) if isinstance(text, str) else None


def task_label(branch):
    if not isinstance(branch, str) or not BRANCH.match(branch):
        return "(branch not readable)"
    return U.ledger_task(branch) or branch


# ---------- the session logs

def new_part():
    return {"cwd": None, "entrypoint": None, "branch": None, "first": None, "last": None,
            "calls": [], "intervals": []}


def read_logs(root):
    """session id -> {"own": part, "sub": part}: the session's own log and its subagents' logs.
    A part keeps its folder, entrypoint, branch, first and last times, its calls as
    (time, model, effort, counts), and its active intervals. Returns (sessions, bad)."""
    sessions = {}
    seen = set()
    bad = 0
    for path in U.log_files(root):
        real = within(path, root)
        if real is None:
            bad += 1
            continue
        sub = path.parent.name == "subagents"
        sid = path.parent.parent.name if sub else path.stem
        if not R.SESSION_ID.match(sid):
            bad += 1
            continue
        part = sessions.setdefault(sid, {"own": new_part(), "sub": new_part()})["sub" if sub else "own"]
        prev = None
        try:
            part["cwd"] = part["cwd"] or U._first_cwd(real)
            for e in U.log_entries(real):
                if e is None:
                    bad += 1
                    continue
                t = U._ts(e.get("timestamp"))
                if t is None:
                    continue   # summaries and other lines that belong to no moment of a session
                part["first"] = t if part["first"] is None else min(part["first"], t)
                part["last"] = t if part["last"] is None else max(part["last"], t)
                if part["entrypoint"] is None and isinstance(e.get("entrypoint"), str):
                    part["entrypoint"] = e["entrypoint"]
                if isinstance(e.get("gitBranch"), str) and e["gitBranch"] not in ("", "HEAD"):
                    part["branch"] = e["gitBranch"]
                if prev is not None and 0 < t - prev <= U.IDLE_CAP and not U._is_person(e):
                    part["intervals"].append((prev, t))
                prev = t
                u = U.entry_usage(e)
                if u is None:
                    continue
                counts, field_bad = u
                if counts is None:
                    bad += field_bad
                    continue
                key = next((x for x in (e.get("requestId"), e.get("uuid")) if isinstance(x, str) and x), None)
                if key is not None:
                    if key in seen:
                        continue
                    seen.add(key)
                bad += field_bad   # after the repeat check, as /usage-report counts it
                model = e["message"].get("model")
                model = model if isinstance(model, str) and R.MODEL.match(model) else NOT_RECORDED
                effort = e.get("effort") if e.get("effort") in R.EFFORTS else NOT_RECORDED
                c = new_counts()
                c.update(counts)
                part["calls"].append((t, model, effort, c))
        except OSError:
            bad += 1
    return sessions, bad


# ---------- the run folders

def load_runs(run_dirs):
    runs = []
    for i, d in enumerate(run_dirs, 1):
        try:
            real = within(d / "state.json", d)
            if real is None:
                raise OSError
            with open(real) as f:
                st = json.load(f)
            if not isinstance(st, dict):
                raise ValueError
        except (OSError, ValueError, RecursionError):
            die("--run-dir %d has no state.json that can be read." % i)
        rid = st.get("run_id") if isinstance(st.get("run_id"), str) and RUN_ID.match(st["run_id"]) else "run %d" % i
        workers = {k: w for k, w in (st.get("workers") or {}).items()
                   if isinstance(w, dict) and isinstance(w.get("worktree"), str)} \
            if isinstance(st.get("workers"), dict) else {}
        prs = {k: p for k, p in (st.get("prs") or {}).items() if isinstance(p, dict)} \
            if isinstance(st.get("prs"), dict) else {}
        settings = st.get("settings") if isinstance(st.get("settings"), dict) else {}
        repo_path = st.get("repo_path") if isinstance(st.get("repo_path"), str) else None
        ws_root = settings.get("workspaces_root") if isinstance(settings.get("workspaces_root"), str) else None
        # The run's own folders: a session in them that fits no role is unclassified, not hands-on.
        area = [repo_path] if repo_path else []
        for w in workers.values():
            area.append(w["worktree"])
            parent = os.path.dirname(os.path.normpath(w["worktree"]))
            if ws_root and inside(parent, ws_root) and os.path.normpath(parent) != os.path.normpath(ws_root):
                area.append(parent)
        runs.append({"id": rid, "dir": d, "repo_path": repo_path, "workers": workers, "prs": prs,
                     "area": area})
    return runs


def pr_of_worker(run, w):
    url = w.get("pr")
    if isinstance(url, str) and url in run["prs"]:
        return url
    for u, p in run["prs"].items():
        if p.get("branch") and p.get("branch") == w.get("branch"):
            return u
    return url if isinstance(url, str) else None


def pr_number(url):
    m = PR_URL.search(url or "")
    return int(m.group(1)) if m else None


def read_reviewer(path, root):
    """One reviewer's claude-<reviewer>.json as {"counts", "model", "turns"}, and the count of
    what could not be read. The file opened is the real path within() checked."""
    real = within(path, root)
    if real is None:
        return None, 1
    fd = None
    try:
        # Only a plain file: O_NOFOLLOW refuses a link swapped in after the check, O_NONBLOCK
        # keeps a pipe from holding the open, and the type is checked on what was opened.
        fd = os.open(real, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise OSError
        with os.fdopen(fd) as f:
            fd = None   # the file object closes it now
            data = json.load(f)
        if not isinstance(data, dict):
            raise ValueError
    except (OSError, ValueError, RecursionError):
        return None, 1
    finally:
        if fd is not None:
            os.close(fd)
    counts, bad = U.usage_counts(data.get("usage"))
    if counts is None:
        return None, bad
    c = new_counts()
    c.update(counts)
    mu = data.get("modelUsage")
    models = sorted(k for k in mu if isinstance(k, str) and R.MODEL.match(k)) if isinstance(mu, dict) else []
    model = models[0] if len(models) == 1 else ("several: " + ", ".join(models) if models else NOT_RECORDED)
    turns = data.get("num_turns")
    turns = turns if isinstance(turns, int) and not isinstance(turns, bool) and turns > 0 else None
    return {"counts": c, "model": model, "turns": turns}, bad


def read_reviews(runs, extra=()):
    """One record per review run, a reviews/pr-<N>-<time>.<random>/ folder: its run, pull
    request, time, and one entry per reviewer, each claude-<reviewer>.json the review runner
    wrote (its .err files and anything else are not read). extra holds more folders of review
    runs (--reviews), counted under the first run. A folder reached twice counts once.
    Returns (reviews, bad, skipped): skipped names the folders with no claude-<reviewer>.json
    that could be read."""
    out, bad, skipped = [], 0, []
    roots = [(run, run["dir"] / "reviews") for run in runs] + [(runs[0], Path(d)) for d in extra]
    done = set()
    for run, root in roots:
        by_number = {pr_number(u): u for u in run["prs"] if pr_number(u) is not None}
        if not root.is_dir():
            continue
        for folder in sorted(root.iterdir()):
            real = within(folder, root)
            if real is None:   # a link that leads out of the folder
                bad += 1
                continue
            if real in done or not os.path.isdir(real):   # counted already, or a loose file
                continue
            done.add(real)
            m = REVIEW_DIR.match(folder.name)
            if not m:
                bad += 1
                continue
            try:
                t = dt.datetime.strptime(m.group(2), "%Y%m%dT%H%M%SZ").replace(tzinfo=dt.timezone.utc).timestamp()
            except ValueError:   # digits that are not a date, such as month 13
                bad += 1
                continue
            files = sorted(Path(real).glob("claude-*.json"))
            if not files:
                skipped.append(folder.name)
                continue
            reviewers = []
            for path in files:
                r, fbad = read_reviewer(path, real)
                bad += fbad
                if r is not None:
                    reviewers.append(r)
            if not reviewers:   # every claude-<reviewer>.json failed to read
                skipped.append(folder.name)
                continue
            c = new_counts()
            for r in reviewers:
                add_counts(c, r["counts"])
            n = int(m.group(1))
            out.append({"run": run, "number": n, "url": by_number.get(n), "t": t, "counts": c,
                        "reviewers": reviewers})
    # The first review of a pull request is its review; every later one ran again.
    seen = set()
    for r in sorted(out, key=lambda r: r["t"]):
        key = (r["run"]["id"], r["number"])
        r["again"] = key in seen
        seen.add(key)
    return out, bad, skipped


# ---------- roles

def _pick(s, k):
    return s["own"][k] if s["own"][k] is not None else s["sub"][k]


def classify(sessions, runs):
    """Sets each session's role, and for a worker its run, worker, task and pull request."""
    by_worker = defaultdict(list)
    for sid, s in sessions.items():
        cwd, ep, branch, first = (_pick(s, k) for k in ("cwd", "entrypoint", "branch", "first"))
        s.update(role=UNCLASSIFIED, why=None, task=None, pr=None)
        if not cwd:
            s["why"] = "no working folder in its log"
            continue
        cands = [(run, d, w) for run in runs for d, w in run["workers"].items() if inside(cwd, w["worktree"])]
        if cands:
            same = [c for c in cands if branch and c[2].get("branch") == branch]
            cands = same or cands
            before = [c for c in cands if stamp(c[2].get("started_at")) is not None and first is not None
                      and stamp(c[2]["started_at"]) <= first + START_SLACK]
            run, d, w = (max(before, key=lambda c: stamp(c[2]["started_at"])) if before
                         else min(cands, key=lambda c: stamp(c[2].get("started_at")) or 0))
            s.update(run=run, worker=w, task=task_label(w.get("branch")), pr=pr_of_worker(run, w))
            by_worker[(run["id"], d)].append(sid)
            continue
        main = [run for run in runs if inside(cwd, run["repo_path"])]
        if main:
            if ep == "cli":
                s["role"] = COORD
            elif isinstance(ep, str) and ep.startswith("sdk"):
                s["role"] = HELPER
            else:
                s["why"] = "a session in the main checkout whose entrypoint is not cli or sdk"
            continue
        if any(inside(cwd, a) for run in runs for a in run["area"]):
            s["why"] = "a session in a workspace of the run that state.json does not name"
        elif any(inside(cwd, t) for t in TEMP_ROOTS):
            s["role"] = TEMP
        else:
            s["role"] = HANDS_ON
    for (_, _), sids in by_worker.items():
        sids.sort(key=lambda x: _pick(sessions[x], "first") or 0)
        for i, sid in enumerate(sids):
            s = sessions[sid]
            pr = s["run"]["prs"].get(s["pr"]) or {}
            rounds = pr.get("fix_rounds")
            fixed = isinstance(rounds, int) and not isinstance(rounds, bool) and rounds > 0
            s["role"] = FIX if s["worker"].get("parent") or (fixed and i > 0) else BUILD


# ---------- adding up

def new_row():
    return {"sessions": set(), "calls": 0, "active": 0.0, "weighted": 0.0, **new_counts()}


def part_in(part, a, b):
    """The part's calls and active seconds in [a, b)."""
    calls = [c for c in part["calls"] if a <= c[0] < b]
    active = U._merge_seconds([iv for iv in part["intervals"] if a <= iv[0] < b])
    return calls, active


def in_window(part, a, b):
    return part["first"] is not None and part["first"] < b and part["last"] >= a


def pr_key(run, url):
    return (run["id"], url)


def pr_label(run, url, number, many_runs):
    n = number if number is not None else pr_number(url)
    label = "#%s" % n if n is not None else "(pull request not readable)"
    return "%s %s" % (run["id"], label) if many_runs else label


def all_pr_totals(sessions, reviews, runs):
    """Every pull request's whole usage, build, fix rounds and reviews, over all time, and its
    last activity."""
    totals = {}
    many = len(runs) > 1

    def get(run, url, number=None):
        k = pr_key(run, url)
        if k not in totals:
            p = run["prs"].get(url) or {}
            totals[k] = {"label": pr_label(run, url, number, many), "status": p.get("status"),
                         "task": task_label(p.get("branch")) if p.get("branch") else None,
                         "build": 0.0, "fix": 0.0, "reviews": 0.0, "review_runs": 0,
                         "reviewer_runs": 0, "reviews_again": 0, "last": None}
        return totals[k]

    def seen(t, at):
        t["last"] = at if t["last"] is None else max(t["last"], at)

    for s in sessions.values():
        if s["role"] not in (BUILD, FIX) or not s["pr"]:
            continue
        t = get(s["run"], s["pr"])
        for part in (s["own"], s["sub"]):
            for c in part["calls"]:
                t["build" if s["role"] == BUILD else "fix"] += weighted(c[3])
                seen(t, c[0])
    for r in reviews:
        t = get(r["run"], r["url"] or "#%d" % r["number"], r["number"])
        t["reviews"] += weighted(r["counts"])
        t["review_runs"] += 1
        t["reviewer_runs"] += len(r["reviewers"])
        t["reviews_again"] += 1 if r["again"] else 0
        seen(t, r["t"])
    return totals


def aggregate(sessions, reviews, runs, a, b):
    roles = defaultdict(new_row)
    models = defaultdict(new_row)
    tasks = defaultdict(lambda: {"build": 0.0, "fix": 0.0, "reviews": 0.0, "pr": None})
    total = new_row()
    per_session, hands_on, unclassified = [], new_row(), []
    hands_on_ctx = {"largest": 0, "sum": 0, "n": 0}
    fix_w = again_w = 0.0
    again_n = 0
    for sid, s in sessions.items():
        role = s["role"]
        s_calls, s_w, s_max, s_ctx, s_n = 0, 0.0, 0, 0, 0
        present = False
        for name, part in (("own", s["own"]), ("sub", s["sub"])):
            if not in_window(part, a, b):
                continue
            present = True
            calls, active = part_in(part, a, b)
            if name == "sub" and role == COORD:
                label = HELPER   # the coordinator's subagents are its helpers, such as a Confluence sync
            elif name == "sub" and role not in NO_SUB_ROW:
                label = role + SUB
            else:
                label = role
            row = roles[label]
            row["sessions"].add(sid)
            row["active"] += active
            for t, model, effort, c in calls:
                w = weighted(c)
                for r in (row, models[(model, effort)], total):
                    r["calls"] += 1
                    r["weighted"] += w
                    add_counts(r, c)
                models[(model, effort)]["sessions"].add(sid)
                s_calls += 1
                s_w += w
                if name == "own":   # a subagent has its own context: it is not the session's
                    s_max = max(s_max, context(c))
                    s_ctx += context(c)
                    s_n += 1
                if role in (BUILD, FIX):
                    tasks[s["task"]]["build" if role == BUILD else "fix"] += w
                    if s["pr"]:
                        tasks[s["task"]]["pr"] = pr_label(s["run"], s["pr"], None, len(runs) > 1)
                elif role in (COORD, HELPER, TEMP):
                    tasks[NO_TASK]["build"] += w
                if role == FIX:
                    fix_w += w
        if not present:
            continue
        total["sessions"].add(sid)
        if role == HANDS_ON:
            hands_on["sessions"].add(sid)
            hands_on["calls"] += s_calls
            hands_on["weighted"] += s_w
            hands_on_ctx["largest"] = max(hands_on_ctx["largest"], s_max)
            hands_on_ctx["sum"] += s_ctx
            hands_on_ctx["n"] += s_n
            continue
        entry = {"session": sid[:8], "role": role, "task": s["task"], "calls": s_calls,
                 "largest_context": s_max, "average_context": round(s_ctx / s_n) if s_n else 0,
                 "weighted": round(s_w, 1)}
        per_session.append(entry)
        if role == UNCLASSIFIED:
            unclassified.append({"session": sid[:8], "why": s["why"], "calls": s_calls,
                                 "weighted": round(s_w, 1)})
    review_runs = reviewer_runs = 0
    for r in reviews:
        if not a <= r["t"] < b:
            continue
        review_runs += 1
        reviewer_runs += len(r["reviewers"])
        w = weighted(r["counts"])
        for one in r["reviewers"]:
            for row in (roles[REVIEW], models[(one["model"], NOT_RECORDED)], total):
                row["calls"] += one["turns"] or 1
                row["weighted"] += weighted(one["counts"])
                add_counts(row, one["counts"])
        roles[REVIEW]["sessions"].add(("review", r["run"]["id"], r["number"], r["t"]))
        p = r["run"]["prs"].get(r["url"]) or {}
        task = task_label(p.get("branch")) if p.get("branch") else "(pull request not in state.json)"
        tasks[task]["reviews"] += w
        tasks[task]["pr"] = pr_label(r["run"], r["url"] or "", r["number"], len(runs) > 1)
        if r["again"]:
            again_w += w
            again_n += 1
    if hands_on["sessions"]:
        n = hands_on_ctx["n"]
        per_session.append({"session": "(sessions: %d)" % len(hands_on["sessions"]), "role": HANDS_ON,
                            "task": None, "calls": hands_on["calls"], "largest_context": hands_on_ctx["largest"],
                            "average_context": round(hands_on_ctx["sum"] / n) if n else 0,
                            "weighted": round(hands_on["weighted"], 1)})
    per_session.sort(key=lambda e: -e["weighted"])

    tw = total["weighted"]
    share = lambda w: round(w / tw, 4) if tw else 0.0
    order = [r for role in ROLES for r in (role, role + SUB)]
    by_role = [{"role": k, "sessions": len(roles[k]["sessions"]), "calls": roles[k]["calls"],
                **{t: roles[k][t] for t in TYPES}, "weighted": round(roles[k]["weighted"], 1),
                "share": share(roles[k]["weighted"]), "active_hours": round(roles[k]["active"] / 3600, 2)}
               for k in order if k in roles]
    by_model = [{"model": m, "effort": e, "calls": r["calls"], **{t: r[t] for t in TYPES},
                 "weighted": round(r["weighted"], 1), "share": share(r["weighted"])}
                for (m, e), r in sorted(models.items(), key=lambda kv: -kv[1]["weighted"])]
    by_task = [{"task": k, "pr": v["pr"], "build": round(v["build"], 1), "fix_rounds": round(v["fix"], 1),
                "reviews": round(v["reviews"], 1), "total": round(v["build"] + v["fix"] + v["reviews"], 1),
                "share": share(v["build"] + v["fix"] + v["reviews"])}
               for k, v in sorted(tasks.items(), key=lambda kv: -(kv[1]["build"] + kv[1]["fix"] + kv[1]["reviews"]))]

    merged = []
    for k, p in all_pr_totals(sessions, reviews, runs).items():
        if p["status"] == "merged" and p["last"] is not None and a <= p["last"] < b:
            merged.append({"pr": p["label"], "task": p["task"], "build": round(p["build"], 1),
                           "fix_rounds": round(p["fix"], 1), "reviews": round(p["reviews"], 1),
                           "review_runs": p["review_runs"], "reviewer_runs": p["reviewer_runs"],
                           "reviews_again": p["reviews_again"],
                           "total": round(p["build"] + p["fix"] + p["reviews"], 1)})
    merged.sort(key=lambda m: m["pr"])
    per_pr = round(sum(m["total"] for m in merged) / len(merged), 1) if merged else None

    read_in = total["input"] + total["cacheCreation"] + total["cacheRead"]
    hands_w = roles[HANDS_ON]["weighted"] if HANDS_ON in roles else 0.0
    return {
        "window": {"since": iso(a), "until": iso(b)},
        "weights": WEIGHTS, "note": WEIGHT_NOTE, "account_note": ACCOUNT_NOTE, "pr_note": PR_NOTE,
        "total": {"sessions": len(total["sessions"]), "review_runs": review_runs,
                  "reviewer_runs": reviewer_runs, "calls": total["calls"],
                  **{t: total[t] for t in TYPES}, "weighted": round(tw, 1),
                  "loop_share": round(1 - hands_w / tw, 4) if tw else 0.0, "hands_on_share": share(hands_w)},
        "by_role": by_role,
        "by_account": [{"account": "unknown", "weighted": round(tw, 1), "share": 1.0 if tw else 0.0}],
        "by_model": by_model,
        "by_task": by_task,
        "merged_prs": merged,
        "per_merged_pr": per_pr,
        "shares": {"fix_rounds": share(fix_w), "fix_rounds_weighted": round(fix_w, 1),
                   "reviews_ran_again": share(again_w), "reviews_ran_again_weighted": round(again_w, 1),
                   "reviews_ran_again_runs": again_n,
                   "cache_read_of_input": round(total["cacheRead"] / read_in, 4) if read_in else 0.0},
        "sessions": per_session,
        "unclassified": unclassified,
    }


# ---------- output

def iso(t):
    return dt.datetime.fromtimestamp(t, dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def num(v):
    return "{:,}".format(int(round(v)))


def pct(v):
    return "%.1f%%" % (v * 100)


def short(v):
    v = float(v)
    if v >= 1e6:
        return "%.1fM" % (v / 1e6)
    if v >= 1e3:
        return "%.1fk" % (v / 1e3)
    return "%d" % round(v)


def table(head, rows):
    out = ["| " + " | ".join(head) + " |", "|" + "|".join("---" for _ in head) + "|"]
    out += ["| " + " | ".join(str(c) for c in r) + " |" for r in rows]
    return out


def render_md(rep, skipped):
    tot = rep["total"]
    out = ["# Where the usage goes, %s to %s (UTC)" % (rep["window"]["since"], rep["window"]["until"]), "",
           rep["note"], "", rep["account_note"], ""]
    out.append("Total: %s weighted over %s calls, in %d sessions and %d review runs (%d reviewer runs). "
               "The loop: %s; other projects (hands-on): %s. Cache read was %s of all input." % (
                   num(tot["weighted"]), num(tot["calls"]), tot["sessions"], tot["review_runs"], tot["reviewer_runs"],
                   pct(tot["loop_share"]), pct(tot["hands_on_share"]), pct(rep["shares"]["cache_read_of_input"])))
    out += ["", "## By role", ""]
    out += table(["Role", "Sessions", "Calls", "Input", "Cache write", "Cache read", "Output", "Weighted",
                  "Share", "Active hours"],
                 [[r["role"], r["sessions"], num(r["calls"]), num(r["input"]), num(r["cacheCreation"]),
                   num(r["cacheRead"]), num(r["output"]), num(r["weighted"]), pct(r["share"]),
                   "%.2f" % r["active_hours"]] for r in rep["by_role"]] or [["(none)"] + [""] * 9])
    out += ["", "## By account", ""]
    out += table(["Account", "Weighted", "Share"],
                 [[r["account"], num(r["weighted"]), pct(r["share"])] for r in rep["by_account"]])
    out += ["", "## By model and effort", ""]
    out += table(["Model", "Effort", "Calls", "Weighted", "Share"],
                 [[r["model"], r["effort"], num(r["calls"]), num(r["weighted"]), pct(r["share"])]
                  for r in rep["by_model"]] or [["(none)", "", "", "", ""]])
    out += ["", "## By this repo's task", ""]
    out += table(["Task", "Pull request", "Build", "Fix rounds", "Reviews", "Total", "Share"],
                 [[r["task"], r["pr"] or "", num(r["build"]), num(r["fix_rounds"]), num(r["reviews"]),
                   num(r["total"]), pct(r["share"])] for r in rep["by_task"]] or [["(none)"] + [""] * 6])
    out += ["", "## Per merged pull request", "", rep["pr_note"], ""]
    if rep["merged_prs"]:
        out += table(["Pull request", "Task", "Build", "Fix rounds", "Reviews (runs, reviewer runs, ran again)", "Total"],
                     [[m["pr"], m["task"] or "", num(m["build"]), num(m["fix_rounds"]),
                       "%s (%d, %d, %d)" % (num(m["reviews"]), m["review_runs"], m["reviewer_runs"], m["reviews_again"]),
                       num(m["total"])]
                      for m in rep["merged_prs"]])
        out += ["", "Average per merged pull request: %s weighted, over %d." % (num(rep["per_merged_pr"]), len(rep["merged_prs"]))]
    else:
        out.append("No merged pull request in this window.")
    sh = rep["shares"]
    out += ["", "## Fix rounds and reviews that ran again", "",
            "- Fix rounds: %s of all usage (%s weighted)." % (pct(sh["fix_rounds"]), num(sh["fix_rounds_weighted"])),
            "- Reviews that ran again on the same pull request: %s of all usage (%s weighted; runs: %d)." % (
                pct(sh["reviews_ran_again"]), num(sh["reviews_ran_again_weighted"]), sh["reviews_ran_again_runs"]),
            "- Cache read: %s of all input." % pct(sh["cache_read_of_input"])]
    out += ["", "## Context per session", "",
            "Context is what one call reads in: input, cache write and cache read together. It counts the session's own calls; its subagents have their own.", ""]
    shown = rep["sessions"][:SESSIONS_SHOWN]
    out += table(["Session", "Role", "Task", "Calls", "Largest context", "Average context per call", "Weighted"],
                 [[e["session"], e["role"], e["task"] or "", num(e["calls"]), num(e["largest_context"]),
                   num(e["average_context"]), num(e["weighted"])] for e in shown] or [["(none)"] + [""] * 6])
    if len(rep["sessions"]) > SESSIONS_SHOWN:
        out.append("")
        out.append("And %d more sessions; --format json lists them all." % (len(rep["sessions"]) - SESSIONS_SHOWN))
    out += ["", "## Unclassified (%d)" % len(rep["unclassified"]), ""]
    if rep["unclassified"]:
        out += table(["Session", "Why", "Calls", "Weighted"],
                     [[u["session"], u["why"], num(u["calls"]), num(u["weighted"])] for u in rep["unclassified"]])
    else:
        out.append("None.")
    rs = rep["review_folders_skipped"]
    out += ["", "## Review folders skipped (%d)" % rs["count"], ""]
    if rs["count"]:
        out.append("These review folders hold no claude-<reviewer>.json that could be read, so they are not counted: %s." % (
            ", ".join(rs["folders"][:SESSIONS_SHOWN]) + (", and %d more" % (rs["count"] - SESSIONS_SHOWN)
                                                         if rs["count"] > SESSIONS_SHOWN else "")))
    else:
        out.append("None.")
    if skipped:
        out += ["", "Skipped %d log line(s), file(s) or count(s) that could not be read." % skipped]
    return "\n".join(out) + "\n"


def change(cur, prev):
    if not prev:
        return "no figure for the week before"
    d = (cur - prev) / prev * 100
    return "%+.0f%% on the week before" % d


def weekly_line(cur, prev, until):
    tw = cur["total"]["weighted"]
    # A role's share counts its subagents with it.
    shares = defaultdict(float)
    for r in cur["by_role"]:
        shares[r["role"].replace(SUB, "")] += r["share"]
    top = sorted(shares.items(), key=lambda kv: -kv[1])[:3]
    roles = ", ".join("%s %s" % (k, "%.0f%%" % (v * 100)) for k, v in top) or "none"
    day = dt.datetime.fromtimestamp(until - 1, dt.timezone.utc)   # the last day in the window
    line = "Usage by role, 7 days to %d %s (UTC): %s weighted (%s); top roles: %s" % (
        day.day, day.strftime("%b %Y"), short(tw), change(tw, prev["total"]["weighted"]), roles)
    n, pn = len(cur["merged_prs"]), len(prev["merged_prs"])
    if cur["per_merged_pr"] is None:
        line += "; no merged pull request this week."
    else:
        line += "; per merged pull request %s weighted over %d (%s)." % (
            short(cur["per_merged_pr"]), n,
            change(cur["per_merged_pr"], prev["per_merged_pr"]) + (", over %d" % pn if pn else ""))
    return line


def parse_when(p, text, what, end=False):
    try:
        if re.fullmatch(r"\d{4}-\d{2}-\d{2}", text):
            t = dt.datetime.strptime(text, "%Y-%m-%d").replace(tzinfo=dt.timezone.utc)
            return (t + dt.timedelta(days=1) if end else t).timestamp()
        t = dt.datetime.fromisoformat(text.replace("Z", "+00:00"))
        return (t if t.tzinfo else t.replace(tzinfo=dt.timezone.utc)).timestamp()
    except (ValueError, OverflowError, OSError):
        p.error("%s takes an ISO date or time, such as 2026-12-11 or 2026-12-11T07:00:00Z" % what)


def main(argv=None):
    p = argparse.ArgumentParser(
        description="Where the plan's usage goes: weighted token counts by role, account, model and "
                    "effort, task and merged pull request. Counts only; it never reads message text.")
    p.add_argument("--projects", required=True, help="the folder of Claude Code's session logs")
    p.add_argument("--run-dir", required=True, action="append", dest="run_dirs",
                   help="a coordinator run folder with state.json and reviews/ (repeatable); "
                        "runs of this repo only")
    p.add_argument("--reviews", action="append", default=[], dest="review_dirs",
                   help="another folder of review runs (pr-<N>-<time>.<random>/ folders), such as a "
                        "stand-in run's reviews/, added to the first --run-dir's own (repeatable). "
                        "A folder reached twice counts once")
    p.add_argument("--since", help="start of the window, ISO date or time (UTC). Default: 7 days before --until")
    p.add_argument("--until", help="end of the window; a bare date means the end of that day. Default: now")
    p.add_argument("--format", choices=("md", "json"), default="md")
    p.add_argument("--weekly-line", action="store_true",
                   help="one line for the morning summary: the 7 days to --until against the 7 before")
    a = p.parse_args(argv)
    projects = Path(a.projects)
    if not projects.is_dir():
        p.error("--projects must be a folder")
    run_dirs = [Path(d) for d in a.run_dirs]
    for i, d in enumerate(run_dirs, 1):
        if not d.is_dir():
            p.error("--run-dir %d is not a folder" % i)
    for i, d in enumerate(a.review_dirs, 1):
        if not Path(d).is_dir():
            p.error("--reviews %d is not a folder" % i)
    until = parse_when(p, a.until, "--until", end=True) if a.until else dt.datetime.now(dt.timezone.utc).timestamp()
    since = parse_when(p, a.since, "--since") if a.since else until - WEEK
    if since >= until:
        p.error("--since must be before --until")

    runs = load_runs(run_dirs)
    sessions, bad = read_logs(projects)
    reviews, rbad, rskipped = read_reviews(runs, a.review_dirs)
    classify(sessions, runs)
    if a.weekly_line:
        cur = aggregate(sessions, reviews, runs, until - WEEK, until)
        prev = aggregate(sessions, reviews, runs, until - 2 * WEEK, until - WEEK)
        print(weekly_line(cur, prev, until))
        return 0
    rep = aggregate(sessions, reviews, runs, since, until)
    rep["review_folders_skipped"] = {"count": len(rskipped), "folders": rskipped}
    if a.format == "json":
        rep["skipped"] = bad + rbad
        print(json.dumps(rep, indent=2))
    else:
        sys.stdout.write(render_md(rep, bad + rbad))
    return 0


if __name__ == "__main__":
    sys.exit(main())
