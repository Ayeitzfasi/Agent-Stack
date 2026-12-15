#!/usr/bin/env python3
"""Hours, tokens and a list-price estimate per project and month: what each project costs in
agent time and tokens (decision 26).

Joins two things by session id:
  - the session register, ~/.zeroe-agentic/sessions.jsonl, which the zeroe-agentic plugin's
    session-register hook keeps. Its lines name the session's project (owner/name from the
    git remote), client and git branch, and its end line the machine too. The end line is used
    when there is one, the start line when there is not (a session cut off by a crash);
  - the numbers Claude Code sends over OpenTelemetry, which 2026-12-06-usage-receiver.py saves
    in ~/.zeroe-agentic/usage/, trimmed to what this report reads. Only these three count:
      claude_code.active_time.total   active time, type "cli" only: the time Claude Code was
                                      working. Time waiting at a prompt or for a person is not
                                      in it, and the "user" type (a person typing) is left out;
      claude_code.token.usage         input, output, cacheRead and cacheCreation tokens;
      claude_code.cost.usage          Claude Code's own estimate at list price, in US dollars.

  usage-report.py                       a table per project and month
  usage-report.py --project NAME        one project. owner/name matches that owner only; a line
                                        above the table counts the ?/name sessions (owner not
                                        known) it leaves out. A bare name matches every owner and
                                        ?/name, each on its own row, and says so above the table
  usage-report.py --month 2026-12       one month (months are UTC)
  usage-report.py --by-task             a row per task: the Orca task a worker ran, or the
                                        Ledger session its session-NN-<item>-<slug> branch names
  usage-report.py --sizes               under the table, per task size S, M and L (the size:
                                        line of the task files), the count of finished tasks
                                        and, once ten of a size have finished, their median
                                        active hours and tokens; below ten, "not enough tasks
                                        yet". It reads the run folders' queue/started/ files and
                                        each run's docs/tasks/, read only. --month narrows the
                                        table, not these figures
  usage-report.py --backfill-from-logs  a one-off read of ~/.claude/projects/ session logs.
                                        UNSUPPORTED, for testing the report's shape only: the
                                        docs call that format internal

A session whose owner is not known (a folder that is gone, with no remote on record) shows as
?/name on its own row. It is never counted under a known owner, even when only one known project
has that name (decision 32). A line above the table names the known project that shares it.

The dollar figure is an estimate at list price, not money spent. On a subscription, use inside
the plan is not metered in dollars. Hours and tokens are the measured numbers; the estimate is a
reference.

It prints numbers, project names, client names, months and task titles. It never prints prompts,
code or conversation text. With --backfill-from-logs it reads the log files but takes from them
only timestamps, token counts, session ids, folders and branch names.

It reuses /restore-sessions' code to read the register and Orca's records (read only), so
ZEROE_AGENTIC_DIR moves both the register and the usage folder, and with RESTORE_TEST=1 the
test switches CLAUDE_PROJECTS_DIR and ORCA_BIN apply here too. Run it with python3 -I.

Bad input never stops it. A saved data point with a missing, negative or non-finite number, or
the wrong shape, is skipped and counted under the table. So is a session-log line that cannot
be read, in a backfill.
"""

import argparse
import datetime as dt
import importlib.util
import json
import math
import os
import re
import statistics
import sys
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True   # loading restore-sessions below must not leave __pycache__ in the repo


def _load_restore():
    """skills/restore-sessions' script, loaded as a module (its main() does not run)."""
    path = HERE.parent / "restore-sessions" / "2026-12-06-restore-sessions.py"
    spec = importlib.util.spec_from_file_location("zeroe_restore_sessions", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


R = _load_restore()
USAGE_DIR = R.REG_DIR / "usage"

TOKEN_TYPES = ("input", "output", "cacheRead", "cacheCreation")
ACTIVE = "claude_code.active_time.total"
TOKENS = "claude_code.token.usage"
COST = "claude_code.cost.usage"
DELTA, CUMULATIVE = 1, 2
# Every data-point attribute this report reads. The receiver keeps these and drops the rest
# (its KEEP_ATTRS); the test script checks that the two agree.
KEY_ATTRS = ("type", "model", "query_source", "speed", "effort", "agent.name", "skill.name")
ATTRS_READ = ("session.id", "vcs.owner.name", "vcs.repository.name") + KEY_ATTRS
REGISTER_FIELDS = ("project", "client", "branch")
GIT_SCHEMES = ("http", "https", "ssh", "git", "git+ssh", "ssh+git")
OWNER_NAME = re.compile(r"^[a-z0-9._-]+/[a-z0-9._-]+$")
LEDGER_BRANCH = re.compile(r"^session-(\d{1,4})-([A-Za-z0-9._-]+)$")
IDLE_CAP = 300   # backfill only: a gap longer than five minutes between log entries is waiting
NO_TASK = "(no task named)"
ORCA_TASK = "Orca task: "
COORDINATOR = "(coordinator)"
SIZES = ("S", "M", "L")
TYPICAL_AT = 10   # tasks of a size before its typical figures are printed (G4)
NOT_ENOUGH = "not enough tasks yet"
QUEUE_BRANCH = re.compile(r"^([A-Za-z0-9][A-Za-z0-9-]{0,19})/([a-z0-9][a-z0-9-]*)$")   # <item>/<slug>
ESTIMATE_NOTE = ("Est. $ is an ESTIMATE at list price (Claude Code's own cost figure), not money "
                 "spent. On a subscription, use inside the plan is not metered in dollars. "
                 "Hours and tokens are the measured numbers.")
ACTIVE_NOTE = ("Active hours count only the time Claude Code was working. Time waiting at a "
               "prompt, or for a person, is not counted.")
UNSUPPORTED = ("UNSUPPORTED, FOR TESTING THE REPORT'S SHAPE ONLY. Read from Claude Code's "
               "session logs, whose format the docs call internal. These are not real costs: "
               "do not use them as a project's usage.")


def new_amounts():
    return {"active": 0.0, "cost": None, "sessions": set(),
            **{t: 0 for t in TOKEN_TYPES}}


# ---------- projects

def project_from_remote(url):
    """owner/name, lower case, from a git remote address, or None. The hook,
    hooks/2026-12-06-session-register.sh, follows the same steps; the test checks they agree.
      scheme://[user@]host[:port]/.../owner/name[.git]   scheme one of GIT_SCHEMES
      [user@]host:.../owner/name[.git]                    no slash before the first colon
    Anything else is a local path (or file://) and gives None: no project is made up.
    Trailing slashes are stripped, then .git, then trailing slashes again; empty parts are
    skipped; the last two parts are owner and name."""
    u = (url or "").strip()
    if "://" in u:
        scheme, rest = u.split("://", 1)
        if scheme.lower() not in GIT_SCHEMES or "/" not in rest:
            return None
        path = rest.split("/", 1)[1]
    else:
        head = u.split(":", 1)[0]
        if ":" not in u or "/" in head or not head:
            return None
        path = u.split(":", 1)[1]
    path = path.rstrip("/")
    path = path[:-4] if path.endswith(".git") else path
    parts = [x for x in path.rstrip("/").split("/") if x]
    if len(parts) < 2 or parts[-2] in (".", "..") or parts[-1] in (".", ".."):
        return None
    pn = f"{parts[-2]}/{parts[-1]}".lower()
    return pn if OWNER_NAME.match(pn) else None


_folder_cache = {}


def project_of_folder(folder):
    """owner/name from the folder's git remote; for a folder that is gone, ?/<name>, where the
    name is the Orca repo a workspace sat under, or the folder's own name."""
    if folder in _folder_cache:
        return _folder_cache[folder]
    pn = None
    if R.real(folder) and os.path.isdir(folder):
        url = R.git(folder, "config", "--get", "remote.origin.url").strip()
        if not url:
            first = (R.git(folder, "remote").split() or [""])[0]
            url = R.git(folder, "config", "--get", f"remote.{first}.url").strip() if first else ""
        pn = project_from_remote(url)
    if not pn and isinstance(folder, str) and folder.startswith("/"):
        root = R.WORKSPACES_ROOT.rstrip("/") + "/"
        rest = folder[len(root):] if folder.startswith(root) else ""
        name = (rest.split("/")[0] if rest else os.path.basename(folder.rstrip("/"))).lower()
        pn = f"?/{name}" if re.fullmatch(r"[a-z0-9._-]+", name or "") else None
    _folder_cache[folder] = pn
    return pn


def matches_project(pn, wanted):
    """owner/name matches that owner's project only. A session whose owner is not known
    (?/name) never matches it (decision 32). A bare name matches that name under every owner,
    ?/name included, each on its own rows."""
    if not wanted:
        return True
    if not pn:
        return False
    w = wanted.strip().lower()
    if "/" in w:
        return pn == w
    return pn.split("/", 1)[-1] == w


def project_notes(shown, wanted, left_out):
    """Lines for above the table.
    shown     the projects on the table's rows
    wanted    --project as given, or None
    left_out  with --project owner/name: how many sessions under ?/name match the name and
              the month, and so are not in the table
    A ?/name row is never moved under a known owner (decision 32): its own line says which
    known project shares its name."""
    notes = []
    projects = sorted(p for p in shown if p)
    w = (wanted or "").strip().lower()
    if w and "/" not in w and len(projects) > 1:
        notes.append(f"More than one project is named '{w}': {', '.join(projects)}. Each owner has "
                     f"its own rows, and the Total adds them together. Use --project owner/name for one.")
    known = defaultdict(list)
    for p in projects:
        if "/" in p and not p.startswith("?/"):   # not "(no project)", which has no owner or name
            known[p.split("/", 1)[1]].append(p)
    for p in projects:
        same = known.get(p[2:]) if p.startswith("?/") else None
        if same:
            notes.append(f"Sessions under {p} have no known owner, and {', '.join(same)} "
                         f"{'has' if len(same) == 1 else 'have'} the same name. They are not "
                         f"counted under {' or '.join(same)}: {p} keeps its own row.")
    if left_out:
        name = w.split("/", 1)[1]
        notes.append(f"{left_out} session(s) under ?/{name} have no known owner, so they are not in "
                     f"{w}'s row or its Total. --project {name} without an owner, or no --project, "
                     "shows them.")
    return notes + [""] if notes else []


# ---------- tasks

def ledger_task(branch):
    m = LEDGER_BRANCH.match(branch or "")
    return f"Ledger session {int(m.group(1)):02d}: {m.group(2)}" if m else None


def orca_tasks(handles):
    """Orca terminal handle -> task title, from Orca's run and task records (read only)."""
    if not handles:
        return {}
    out = {}
    for handle, role in R.orca_roles(wanted=handles).items():
        if role.get("role") == "worker" and role.get("title"):
            out[handle] = ORCA_TASK + role["title"]
        elif role.get("role") == "coordinator":
            out[handle] = COORDINATOR
    return out


# ---------- task sizes (G4, KIT-239)

def _round_state():
    """skills/coordinate's state helper, loaded as a module for its queue-file reader
    (parse_spec_text). Loaded only for --sizes."""
    path = HERE.parent / "coordinate" / "2026-12-06-round-state.py"
    spec = importlib.util.spec_from_file_location("zeroe_round_state", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _ledger_key(branch):
    """The <item>-<slug> a Ledger branch names: from session-NN-<item>-<slug> as it is, and from
    a queue file's <item>/<slug> the way the Ledger helper turns it into a branch (the item in
    lower case, its hyphens dropped). None for any other branch."""
    m = LEDGER_BRANCH.match(branch or "")
    if m:
        return m.group(2)
    m = QUEUE_BRANCH.match(branch or "")
    return f"{m.group(1).lower().replace('-', '')}-{m.group(2)}" if m else None


def _json_dict(path):
    try:
        d = json.loads(Path(path).read_text())
    except (OSError, ValueError, RecursionError):
        return {}
    return d if isinstance(d, dict) else {}


def _dict(x):
    return x if isinstance(x, dict) else {}


def task_index():
    """(index, merged): index maps a match key to the set of sizes the task files under that key
    give ("S", "M", "L", or None for a file with no size line); merged is the set of branches
    whose pull request a run's state.json records as merged. Read only.
    Task files: every run's <state folder>/queue/started/*.md, and docs/tasks/*/*.md in the
    run's main checkout (state.json's repo_path). Keys: ("branch", b) for a branch a worker was
    started on from that queue file, or the file's branch: line; ("ledger", k) for the
    <item>-<slug> that branch names; ("title", t) for the file's title: line."""
    parse = _round_state().parse_spec_text
    index, merged, seen = defaultdict(set), set(), set()
    root = R.REG_DIR / "coordinator"
    for run in sorted(p for p in root.glob("*") if p.is_dir()) if root.is_dir() else []:
        st = _json_dict(run / "state.json")
        started_as = defaultdict(set)   # queue file name -> branches a worker started from it
        for w in _dict(st.get("workers")).values():
            if isinstance(w, dict) and _text(w.get("spec_file")) and _text(w.get("branch")):
                started_as[os.path.basename(w["spec_file"])].add(w["branch"])
        for pr in _dict(st.get("prs")).values():
            if isinstance(pr, dict) and pr.get("status") == "merged" and _text(pr.get("branch")):
                merged.add(pr["branch"])
        files = [(f, started_as.get(f.name, set())) for f in sorted((run / "queue" / "started").glob("*.md"))]
        repo = st.get("repo_path")
        if _text(repo) and os.path.isdir(repo):
            files += [(f, set()) for f in sorted(Path(repo).glob("docs/tasks/*/*.md"))]
        for f, branches in files:
            real = os.path.realpath(f)
            if real in seen or not f.is_file():
                continue
            seen.add(real)
            try:
                meta, _ = parse(f.read_text(errors="replace"))
            except (OSError, ValueError):
                continue
            size = (meta.get("size") or "").strip().strip("`").upper()
            size = size if size in SIZES else None
            branches = set(branches)
            if _text(meta.get("branch")):
                branches.add(meta["branch"].strip("`"))
            keys = {("branch", b) for b in branches}
            keys |= {("ledger", k) for k in map(_ledger_key, branches) if k}
            if _text(meta.get("title")):
                keys.add(("title", meta["title"]))
            for k in keys:
                index[k].add(size)
    return index, merged


def match_size(index, branch, title):
    """(matched, size) for one session: the branch first, then the <item>-<slug> it names,
    then the Orca task title. A key whose task files disagree on the size is not used."""
    for key in (("branch", branch), ("ledger", _ledger_key(branch)), ("title", title)):
        if key[1] and len(index.get(key, ())) == 1:
            return True, next(iter(index[key]))
    return False, None


def size_figures(amounts, info, args):
    """Per size: the finished tasks' active seconds and tokens, a task being every session on
    one branch (or, with no branch, under one Orca task title), across every month. Also how
    many tasks have no size line, match no task file, or have not merged yet."""
    index, merged = task_index()
    tasks = {}
    for (sid, _month), a in amounts.items():
        s = info[sid]
        if args.project and not matches_project(s.get("project"), args.project):
            continue
        label, branch = s.get("task"), s.get("branch")
        title = s.get("orca_title")
        matched, size = match_size(index, branch, title)
        if label == COORDINATOR or (label in (None, NO_TASK) and not matched):
            continue   # not a task: the coordinator, or a session no task names
        tid = ("branch", branch) if branch else ("title", title or label)
        t = tasks.setdefault(tid, {"active": 0.0, "tokens": 0, "sizes": set(), "unmatched": False,
                                   "finished": bool(branch) and branch in merged})
        t["active"] += a["active"]
        t["tokens"] += sum(a[k] for k in TOKEN_TYPES)
        if matched:
            t["sizes"].add(size)
        else:
            t["unmatched"] = True
    out = {"by_size": {z: [] for z in SIZES}, "no_size_line": 0, "no_match": 0, "not_finished": 0}
    for t in tasks.values():
        sizes = t["sizes"] - {None}
        if len(sizes) != 1:
            if None in t["sizes"] and not sizes:
                out["no_size_line"] += 1
            else:
                out["no_match"] += 1   # no task file, or files that disagree on the size
        elif not t["finished"]:
            out["not_finished"] += 1
        else:
            out["by_size"][sizes.pop()].append(t)
    return out


def render_sizes(fig):
    head = ["Size", "Finished tasks", "Typical active hours", "Typical tokens"]
    body = []
    for z in SIZES:
        done = fig["by_size"][z]
        if len(done) >= TYPICAL_AT:
            hours = f"{statistics.median(t['active'] for t in done) / 3600:.2f}"
            tokens = f"{int(round(statistics.median(t['tokens'] for t in done))):,}"
        else:
            hours = tokens = NOT_ENOUGH
        body.append([z, len(done), hours, tokens])
    widths = [max(len(str(row[i])) for row in [head] + body) for i in range(len(head))]
    fmt = lambda row: "  ".join(str(c).ljust(w) if i == 0 else str(c).rjust(w)
                                for i, (c, w) in enumerate(zip(row, widths)))
    lines = ["Typical hours and tokens per task size", "",
             fmt(head), "  ".join("-" * w for w in widths)] + [fmt(r) for r in body]
    lines += ["", f"Typical figures are the median per finished task, printed once {TYPICAL_AT} "
              "tasks of a size have finished. A task is finished when a run's state records its "
              "pull request as merged. A task's figures are all its sessions, in every month. "
              "Tokens are input, output, cache read and cache write added up."]
    lines.append(f"No size: {fig['no_size_line']} task(s) whose task file has no size line, and "
                 f"{fig['no_match']} task(s) that match no task file. They are in no size's figures.")
    if fig["not_finished"]:
        lines.append(f"{fig['not_finished']} task(s) with a size have no merged pull request on "
                     "record yet, so they are not counted.")
    return "\n".join(lines)


# ---------- the register

def _text(v):
    return v if isinstance(v, str) and v else None


def register_sessions():
    """session id -> what the register knows: project, client, branch, cwd, Orca terminal.
    Each of project, client and branch is collected field by field across all the session's
    lines: the newest end line that has a value wins; with none, the newest start line that has
    one. The register is appended to, so a later line is newer. A line from before these fields
    existed simply lacks them."""
    info = {}
    found = defaultdict(lambda: {"start": {}, "end": {}})   # session -> event -> field -> value
    for r in R.read_register():
        sid = r["session_id"]
        if not R.SESSION_ID.match(sid):
            continue
        s = info.setdefault(sid, {})
        if _text(r.get("cwd")):
            s.setdefault("cwd", r["cwd"])
        event = r.get("event")
        if event == "start":
            if _text(r.get("orca_terminal")):
                s["orca_terminal"] = r["orca_terminal"]
        elif event == "end":
            if _text(r.get("machine")):
                s["machine"] = r["machine"]
        else:
            continue
        for k in REGISTER_FIELDS:
            if _text(r.get(k)):
                found[sid][event][k] = r[k]   # a later line overwrites: the newest value wins
    for sid, s in info.items():
        for k in REGISTER_FIELDS:
            v = found[sid]["end"].get(k) or found[sid]["start"].get(k)
            if v:
                s[k] = v
    return info


# ---------- the OpenTelemetry numbers

def _value(v):
    v = v if isinstance(v, dict) else {}
    for k in ("stringValue", "intValue", "doubleValue", "boolValue"):
        if k in v:
            return v[k] if isinstance(v[k], (str, int, float, bool)) else None
    return None


def _attrs(lst):
    out = {}
    for a in lst if isinstance(lst, list) else []:
        if isinstance(a, dict) and isinstance(a.get("key"), str):
            out[a["key"]] = _value(a.get("value"))
    return out


def _number(dp):
    """The point's value, or None when it is missing, not a number, negative or not finite."""
    for k in ("asDouble", "asInt"):
        if k in dp:
            v = dp[k]
            if isinstance(v, bool):
                return None
            try:
                v = float(v)
            except (TypeError, ValueError, OverflowError):
                return None
            return v if math.isfinite(v) and v >= 0 else None
    return None


def _dicts(x):
    """The dicts in a list. Anything else in it, or a non-list, counts as bad."""
    if not isinstance(x, list):
        return [], (0 if x is None else 1)
    good = [i for i in x if isinstance(i, dict)]
    return good, len(x) - len(good)


def _month(nanos):
    try:
        return dt.datetime.fromtimestamp(int(nanos) / 1e9, dt.timezone.utc).strftime("%Y-%m")
    except (TypeError, ValueError, OverflowError, OSError):
        return None


def read_batches(bad):
    """Every saved batch, oldest file first. A line that cannot be read counts as bad."""
    if not USAGE_DIR.is_dir():
        return
    for path in sorted(USAGE_DIR.glob("*-metrics.jsonl")):
        try:
            with open(path, errors="replace") as f:
                for line in f:
                    try:
                        rec = json.loads(line)
                    except ValueError:
                        bad[0] += 1
                        continue
                    batch = rec.get("batch") if isinstance(rec, dict) else None
                    if isinstance(batch, dict):
                        yield batch
                    else:
                        bad[0] += 1
        except OSError:
            bad[0] += 1


def otel_numbers():
    """(session id, month) -> amounts, session id -> owner/name from vcs.* attributes, and how
    many bad points or parts were skipped. Delta points are added up. A cumulative stream
    counts its highest value once."""
    amounts = defaultdict(new_amounts)
    vcs = {}
    cumulative = {}
    bad = [0]
    for batch in read_batches(bad):
        rms, n = _dicts(batch.get("resourceMetrics"))
        bad[0] += n
        for rm in rms:
            resource = rm.get("resource")
            res = _attrs(resource.get("attributes")) if isinstance(resource, dict) else {}
            sms, n = _dicts(rm.get("scopeMetrics"))
            bad[0] += n
            for sm in sms:
                ms, n = _dicts(sm.get("metrics"))
                bad[0] += n
                for m in ms:
                    name = m.get("name")
                    if name not in (ACTIVE, TOKENS, COST):
                        continue
                    body = next((m[k] for k in ("sum", "gauge") if isinstance(m.get(k), dict)), None)
                    if body is None:
                        bad[0] += 1
                        continue
                    temporality = body.get("aggregationTemporality", DELTA)
                    dps, n = _dicts(body.get("dataPoints"))
                    bad[0] += n
                    for dp in dps:
                        a = {**res, **_attrs(dp.get("attributes"))}
                        sid, value, month = a.get("session.id"), _number(dp), _month(dp.get("timeUnixNano"))
                        if not isinstance(sid, str) or value is None or not month:
                            bad[0] += 1
                            continue
                        if name == ACTIVE and a.get("type") != "cli":
                            continue   # a person's own typing time is not counted
                        if name == TOKENS and a.get("type") not in TOKEN_TYPES:
                            continue
                        owner, rname = a.get("vcs.owner.name"), a.get("vcs.repository.name")
                        repo = f"{owner}/{rname}".lower() if isinstance(owner, str) and isinstance(rname, str) else ""
                        if OWNER_NAME.match(repo):
                            vcs.setdefault(sid, repo)
                        key = (sid, month, name) + tuple(a.get(k) for k in KEY_ATTRS)
                        if temporality == CUMULATIVE:
                            ck = key + (dp.get("startTimeUnixNano"),)
                            cumulative[ck] = max(cumulative.get(ck, 0.0), value)
                        else:
                            _add(amounts, key, value)
    for ck, value in cumulative.items():
        _add(amounts, ck[:-1], value)
    return amounts, vcs, bad[0]


def _add(amounts, key, value):
    sid, month, name, typ = key[:4]
    a = amounts[(sid, month)]
    a["sessions"].add(sid)
    if name == ACTIVE:
        a["active"] += value
    elif name == TOKENS:
        a[typ] += int(round(value))
    elif name == COST:
        a["cost"] = (a["cost"] or 0.0) + value


# ---------- the session logs (backfill, unsupported)

def _ts(s):
    try:
        return dt.datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp()
    except (AttributeError, ValueError, OverflowError, OSError):
        return None


def _is_person(entry):
    """A prompt a person typed, as opposed to a tool result fed back to the model."""
    if entry.get("type") != "user" or entry.get("isMeta"):
        return False
    msg = entry.get("message")
    content = msg.get("content") if isinstance(msg, dict) else None
    if isinstance(content, list):
        return not any(isinstance(c, dict) and c.get("type") == "tool_result" for c in content)
    return True


def _first_cwd(path, max_lines=60):
    with open(path, errors="replace") as f:   # an OSError here is caught by log_numbers
        for i, line in enumerate(f):
            if i >= max_lines:
                break
            if '"cwd"' not in line:
                continue
            try:
                cwd = json.loads(line).get("cwd")
            except (ValueError, AttributeError, RecursionError):
                continue
            if isinstance(cwd, str):
                return cwd
    return None


def _merge_seconds(intervals):
    total, end = 0.0, None
    for a, b in sorted(intervals):
        if end is None or a > end:
            total += b - a
            end = b
        elif b > end:
            total += b - end
            end = b
    return total


def _count(v):
    """A token count from a log entry, or None if it is not a finite, non-negative number."""
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        return None
    return int(v) if math.isfinite(v) and v >= 0 else None


# The four token counts, as this report names them and as a log entry's message.usage (or a
# `claude -p` output file's usage) names them.
USAGE_FIELDS = (("input", "input_tokens"), ("output", "output_tokens"),
                ("cacheRead", "cache_read_input_tokens"),
                ("cacheCreation", "cache_creation_input_tokens"))


def log_files(root):
    """The session logs under a projects folder: each session's own, then its subagents'."""
    return sorted(root.glob("*/*.jsonl")) + sorted(root.glob("*/*/subagents/*.jsonl"))


def log_entries(path):
    """Each line of one session log, in order: the entry as a dict, or None for a line that is
    not a JSON object (the caller counts it as bad). Blank lines are left out. Opening or
    reading the file can raise OSError."""
    with open(path, errors="replace") as f:
        for line in f:
            if not line.strip():
                continue
            try:
                e = json.loads(line)
            except (ValueError, RecursionError):
                yield None
                continue
            yield e if isinstance(e, dict) else None


def usage_counts(usage):
    """(counts, bad) from a usage object: counts maps each of TOKEN_TYPES present to a whole
    number, and bad counts the fields that were not a finite, non-negative number. counts is
    None, and bad 1, when usage is not an object at all."""
    if not isinstance(usage, dict):
        return None, 1
    counts, bad = {}, 0
    for typ, field in USAGE_FIELDS:
        if field in usage:
            v = _count(usage[field])
            if v is None:
                bad += 1
            else:
                counts[typ] = v
    return counts, bad


def entry_usage(e):
    """An assistant entry's token counts as usage_counts gives them, or None when the entry
    carries none."""
    msg = e.get("message")
    usage = msg.get("usage") if isinstance(msg, dict) and e.get("type") == "assistant" else None
    return None if usage is None else usage_counts(usage)


def log_numbers():
    """Like otel_numbers, from the session logs. Active time is the time between log entries,
    leaving out gaps over five minutes and the wait before each prompt a person typed; a
    session's subagents are folded in without counting the same minutes twice.
    Every log is read: --project is applied later, in build_rows, as in the normal report, so
    each session's owner is worked out from every session first.
    A line that is not a JSON object, or whose parts have the wrong shape, is skipped and
    counted. An entry with no message id, requestId or uuid is counted on its own, never
    merged with other such entries."""
    amounts = defaultdict(new_amounts)
    info = {}
    intervals = defaultdict(list)
    seen_messages = set()
    bad = 0
    for path in log_files(R.PROJECTS):
        try:
            cwd = _first_cwd(path)
        except OSError:
            bad += 1
            continue
        pn = project_of_folder(cwd) if cwd else None
        prev = None
        try:
            for e in log_entries(path):
                if e is None:
                    bad += 1
                    continue
                t, sid = _ts(e.get("timestamp")), e.get("sessionId")
                if t is None or not isinstance(sid, str) or not R.SESSION_ID.match(sid):
                    continue   # summaries and other lines that belong to no moment of a session
                try:
                    month = dt.datetime.fromtimestamp(t, dt.timezone.utc).strftime("%Y-%m")
                except (OverflowError, OSError, ValueError):
                    bad += 1
                    continue
                msg = e.get("message")
                if msg is not None and not isinstance(msg, dict):
                    bad += 1
                    continue
                s = info.setdefault(sid, {"cwd": cwd, "project": pn})
                if isinstance(e.get("gitBranch"), str) and e["gitBranch"] not in ("", "HEAD"):
                    s["branch"] = e["gitBranch"]
                if prev is not None and 0 < t - prev <= IDLE_CAP and not _is_person(e):
                    intervals[(sid, month)].append((prev, t))
                prev = t
                u = entry_usage(e)
                if u is None:
                    continue
                counts, field_bad = u
                if counts is None:
                    bad += field_bad
                    continue
                mid = next((x for x in (msg.get("id"), e.get("requestId"), e.get("uuid"))
                            if isinstance(x, str) and x), None)
                if mid is not None:
                    if mid in seen_messages:
                        continue
                    seen_messages.add(mid)
                a = amounts[(sid, month)]
                a["sessions"].add(sid)
                for typ, v in counts.items():
                    a[typ] += v
                bad += field_bad
        except OSError:
            bad += 1
    for key, iv in intervals.items():
        amounts[key]["active"] += _merge_seconds(iv)
        amounts[key]["sessions"].add(key[0])
    return amounts, info, bad


# ---------- the table

def build_rows(amounts, info, vcs, args):
    """Rows keyed by (project, client, month[, task]), and, with --project owner/name, how many
    sessions under ?/name were left out. Every session's project is settled first, from every
    session, before any filter. A session whose owner is not known stays ?/name: it is never
    put under a known owner (decision 32)."""
    for sid, s in info.items():
        if not s.get("project"):
            s["project"] = vcs.get(sid) or (project_of_folder(s["cwd"]) if s.get("cwd") else None)
    for sid in {k[0] for k in amounts}:
        if sid not in info:
            info[sid] = {"project": vcs.get(sid), "unregistered": True}

    left_out = set()
    owner, _, name = (args.project or "").strip().lower().partition("/")
    if owner and name:   # only for a whole owner/name: "/web" or "web/" leaves nothing out
        unknown = "?/" + name
        left_out = {sid for (sid, month) in amounts if info[sid].get("project") == unknown
                    and (not args.month or month == args.month)}

    tasks = {}
    orca_failed = False
    if args.by_task or args.sizes:
        handles = {s["orca_terminal"] for s in info.values() if s.get("orca_terminal")}
        errors_before = len(R.ERRORS)
        orca = orca_tasks(handles)
        orca_failed = len(R.ERRORS) > errors_before
        for sid, s in info.items():
            named = orca.get(s.get("orca_terminal"))
            tasks[sid] = s["task"] = named or ledger_task(s.get("branch")) or NO_TASK
            if named and named.startswith(ORCA_TASK):
                s["orca_title"] = named[len(ORCA_TASK):]

    rows = defaultdict(new_amounts)
    for (sid, month), a in amounts.items():
        s = info[sid]
        pn = s.get("project") or "(no project)"
        if args.project and not matches_project(s.get("project"), args.project):
            continue
        if args.month and month != args.month:
            continue
        key = (pn, s.get("client") or "", month) + ((tasks[sid],) if args.by_task else ())
        r = rows[key]
        r["sessions"] |= a["sessions"]
        r["active"] += a["active"]
        for t in TOKEN_TYPES:
            r[t] += a[t]
        if a["cost"] is not None:
            r["cost"] = (r["cost"] or 0.0) + a["cost"]
    return rows, orca_failed, len(left_out)


def render(rows, by_task, backfill):
    head = ["Project", "Client", "Month"] + (["Task"] if by_task else []) + [
        "Sessions", "Active hours", "Input", "Output", "Cache read", "Cache write", "Est. $ (estimate)"]
    body = []
    total = new_amounts()
    for key in sorted(rows):
        r = rows[key]
        total["sessions"] |= r["sessions"]
        total["active"] += r["active"]
        for t in TOKEN_TYPES:
            total[t] += r[t]
        if r["cost"] is not None:
            total["cost"] = (total["cost"] or 0.0) + r["cost"]
        body.append(list(key) + _cells(r, backfill))
    body.append(["Total", "", ""] + ([""] if by_task else []) + _cells(total, backfill))
    widths = [max(len(str(row[i])) for row in [head] + body) for i in range(len(head))]
    numeric = set(range(len(head) - 6, len(head)))
    fmt = lambda row: "  ".join(str(c).rjust(w) if i in numeric else str(c).ljust(w)
                                for i, (c, w) in enumerate(zip(row, widths)))
    lines = [fmt(head), "  ".join("-" * w for w in widths)] + [fmt(r) for r in body]
    return "\n".join(lines)


def _cells(r, backfill):
    if backfill:
        est = "n/a"
    else:
        est = "n/a" if r["cost"] is None else f"~{r['cost']:,.2f}"
    return [len(r["sessions"]), f"{r['active'] / 3600:.2f}"] + [f"{r[t]:,}" for t in TOKEN_TYPES] + [est]


def codex_usage(args):
    """Codex token_count events carry cumulative totals. Count each increase once."""
    totals = {}
    for _, cwd, path, meta in R.codex_sessions():
        git = R.obj(meta.get("git"))
        remote = git.get("repository_url")
        project = project_from_remote(remote if isinstance(remote, str) else "") or project_of_folder(cwd)
        if not matches_project(project, args.project):
            continue
        branch = git.get("branch")
        task = ledger_task(branch) if isinstance(branch, str) else None
        previous = 0
        try:
            for event in log_entries(path):
                if not event or event.get("type") != "event_msg":
                    continue
                data = R.obj(event.get("payload"))
                if data.get("type") != "token_count":
                    continue
                value = R.obj(R.obj(data.get("info")).get("total_token_usage")).get("total_tokens")
                if type(value) is not int or value <= previous:
                    continue
                delta, previous = value - previous, value
                ts = _ts(event.get("timestamp")) if isinstance(event.get("timestamp"), str) else None
                if ts is None:
                    continue
                month = dt.datetime.fromtimestamp(ts, dt.timezone.utc).strftime("%Y-%m")
                if args.month and month != args.month:
                    continue
                key = (project or "(no project)", month) + ((task or NO_TASK,) if args.by_task else ())
                totals[key] = totals.get(key, 0) + delta
        except (OSError, ValueError, OverflowError):
            continue
    if not totals:
        return ["Codex token counts unavailable for this selection."]
    return ["Codex tokens (active time, cost and role unavailable)"] + [
        " · ".join(key) + f" · {count:,} tokens" for key, count in sorted(totals.items())]


def main(argv=None):
    p = argparse.ArgumentParser(description="Hours, tokens and a list-price estimate per project and month.")
    p.add_argument("--project", help="owner/name, or just the name")
    p.add_argument("--month", help="YYYY-MM (UTC)")
    p.add_argument("--by-task", action="store_true", help="a row per Orca task or Ledger session")
    p.add_argument("--sizes", action="store_true",
                   help="under the table: per task size S, M and L, the typical (median) active hours "
                        "and tokens of finished tasks, once ten of a size have finished")
    p.add_argument("--backfill-from-logs", action="store_true",
                   help="UNSUPPORTED: read ~/.claude/projects/ session logs, to test the report's shape only")
    args = p.parse_args(argv)
    if args.month and not re.fullmatch(r"\d{4}-(0[1-9]|1[0-2])", args.month):
        p.error("--month takes YYYY-MM, for example 2026-12")

    out = []
    if args.backfill_from_logs:
        out += [UNSUPPORTED, ""]
        amounts, info, bad = log_numbers()
        vcs = {}
        out += ["Active hours here are a rough reading of the gaps between log entries: gaps over "
                "five minutes and the wait before each typed prompt are left out. No cost figure "
                "is in the logs, so there is no estimate.", ""]
    else:
        amounts, vcs, bad = otel_numbers()
        info = register_sessions()
    rows, orca_failed, left_out = build_rows(amounts, info, vcs, args)
    if orca_failed:
        out += ["Orca's records could not be read, so Orca tasks are not named below: those "
                "sessions show under their Ledger branch or as " + NO_TASK + ".", ""]
    out += project_notes({k[0] for k in rows}, args.project, left_out)
    if not rows:
        out.append("No usage numbers match. Claude telemetry only." + ("" if args.backfill_from_logs or left_out else
                   f" The receiver saves them in {USAGE_DIR}; is telemetry on and the receiver running?"))
    else:
        out.append(render(rows, args.by_task, args.backfill_from_logs))
        out += ["", ACTIVE_NOTE]
        if not args.backfill_from_logs:
            out.append(ESTIMATE_NOTE)
            missing = sorted(sid for sid, s in info.items() if s.get("unregistered"))
            if missing:
                out.append(f"{len(missing)} session(s) have numbers but no register line; their "
                           "project comes from Claude Code's repository attributes, where it sent them.")
            no_time = [k for k, r in rows.items() if r["active"] == 0 and any(r[t] for t in TOKEN_TYPES)]
            if no_time:
                out.append(f"Warning: {len(no_time)} row(s) have tokens but no active time. Claude Code "
                           "may have sent active time without its type attribute, which this report "
                           "needs, so those hours may be missing.")
    if bad:
        out.append(f"Skipped {bad} bad " + ("log line(s) or entries" if args.backfill_from_logs else
                   "data point(s) or batch part(s)") + ": a missing, negative or non-finite number, "
                   "or the wrong shape.")
    if not args.backfill_from_logs:
        out += ["", *codex_usage(args)]
    if args.sizes:
        out += ["", render_sizes(size_figures(amounts, info, args))]
    if args.backfill_from_logs:
        out += ["", UNSUPPORTED]
    print("\n".join(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
