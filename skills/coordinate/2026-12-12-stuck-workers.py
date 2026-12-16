#!/usr/bin/env python3
"""Stuck and runaway workers, for /coordinate (the plan task "Catch stuck and runaway workers",
G16, G79; decisions 53, 59 and 62).

A looping or stalled worker would spin all night, hold a slot and use the allowance. Each round,
and each precheck, looks at every running worker of the run:
  - its age, from started_at in the state, against settings.max_task_hours (default 2);
  - its tokens since it started, from Claude Code's session logs for its workspace, against
    settings.task_token_budget (default 3,000,000). Counted: input, cache writes and output; cache
    reads are left out, as they repeat the same context on every call (session 44's new-oq-1);
  - whether its screen or its git changed in the last settings.idle_minutes (default 45).
A worker past a cap, or idle, is asked once for its status (`ask`, then `asked`). If a later round
sees no progress since the question (15 minutes at least), or it is still past a cap
idle_minutes after it, it is stopped (`stop`): a resume note in the state folder, then
`orca orchestration worker-stop`, a failed worker and one blocking needs-you item. A worker that
stopped without reporting gets one carry-on (`asked --reason continue`), and a second stop is a stall.

Never stuck: a worker at a usage limit (its screen shows the limit message, or its recorded
waiting_reset has not passed plus 15 minutes): "Resume workers in place after a usage limit" waits
for it. A worker held on a prompt (Orca's agentWait): step h answers it. A sandboxed Codex worker has no
Orca screen or mail. Home workers use worker-read with automatic source selection. A worker Orca reports as exited or lost: step f's no-worker list.

  stuck-workers.py check <run> [--projects DIR]... [--now T]
      One JSON object: the run's caps and one row per running worker, with its age, tokens, idle
      minutes, an action and why. Actions: ok, ask (send the status question), wait-answer (asked;
      wait for the next round), stop (no progress since the question, or still past a cap), paused
      (at a usage limit), held (on a prompt: step h), leave (Codex, not live, or cannot be read).
      It writes only stuck-workers.json in the run's state folder: what it saw last.
  stuck-workers.py ask <run> <dispatch>
      Write the status question to outbox/status-<dispatch>.md and print the send command.
  stuck-workers.py asked <run> <dispatch> --reason time|tokens|idle|continue [--now T]
      Record that the question (or a carry-on) was sent, with the screen and git as they are now.
      For continue: a second one prints "first": false, and the worker is stalled: stop it.
  stuck-workers.py stop <run> <dispatch> [--why TEXT] [--now T]
      Write the resume note to outbox/resume-<dispatch>.md, in the handoff skill's sections, and
      print the commands to stop it and the needs-you item to add.

It runs only `orca orchestration worker-show` and `worker-read`, which read; it never types into a
worker, stops one or sends mail: the round runs the commands it prints. It reads git from the
workspace's files (HEAD, the branch's ref, the index's time) and runs no git, so no setting a worker
put in its git config runs. --now (a UTC time) is for tests. Run it with python3 -I.
"""

import argparse
import hashlib
import importlib.util
import json
import re
import shlex
import sys
from datetime import timedelta
from pathlib import Path

HERE = Path(__file__).resolve().parent
PLUGIN_ROOT = HERE.parent.parent
sys.dont_write_bytecode = True


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, str(path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


# The state helper owns the state folder, its lock and its time format; the session-log reader is
# /usage-report's (shared with usage-by-role); the accounts and the ANSI pattern are the usage
# script's. Loaded, not copied.
RS = _load("zeroe_round_state_for_stuck", HERE / "2026-12-06-round-state.py")
WATCHER = PLUGIN_ROOT / "skills" / "watch-workers" / "2026-12-06-watch-workers.sh"
_usage = None
_report = None

MARK = "stuck-workers.json"
COUNTED = ("input", "cacheCreation", "output")   # cache reads left out (new-oq-1)
ANSWER_MINUTES = 15        # the least time from the question to a stop for no progress
RESET_GRACE_MINUTES = 15   # a worker waiting for a usage reset is left alone until this past it
SCREEN_LINES = 12          # the bottom of the screen a usage limit must show in
REASONS = ("time", "tokens", "idle", "continue")


def usage():
    global _usage
    if _usage is None:
        _usage = _load("zeroe_usage_for_stuck", HERE / "2026-12-08-usage.py")
    return _usage


def report():
    global _report
    if _report is None:
        _report = _load("zeroe_usage_report_for_stuck",
                        PLUGIN_ROOT / "skills" / "usage-report" / "2026-12-06-usage-report.py")
    return _report


def when(a):
    return RS.parse_stamp(a.now) if getattr(a, "now", None) else RS.now()


def minutes(delta):
    return delta.total_seconds() / 60.0


def need_dispatch(st, d):
    if not RS.DISPATCH_RE.fullmatch(d or ""):
        RS.die("Not a dispatch id: %r" % d, 2)
    w = st["workers"].get(d)
    if w is None:
        RS.die("No worker %s in the state of %s" % (d, st.get("run_id")), 1)
    return w


# ---------------------------------------------------------------- what the worker shows

def watcher_pattern(name):
    """One of the held-prompt watcher's patterns (LIMIT: a usage limit message; WORKING: a turn
    still running), read from its own file, so there is one list. None when it cannot be read."""
    try:
        text = WATCHER.read_text(encoding="utf-8")
        m = re.search(r'^%s = re\.compile\(r"((?:[^"\\]|\\.)*)"(, re\.I)?\)$' % name, text, re.M)
        return re.compile(m.group(1), re.I if m.group(2) else 0) if m else None
    except (OSError, re.error):
        return None


def orca_json(args):
    rc, out, _ = RS.tool(["orca", "orchestration"] + args, timeout=30)
    if rc != 0:
        return None
    try:
        data = json.loads(out, strict=False)
    except ValueError:
        return None
    res = data.get("result") if isinstance(data, dict) else None
    return res if isinstance(res, dict) else None


def screen_of(d, chat=False):
    """The worker's screen as clean lines, or None when it could not be read."""
    source = "auto" if chat else "terminal"
    res = orca_json(["worker-read", "--dispatch", d, "--source", source, "--json"])
    if res and isinstance(res.get("transcript"), dict):
        messages = res["transcript"].get("messages")
        if not isinstance(messages, list):
            return None
        return [b["text"] for m in messages if isinstance(m, dict) and m.get("role") == "assistant"
                for b in (m.get("blocks") or []) if isinstance(b, dict) and isinstance(b.get("text"), str)] or None
    term = res.get("terminal") if res else None
    tail = term.get("tail") if isinstance(term, dict) else None
    if not isinstance(tail, list):
        return None
    ansi = usage().ANSI
    return [ansi.sub("", str(x)).rstrip() for x in tail]


def show_of(d):
    """(live, held, why): from worker-show. live False when Orca says the dispatch is settled,
    exited or lost; held when it names a wait only a person can answer. (None, False, why) when
    it could not be read."""
    res = orca_json(["worker-show", "--dispatch", d, "--json", "--full"])
    if res is None:
        return None, False, "worker-show could not be read"
    disp = res.get("dispatch") if isinstance(res.get("dispatch"), dict) else {}
    obs = res.get("observation") if isinstance(res.get("observation"), dict) else {}
    if disp.get("status") in RS.SETTLED_DISPATCH or obs.get("status") in ("exited", "lost"):
        return False, False, "Orca says %s" % (obs.get("status") or disp.get("status"))
    if obs.get("status") in ("unverifiable", "unknown") or obs.get("exactWorker") is False:
        return None, False, "unverified liveness"
    return True, bool(obs.get("agentWait")), ""


def at_limit(lines, limit, working):
    """The screen ends at a usage limit message, with no turn running below it."""
    tail = [x for x in lines if x.strip()][-SCREEN_LINES:]
    hit = [i for i, x in enumerate(tail) if limit.search(x)]
    return bool(hit) and not any(working and working.search(x) for x in tail[hit[-1]:])


def git_mark(worktree):
    """The workspace's branch commit and its index file's time, read from files, or None. It runs
    no git: the workspace's config is the worker's, and can name programs."""
    try:
        ws = Path(worktree)
        dot = ws / ".git"
        if dot.is_file():
            line = dot.read_text(encoding="utf-8", errors="replace").strip()
            if not line.startswith("gitdir: "):
                return None
            gitdir = Path(line[8:])
            gitdir = gitdir if gitdir.is_absolute() else ws / gitdir
        elif dot.is_dir():
            gitdir = dot
        else:
            return None
        common = gitdir
        if (gitdir / "commondir").is_file():
            c = Path((gitdir / "commondir").read_text(encoding="utf-8", errors="replace").strip())
            common = c if c.is_absolute() else gitdir / c
        if not (gitdir / "HEAD").is_file():   # a pipe there would hang the read
            return None
        head = (gitdir / "HEAD").read_text(encoding="utf-8", errors="replace").strip()
        sha = head
        if head.startswith("ref: "):
            ref = head[5:]
            if not re.fullmatch(r"refs/[A-Za-z0-9._/-]{1,200}", ref) or ".." in ref:
                return None
            loose = common / ref
            sha = loose.read_text(encoding="utf-8", errors="replace").strip() if loose.is_file() else ""
            if not sha and (common / "packed-refs").is_file():
                for row in (common / "packed-refs").read_text(encoding="utf-8", errors="replace").splitlines():
                    parts = row.split(" ")
                    if len(parts) == 2 and parts[1] == ref:
                        sha = parts[0]
        index = gitdir / "index"
        stamp = index.stat().st_mtime_ns if index.is_file() else 0
        return "%s@%d" % (sha[:64], stamp)
    except OSError:
        return None


def fingerprint(lines, git):
    if lines is None and git is None:
        return None
    h = hashlib.sha256()
    h.update("\n".join(lines or []).encode("utf-8", "replace"))
    h.update(b"\0" + (git or "").encode())
    return h.hexdigest()[:24]


# ---------------------------------------------------------------- tokens

def projects_dirs(given=None):
    """The folders of Claude Code's session logs: the home one (as /usage-report reads it), and each
    account's Orca profile home's projects folder from the profile. given replaces them (tests)."""
    if given:
        dirs = [Path(p) for p in given]
    else:
        dirs = [Path(report().R.PROJECTS)]
        try:
            u = usage()
            for acct in u.accounts():
                cfg, _ = u.config_dir(acct)
                if cfg:
                    dirs.append(Path(cfg) / "projects")
        except Exception:
            pass   # the profile could not be read: the home folder alone
    out, seen = [], set()
    for d in dirs:
        key = str(d.resolve()) if d.exists() else str(d)
        if key not in seen:
            seen.add(key)
            out.append(d)
    return out


def folder_name(worktree):
    """Claude Code's folder for a session started in worktree: every character but a letter or a
    digit becomes '-'."""
    return re.sub(r"[^A-Za-z0-9]", "-", worktree)


def worker_tokens(worktree, since, dirs):
    """(tokens, why): the input, cache-write and output tokens of the calls made in worktree's
    session logs since `since`, each request once; None with why when no log was found."""
    U = report()
    since_s = since.timestamp()
    name = folder_name(worktree)
    total, seen, files = 0, set(), 0
    for root in dirs:
        folder = root / name
        if not folder.is_dir() or folder.is_symlink():
            continue
        for f in sorted(folder.glob("*.jsonl")) + sorted(folder.glob("*/subagents/*.jsonl")):
            try:
                if f.is_symlink() or not f.is_file() or f.stat().st_mtime < since_s:
                    continue
                files += 1
                for e in U.log_entries(f):
                    if e is None:
                        continue
                    t = U._ts(e.get("timestamp"))
                    if t is None or t < since_s:
                        continue
                    u = U.entry_usage(e)
                    if u is None or u[0] is None:
                        continue
                    key = next((x for x in (e.get("requestId"), e.get("uuid")) if isinstance(x, str) and x), None)
                    if key is not None:
                        if key in seen:
                            continue
                        seen.add(key)
                    total += sum(u[0].get(k, 0) for k in COUNTED)
            except OSError:
                continue
    if not files:
        return None, "no session log for its workspace since it started"
    return total, ""


# ---------------------------------------------------------------- the marks

def mark_path(run):
    return RS.run_dir(run) / MARK


def read_marks(run):
    try:
        m = json.loads(mark_path(run).read_text())
        return m if isinstance(m, dict) else {}
    except (OSError, ValueError):
        return {}


def write_marks(run, marks):
    RS.write_private(mark_path(run), json.dumps(marks, indent=2, sort_keys=True) + "\n")


def seen_now(w, d):
    """What a check sees of one worker: (screen lines, fingerprint)."""
    lines = screen_of(d, chat=bool(w.get("item")))
    return lines, fingerprint(lines, git_mark(w.get("worktree") or "") if w.get("worktree") else None)


# ---------------------------------------------------------------- check

def check(run, now=None, dirs=None):
    """The rows for every running worker, and the marks updated. See the module's docstring."""
    now = now or RS.now()
    st = RS.load(run)
    caps = RS.limits_of(st)
    limit, working = watcher_pattern("LIMIT"), watcher_pattern("WORKING")
    log_dirs = projects_dirs(dirs)
    rows = []
    with RS.Locked(run):
        marks = read_marks(run)
    keep = {}
    for d, w in sorted(st["workers"].items()):
        if w.get("status") != "running":
            continue
        row = {"dispatch": d, "task_id": w.get("task_id"), "branch": w.get("branch"),
               "worktree": w.get("worktree"), "started_at": w.get("started_at")}
        rows.append(row)
        if w.get("agent") == "codex" and not w.get("item"):
            row.update(action="leave", why="a Codex worker: no Orca screen or mail (2026-12-12-coordinate-codex.md)")
            continue
        m = dict(marks.get(d) or {})
        keep[d] = m
        try:
            started = RS.parse_stamp(w.get("started_at") or "")
        except ValueError:
            started = None
        age_h = minutes(now - started) / 60.0 if started else None
        row["age_hours"] = round(age_h, 2) if age_h is not None else None
        tokens, twhy = (worker_tokens(w["worktree"], started, log_dirs)
                        if started and w.get("worktree") and w.get("agent") != "codex"
                        else (None, "no matching session log"))
        row["tokens"] = tokens
        if twhy:
            row["tokens_why"] = twhy
        live, held, swhy = show_of(d)
        if w.get("item") and live is None:
            row.update(action="leave", why="unverified worker, inspect worker-show")
            continue
        if live is False:
            row.update(action="leave", why="not live (%s): step f's no-worker list handles it" % swhy)
            continue
        lines, fp = seen_now(w, d)
        if w.get("item") and lines is None:
            row.update(action="leave", why="worker output unavailable, inspect worker-show")
            continue
        if fp is not None and fp != m.get("fp"):
            m["fp"], m["changed_at"] = fp, RS.stamp(now)
        m.setdefault("changed_at", RS.stamp(now))
        idle_m = minutes(now - RS.parse_stamp(m["changed_at"]))
        row["idle_minutes"] = round(idle_m, 1)
        waiting = w.get("waiting_reset")
        try:
            paused_until = RS.parse_stamp(waiting) + timedelta(minutes=RESET_GRACE_MINUTES) if waiting else None
        except ValueError:
            paused_until = None
        if paused_until and now < paused_until:
            row.update(action="paused", until=waiting,
                       why="waits in place for its usage reset at %s (step a, decide-running)" % waiting)
            continue
        if lines is not None and limit is not None and at_limit(lines, limit, working):
            row.update(action="paused", why="its screen shows a usage limit: step a's usage handling and "
                       "/watch-workers step 8 take it, never this check")
            m["changed_at"] = RS.stamp(now)   # a wait at a limit is not idle time
            continue
        if held:
            row.update(action="held", why="held on a prompt only a person can answer: step h")
            continue
        over = []
        if age_h is not None and age_h >= caps["max_task_hours"]:
            over.append("time")
        if tokens is not None and tokens >= caps["task_token_budget"]:
            over.append("tokens")
        idle = fp is not None and idle_m >= caps["idle_minutes"]
        if limit is None and not over:
            idle = False   # cannot tell a usage limit from idleness: only a cap stops it
            row["limit_check"] = "the watcher's LIMIT pattern could not be read"
        caps_why = ", ".join({"time": "running %.1f h, past max_task_hours %s" % (age_h or 0, caps["max_task_hours"]),
                              "tokens": "%s tokens, past task_token_budget %s" % (tokens, caps["task_token_budget"])}[x]
                             for x in over)
        if not m.get("asked_at"):
            why = [caps_why] if over else []
            if idle:
                why.append("no change on screen or in git for %d minutes (idle_minutes %s)" % (idle_m, caps["idle_minutes"]))
            if why:
                m["pending"] = over + (["idle"] if idle else [])
                row.update(action="ask", why="; ".join(why))
            else:
                m.pop("pending", None)
                row.update(action="ok", why="within its caps, and changing")
            continue
        if fp is not None and m.get("asked_fp") is None:
            # Asked while nothing could be read: progress is judged from now, the first reading.
            m["asked_fp"], m["asked_at"] = fp, RS.stamp(now)
        since_ask = minutes(now - RS.parse_stamp(m["asked_at"]))
        progressed = fp is not None and fp != m.get("asked_fp")
        if since_ask < ANSWER_MINUTES:
            row.update(action="wait-answer", why="asked %d minutes ago (%s); the next round looks again"
                       % (since_ask, m.get("asked_why")))
        elif fp is None and not over:
            row.update(action="wait-answer", why="asked, but its screen and git cannot be read, so no progress can be judged")
        elif not progressed and fp is not None:
            m["stop_why"] = "no progress in %d minutes since the status question (%s)" % (since_ask, m.get("asked_why"))
            row.update(action="stop", why=m["stop_why"])
        elif over and since_ask >= caps["idle_minutes"]:
            m["stop_why"] = "%s, %d minutes after the status question" % (caps_why, since_ask)
            row.update(action="stop", why=m["stop_why"])
        elif over:
            row.update(action="wait-answer", why="past its cap and asked %d minutes ago: it has until idle_minutes "
                       "(%s) after the question to reach its pull request" % (since_ask, caps["idle_minutes"]))
        else:
            for k in ("asked_at", "asked_fp", "asked_why", "pending", "stop_why"):
                m.pop(k, None)
            row.update(action="ok", why="carried on after the status question")
    with RS.Locked(run):
        fresh = read_marks(run)
        # A worker no longer running drops out; one asked between the two reads keeps its ask.
        for d, m in keep.items():
            if fresh.get(d, {}).get("asked_at") != marks.get(d, {}).get("asked_at"):
                m = dict(fresh.get(d, {}), fp=m.get("fp"), changed_at=m.get("changed_at"))
            fresh[d] = m
        for d in [x for x in fresh if x not in keep]:
            del fresh[d]
        write_marks(run, fresh)
    return {"run": run, "caps": caps, "rows": rows}


# ---------------------------------------------------------------- ask, asked, stop

QUESTION = """Status check from the coordinator ({why}).

Reply in one line with `orca orchestration task-update --note "<where you are>"`, then:
- If you can open your pull request within {grace} minutes, carry on with your spec's Finish list.
- If not, stop where you are: write a handoff note with the handoff skill under handoffs/ on your
  branch, commit and push it, and send worker_done with --outcome failed, saying what is left.

If a round sees no change on your screen or your branch after this, you are stopped with
`orca orchestration worker-stop`, and a person is told.
"""


def cmd_check(a):
    RS.emit(check(a.run, when(a), a.projects))


def cmd_ask(a):
    st = RS.load(a.run)
    need_dispatch(st, a.dispatch)
    marks = read_marks(a.run)
    pending = (marks.get(a.dispatch) or {}).get("pending") or []
    names = {"time": "past max_task_hours", "tokens": "past task_token_budget", "idle": "no change for idle_minutes"}
    why = ", ".join(names[x] for x in pending if x in names) or "a check of a long-running task"
    out = RS.run_dir(a.run) / "outbox"
    out.mkdir(mode=0o700, exist_ok=True)
    body = out / ("status-%s.md" % a.dispatch)
    RS.write_private(body, QUESTION.format(why=why, grace=RS.limits_of(st)["idle_minutes"]))
    RS.emit({"body_file": str(body), "reason": ",".join(pending) or "idle",
             "command": "orca orchestration send --to dispatch:%s --run %s --subject 'Status check' "
                        "--body-file %s --interrupt" % (shlex.quote(a.dispatch), shlex.quote(a.run),
                                                        shlex.quote(str(body)))})


def cmd_asked(a):
    now = when(a)
    st = RS.load(a.run)
    w = need_dispatch(st, a.dispatch)
    reasons = [x for x in a.reason.split(",") if x]
    if not reasons or any(x not in REASONS for x in reasons):
        RS.die("--reason takes time, tokens, idle or continue, comma-separated; got %r" % a.reason, 2)
    _, fp = seen_now(w, a.dispatch)
    with RS.Locked(a.run):
        marks = read_marks(a.run)
        m = marks.setdefault(a.dispatch, {})
        if "continue" in reasons and m.get("continued"):
            RS.emit({"first": False, "next": "stop",
                     "why": "it stopped without reporting again after its one carry-on (G79): stalled"})
            m["stop_why"] = "stopped without reporting again after its one carry-on (G79)"
            write_marks(a.run, marks)
            return
        if "continue" in reasons:
            m["continued"] = True
        m.update(asked_at=RS.stamp(now), asked_fp=fp, asked_why=",".join(reasons))
        if fp is not None:
            m["fp"], m["changed_at"] = fp, RS.stamp(now)
        write_marks(a.run, marks)
    RS.emit({"first": True, "asked_at": RS.stamp(now), "progress_readable": fp is not None})


RESUME = """# Resume note: {task}

Written by the coordinator's round on {date}, when it stopped this worker as stuck
(the plan task "Catch stuck and runaway workers").

## Goal
Finish task {task}: its spec is {spec}.

## State
- Branch: {branch}
- Workspace: {worktree}
- Pull request: {pr}
- Stopped: {date}, dispatch {dispatch}, after {age}.

## Why it stopped
{why}

## Next step
Pick up from the branch's last pushed commit and any handoff note under handoffs/ on it, then
finish the spec. Work that was not committed may be in the workspace.

## Unverified
Whether the worker wrote its own handoff note before the stop: look under handoffs/ on the branch.
"""


def cmd_stop(a):
    now = when(a)
    st = RS.load(a.run)
    w = need_dispatch(st, a.dispatch)
    marks = read_marks(a.run)
    m = marks.get(a.dispatch) or {}
    why = a.why or m.get("stop_why") or "stuck: no progress after the status question"
    why = re.sub(r"[^A-Za-z0-9 ._:,()%/-]+", " ", why)[:300]
    try:
        age = "%.1f hours" % (minutes(now - RS.parse_stamp(w.get("started_at") or "")) / 60.0)
    except ValueError:
        age = "an unknown time"
    out = RS.run_dir(a.run) / "outbox"
    out.mkdir(mode=0o700, exist_ok=True)
    note = out / ("resume-%s.md" % a.dispatch)
    task = w.get("task_id") or a.dispatch
    RS.write_private(note, RESUME.format(
        task=task, spec=w.get("spec_file") or "the task spec (orca orchestration brief)",
        branch=w.get("branch") or "not recorded", worktree=w.get("worktree") or "not recorded",
        pr=w.get("pr") or "none yet", date=RS.stamp(now), dispatch=a.dispatch, age=age, why=why))
    with RS.Locked(a.run):
        marks = read_marks(a.run)
        marks.setdefault(a.dispatch, {}).update(stopped_at=RS.stamp(now), stop_why=why)
        write_marks(a.run, marks)
    safe_task = task if re.fullmatch(r"[A-Za-z0-9_.-]{1,80}", task) else a.dispatch
    state_py = HERE / "2026-12-06-round-state.py"
    RS.emit({
        "resume_note": str(note),
        "commands": [
            "orca orchestration worker-stop --dispatch %s --json" % shlex.quote(a.dispatch),
            "python3 -I %s set-worker %s %s status=failed" % (shlex.quote(str(state_py)), shlex.quote(a.run),
                                                              shlex.quote(a.dispatch)),
        ],
        "item": {"id": "failure:%s:%s" % (st.get("repo"), safe_task), "kind": "failure", "blocking": True,
                 "title": ("worker %s stopped as stuck after %s: %s; resume note %s"
                           % (safe_task, age, why[:80], note.name))[:200]},
    })


def main():
    ap = argparse.ArgumentParser(description="Stuck and runaway workers, for /coordinate.")
    sub = ap.add_subparsers(dest="cmd")
    sub.required = True
    p = sub.add_parser("check")
    p.add_argument("run")
    p.add_argument("--projects", action="append", help="a folder of Claude Code session logs (repeatable)")
    p.add_argument("--now")
    p.set_defaults(fn=cmd_check)
    p = sub.add_parser("ask")
    p.add_argument("run")
    p.add_argument("dispatch")
    p.set_defaults(fn=cmd_ask)
    p = sub.add_parser("asked")
    p.add_argument("run")
    p.add_argument("dispatch")
    p.add_argument("--reason", required=True)
    p.add_argument("--now")
    p.set_defaults(fn=cmd_asked)
    p = sub.add_parser("stop")
    p.add_argument("run")
    p.add_argument("dispatch")
    p.add_argument("--why")
    p.add_argument("--now")
    p.set_defaults(fn=cmd_stop)
    a = ap.parse_args()
    if getattr(a, "now", None):
        try:
            RS.parse_stamp(a.now)
        except ValueError:
            RS.die("--now must be a UTC time like 2026-12-12T13:20:00Z", 2)
    a.fn(a)


if __name__ == "__main__":
    main()
