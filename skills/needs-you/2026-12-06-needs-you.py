#!/usr/bin/env python3
"""The needs-you list and morning summary. Only the orchestrator notifies the owner (decision 118).

One list of what needs the person, kept outside any repo as an append-only log of events in
~/.zeroe-agentic/needs-you.jsonl (ZEROE_AGENTIC_DIR moves the folder). Each line is one event:
add, done, alert or summary. The open list is worked out by reading the log from the top.

  needs-you.py add --id <id> --repo <owner/name> --kind <kind> --title <text> [--link <url>] [--blocking]
  needs-you.py done --id <id>
  needs-you.py list [--json]
  needs-you.py alert [--json]
  needs-you.py summary [--since <ISO time>] [--repo <owner/name> ...] [--open-items <file> ...] [--preview]
                       [--usage-from <file>] [--usage-line <file>] [--person-checks <file> ...]
  needs-you.py due
  needs-you.py client-update --repo <project folder> [--since <YYYY-MM-DD>] | --scan <file>
  needs-you.py client-update-weekly --repo <owner/name>

Kinds: merge-rules-pr, release, decision, failure, owner-step.

  add      adds an item. The same id again changes nothing, even once the item is closed.
           --blocking marks an item that holds up work.
           A failure always counts as blocking.
  done     closes an item.
  list     the open items, oldest first, grouped by kind.
  alert    legacy local report only. Never send its text in the loop. At most one an hour,
           and only for blocking items no alert has named yet. Printing ALERT records it.
  summary  the morning summary in Markdown. It asks gh first, with no lock held. Then, under the
           lock, it marks the time in the log (so the next summary starts there) and closes the
           decision items it showed, and last it saves a copy to summaries/YYYY-MM-DD.md
           (YYYY-MM-DD-HHMM.md if that day already has one, then YYYY-MM-DD-HHMM-2.md and on
           within the same minute), through a temporary file and a rename. A saved summary is
           never replaced. --preview prints it and changes nothing. Its Usage section shows both
           plans' usage, from the coordinate skill's usage script (`read`, which asks
           `orca account list --json`); --usage-from passes it a stand-in answer, for tests.
           --usage-line adds the first line of a file to the Usage section: the weekly line the
           coordinator writes with /usage-report's usage-by-role script. needs-you never reads
           session logs itself. Without it the section is unchanged.
           Needs you is oldest first; each item says which queued tasks' depends_on: name its
           link or its pull request ("Holds up:"). Gaps the rounds logged in
           coordinator/<run>/gaps.jsonl since the start are listed after Failed or stuck.
  due      prints "due" and exits 0 when the morning summary should run now: 7:00 local time or
           later, and the log has no summary saved today at 7:00 or later. A summary saved before
           7:00 does not count. Prints "not due" and exits 1 otherwise. No model call.
  client-update  prints a client update draft in the starter template's shape (what shipped, what
           comes next, what we need from you, risks), read-only: what shipped from the project's
           CHANGELOG.md sections dated on or after --since (default 7 days ago) and the newest Ledger
           digest. Then it scans the draft for INTERNAL_TERMS and prints each line holding one to
           stderr, exiting 2, so a draft with jargon never looks ready. --scan <file> checks an
           edited draft the same way. Nothing is sent anywhere: the person edits and sends it.
  client-update-weekly  adds the owner-step item "Client update draft ready to edit and send" for
           one project, id owner-step:client-update:<owner/name>:<ISO year>-W<week>, when none was
           added in the last 7 days. The item's add event is the record of the last draft. Prints
           "added" (exit 0) or "not due" (exit 1).

A damaged line in the log (not JSON, a field missing, an unknown kind, a repo or link that add
would refuse, a time too close to the first or last date there is to turn into local time) is
skipped, never fatal. list and summary say in one line how many were skipped.

It writes only inside that one folder, and refuses a log or summary file that is a link.
It reads the coordinator's queue and gap log (coordinator/<run id>/) and never writes there. It calls
gh only to read merged pull requests, as an argument list, never through a shell.
Run it with python3 -I. With NEEDS_YOU_TEST=1, NEEDS_YOU_NOW (an ISO time) stands in for the
clock, for the test script only.
"""

import argparse
import datetime as dt
import fcntl
import json
import os
import re
import stat
import subprocess
import sys
from pathlib import Path
from urllib.parse import urlsplit

KINDS = ["failure", "merge-rules-pr", "release", "owner-step", "decision"]  # list order
KIND_LABEL = {
    "failure": "Failed or stuck",
    # Owner routing or a round that could not bind.
    "merge-rules-pr": "Pull requests waiting for a merge decision",
    "release": "Releases ready for prod",
    "owner-step": "Steps only you can do",
    "decision": "Decisions the project manager made",
}
# One item's kind, as the oldest-first Needs you list names it on each line.
NEEDS_LABEL = {
    "merge-rules-pr": "pull request waiting for a merge decision",
    "release": "release ready for prod",
    "owner-step": "step only you can do",
}
ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._:/#-]{0,119}$")
REPO_RE = re.compile(r"^[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})/[A-Za-z0-9._-]{1,100}$")
CONTROL = re.compile(r"[\x00-\x1f\x7f-\x9f]")
LINK_BAD = re.compile(r"[\s()]")
TITLE_MAX = 200
LINK_MAX = 500
ALERT_GAP = dt.timedelta(hours=1)
ALERT_MAX_CHARS = 190
MORNING_HOUR = 7
# Retired by decision 118. Leave old events intact without requesting a second channel.
REMOTE_CONTROL_ID = "owner-step:remote-control"
DECIDED = re.compile(r"decided by the (project manager|coordinator)", re.I)


class Refused(Exception):
    """Bad input or an unsafe path: print the message and exit 1."""


# ---------- where things live

def home():
    raw = os.environ.get("ZEROE_AGENTIC_DIR") or str(Path.home() / ".zeroe-agentic")
    if CONTROL.search(raw):
        raise Refused("ZEROE_AGENTIC_DIR holds a control character.")
    p = Path(raw).expanduser()
    if not p.is_absolute():
        raise Refused("ZEROE_AGENTIC_DIR must be an absolute path.")
    return Path(os.path.realpath(str(p)))


HOME = None  # set in main()


def log_path():
    return HOME / "needs-you.jsonl"


def safe_target(path):
    """A file this script may write: directly inside HOME (or HOME/summaries), and not a link."""
    parent = Path(os.path.realpath(str(path.parent)))
    if parent != HOME and parent != HOME / "summaries":
        raise Refused("Refusing to write outside %s: %s" % (HOME, path))
    if path.is_symlink():
        raise Refused("Refusing to write through a link: %s" % path)
    return path


def ensure_dir(path):
    path.mkdir(mode=0o700, parents=True, exist_ok=True)
    if path.is_symlink():
        raise Refused("Refusing a folder that is a link: %s" % path)


# ---------- time

def now():
    if os.environ.get("NEEDS_YOU_TEST") == "1" and os.environ.get("NEEDS_YOU_NOW"):
        return parse_time(os.environ["NEEDS_YOU_NOW"], "NEEDS_YOU_NOW")
    return dt.datetime.now(dt.timezone.utc).astimezone()


def parse_time(text, what="--since"):
    """An ISO 8601 time. A trailing Z means UTC; a time with no offset is taken as local time."""
    if not isinstance(text, str) or len(text) > 40 or CONTROL.search(text):
        raise Refused("%s must be an ISO time, such as 2026-12-06T07:00:00+05:30." % what)
    t = text.strip()
    if t.endswith("Z") or t.endswith("z"):
        t = t[:-1] + "+00:00"
    try:
        value = dt.datetime.fromisoformat(t)
    except ValueError:
        raise Refused("%s must be an ISO time, such as 2026-12-06T07:00:00+05:30. Got: %s" % (what, text))
    try:
        if value.tzinfo is None:
            value = value.astimezone()  # local time
        # A time within a day of the calendar's ends (year 1 or 9999) cannot always be turned
        # into UTC or local time. Refuse it here, so a log line holding one is a damaged line
        # that is skipped, not a crash in list, summary or due.
        (value - dt.timedelta(days=1)).astimezone(dt.timezone.utc)
        (value + dt.timedelta(days=1)).astimezone(dt.timezone.utc)
    except (OverflowError, ValueError, OSError):
        raise Refused("%s is too close to the first or last date there is: %s" % (what, text))
    return value


def iso(t):
    return t.astimezone(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def local_label(t):
    t = t.astimezone(now().tzinfo)
    return "%d %s %s" % (t.day, t.strftime("%b %Y"), t.strftime("%H:%M"))


# ---------- validation

def check_id(value):
    if not isinstance(value, str) or not ID_RE.fullmatch(value):
        raise Refused("--id must be 1 to 120 characters: letters, digits and . _ : / # -, "
                      "starting with a letter or digit. Got: %r" % (value,))
    return value


def check_repo(value):
    if not isinstance(value, str) or not REPO_RE.fullmatch(value) or value.split("/")[1] in (".", ".."):
        raise Refused("--repo must be owner/name, as on GitHub. Got: %r" % (value,))
    return value


def check_kind(value):
    if value not in KINDS:
        raise Refused("--kind must be one of: %s. Got: %r" % (", ".join(sorted(KINDS)), value))
    return value


def check_title(value):
    if not isinstance(value, str) or not value.strip():
        raise Refused("--title must not be empty.")
    if CONTROL.search(value):
        raise Refused("--title must be one line, with no control characters.")
    if len(value) > TITLE_MAX:
        raise Refused("--title must be at most %d characters; it has %d." % (TITLE_MAX, len(value)))
    return " ".join(value.split())


def check_link(value):
    if value is None:
        return None
    # No whitespace and no ( ): a summary shows the link as [title](link), which they would break.
    if not isinstance(value, str) or len(value) > LINK_MAX or CONTROL.search(value) or LINK_BAD.search(value):
        raise Refused("--link must be one https:// address of at most %d characters, "
                      "with no spaces and no ( or )." % LINK_MAX)
    if not value.startswith("https://"):
        raise Refused("--link must start with https://. Got: %r" % (value,))
    parts = urlsplit(value)
    if parts.scheme != "https" or not parts.hostname or "@" in parts.netloc:
        raise Refused("--link must be an https:// address with a host name and no user name. Got: %r" % (value,))
    return value


def clean_text(value, limit=TITLE_MAX):
    """Text read from gh, a queue or a Ledger file: one line, no control characters, no link syntax."""
    s = CONTROL.sub(" ", str(value or ""))
    s = " ".join(s.split()).replace("[", "(").replace("]", ")")
    return s if len(s) <= limit else s[: limit - 1] + "…"


def link_or_empty(value):
    try:
        return check_link(value) if value else None
    except Refused:
        return None


# ---------- the log

SKIPPED = 0  # damaged lines the last read_events() left out


def valid_event(e):
    """True when an event read from the log is whole and passes the same checks add uses."""
    if not isinstance(e, dict):
        return False
    try:
        kind = e.get("event")
        if kind == "add":
            check_id(e.get("id"))
            check_repo(e.get("repo"))
            check_kind(e.get("kind"))
            check_title(e.get("title"))
            check_link(e.get("link"))
            if not isinstance(e.get("blocking", False), bool):
                return False
        elif kind == "done":
            check_id(e.get("id"))
        elif kind == "alert":
            ids = e.get("ids")
            if not isinstance(ids, list) or not all(isinstance(i, str) for i in ids):
                return False
        elif kind != "summary":
            return False
        parse_time(e.get("ts"), "ts")
    except (Refused, TypeError):
        return False
    return True


def read_events():
    """Every whole event in the log, in order. Damaged lines are counted in SKIPPED, never fatal."""
    global SKIPPED
    SKIPPED = 0
    p = log_path()
    if p.is_symlink():
        raise Refused("Refusing to read a log that is a link: %s" % p)
    if not p.exists():
        return []
    events = []
    with open(p, "rb") as f:
        for raw in f:
            if not raw.strip():
                continue
            try:
                e = json.loads(raw.decode("utf-8"))
            except (ValueError, RecursionError):  # bad JSON or bad UTF-8
                e = None
            if valid_event(e):
                events.append(e)
            else:
                SKIPPED += 1
    return events


def skipped_note():
    """One line about damaged log lines, or None when there were none."""
    if not SKIPPED:
        return None
    return "Skipped %d damaged line%s in %s; they are left out." % (
        SKIPPED, "" if SKIPPED == 1 else "s", log_path().name)


def warn_skipped():
    note = skipped_note()
    if note:
        print("needs-you: %s" % note, file=sys.stderr)


class Locked:
    """Hold an exclusive lock on the log while reading and appending, so two rounds never clash."""

    def __enter__(self):
        ensure_dir(HOME)
        p = safe_target(log_path())
        fd = os.open(str(p), os.O_RDWR | os.O_CREAT | os.O_APPEND | getattr(os, "O_NOFOLLOW", 0), 0o600)
        self.f = os.fdopen(fd, "a", encoding="utf-8")
        fcntl.flock(self.f, fcntl.LOCK_EX)
        return self

    def append(self, *events):
        """Append events as one write, so a crash leaves all of them or none."""
        self.f.write("".join(json.dumps(e, ensure_ascii=False, separators=(",", ":")) + "\n" for e in events))
        self.f.flush()

    def __exit__(self, *exc):
        fcntl.flock(self.f, fcntl.LOCK_UN)
        self.f.close()


def state(events):
    """Every item ever added, by id, with its open/closed state and whether an alert named it."""
    items = {}
    alerts = []
    summaries = []
    for e in events:
        kind = e.get("event")
        if kind == "add" and isinstance(e.get("id"), str) and e["id"] not in items:
            items[e["id"]] = dict(e, open=True, alerted=False)
        elif kind == "done" and e.get("id") in items:
            items[e["id"]]["open"] = False
            items[e["id"]]["closed_at"] = e.get("ts")
        elif kind == "alert":
            alerts.append(e)
            for i in e.get("ids") or []:
                if i in items:
                    items[i]["alerted"] = True
        elif kind == "summary":
            summaries.append(e)
    return items, alerts, summaries


def open_items(items):
    order = {k: n for n, k in enumerate(KINDS)}
    rows = [i for i in items.values() if i["open"] and i["id"] != REMOTE_CONTROL_ID]
    rows.sort(key=lambda i: (order.get(i.get("kind"), 99), i.get("ts", "")))
    return rows


def is_blocking(item):
    return item.get("kind") == "failure" or item.get("blocking") is True


# ---------- commands

def cmd_add(a):
    event = {
        "v": 1, "event": "add", "id": check_id(a.id), "repo": check_repo(a.repo),
        "kind": check_kind(a.kind), "title": check_title(a.title), "link": check_link(a.link),
        "blocking": bool(a.blocking),
    }
    with Locked() as log:
        items, _, _ = state(read_events())
        warn_skipped()
        if event["id"] in items:
            was = items[event["id"]]
            print("Already in the list (%s), nothing changed: %s" % ("open" if was["open"] else "closed", event["id"]))
            return 0
        event["ts"] = iso(now())
        log.append(event)
    print("Added: [%s] %s" % (event["kind"], event["title"]))
    return 0


def cmd_done(a):
    item_id = check_id(a.id)
    with Locked() as log:
        items, _, _ = state(read_events())
        warn_skipped()
        if item_id not in items:
            raise Refused("No item with id %s." % item_id)
        if not items[item_id]["open"]:
            print("Already closed, nothing changed: %s" % item_id)
            return 0
        log.append({"v": 1, "event": "done", "id": item_id, "ts": iso(now())})
    print("Closed: %s" % item_id)
    return 0


def cmd_list(a):
    items, _, _ = state(read_events())
    rows = open_items(items)
    if a.json:
        keys = ("id", "repo", "kind", "title", "link", "blocking", "ts")
        print(json.dumps([{k: r.get(k) for k in keys} for r in rows], indent=2, ensure_ascii=False))
        warn_skipped()  # stderr, so the JSON on stdout stays valid
        return 0
    note = skipped_note()
    if not rows:
        print("Nothing needs you.")
        if note:
            print(note)
        return 0
    current = None
    for r in rows:
        if r["kind"] != current:
            current = r["kind"]
            print("%s## %s" % ("" if current == rows[0]["kind"] else "\n", KIND_LABEL[current]))
        line = "- %s: %s (since %s)" % (r["repo"], r["title"], local_label(parse_time(r["ts"], "ts")))
        if r.get("link"):
            line += " %s" % r["link"]
        print(line + "  [id: %s]" % r["id"])
    if note:
        print("\n" + note)
    return 0


def alert_text(rows):
    first = rows[0]
    what = "failure" if first["kind"] == "failure" else KIND_LABEL[first["kind"]].lower()
    head = "Zeroe loop needs you: %d blocking. " % len(rows) if len(rows) > 1 else "Zeroe loop needs you. "
    tail = (" +%d more." % (len(rows) - 1)) if len(rows) > 1 else ""
    room = ALERT_MAX_CHARS - len(head) - len(tail) - len(what) - 2
    title = first["title"] if len(first["title"]) <= room else first["title"][: room - 1] + "…"
    return "%s%s: %s%s" % (head, what.capitalize(), title, tail)


def cmd_alert(a):
    t = now()
    with Locked() as log:
        items, alerts, _ = state(read_events())
        warn_skipped()
        fresh =[r for r in open_items(items) if is_blocking(r) and not r["alerted"]]
        fresh.sort(key=lambda r: r.get("ts", ""))
        last = max((parse_time(e["ts"], "ts") for e in alerts if e.get("ts")), default=None)
        result = {"alert": False, "message": None, "ids": [], "next_allowed": None}
        if not fresh:
            result["reason"] = "nothing blocking is new"
        elif last is not None and t - last < ALERT_GAP:
            result["reason"] = "one alert an hour; the last went at %s" % local_label(last)
            result["next_allowed"] = iso(last + ALERT_GAP)
        else:
            result.update(alert=True, message=alert_text(fresh), ids=[r["id"] for r in fresh],
                          reason="%d blocking item(s) no alert has named" % len(fresh))
            log.append({"v": 1, "event": "alert", "ts": iso(t), "ids": result["ids"],
                        "message": result["message"]})
    if a.json:
        print(json.dumps(result, indent=2, ensure_ascii=False))
    elif result["alert"]:
        print("ALERT: %s" % result["message"])
    else:
        extra = ", next allowed at %s" % local_label(parse_time(result["next_allowed"])) if result["next_allowed"] else ""
        print("NO ALERT: %s%s." % (result["reason"], extra))
    return 0


# ---------- the summary

def gh_merged(repo, since):
    """Merged pull requests in one repo since a time, or an error string."""
    cmd = ["gh", "pr", "list", "--repo", repo, "--state", "merged",
           "--search", "merged:>=%s" % since.astimezone(dt.timezone.utc).strftime("%Y-%m-%d"),
           "--json", "number,title,url,mergedAt,statusCheckRollup", "--limit", "100"]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired) as exc:
        return None, "gh could not run (%s)" % exc.__class__.__name__
    if r.returncode != 0:
        return None, "gh failed: %s" % clean_text(r.stderr.strip().splitlines()[-1] if r.stderr.strip() else "no message", 120)
    try:
        prs = json.loads(r.stdout or "[]")
        assert isinstance(prs, list)
    except (ValueError, AssertionError):
        return None, "gh gave output that is not a list"
    out = []
    for pr in prs:
        if not isinstance(pr, dict) or not pr.get("mergedAt"):
            continue
        try:
            merged = parse_time(pr["mergedAt"], "mergedAt")
        except Refused:
            continue
        if merged >= since:
            out.append(dict(pr, merged=merged))
    out.sort(key=lambda p: p["merged"])
    return out, None


def checks_result(rollup):
    """One word for a pull request's checks, from gh's statusCheckRollup."""
    if not rollup:
        return "no checks"
    states = []
    for c in rollup:
        if not isinstance(c, dict):
            continue
        s = (c.get("conclusion") or c.get("state") or c.get("status") or "").upper()
        states.append(s)
    if any(s in ("FAILURE", "ERROR", "TIMED_OUT", "CANCELLED", "ACTION_REQUIRED", "STARTUP_FAILURE") for s in states):
        return "checks failed"
    if any(s in ("PENDING", "QUEUED", "IN_PROGRESS", "EXPECTED", "WAITING", "REQUESTED", "") for s in states):
        return "checks not finished"
    return "checks passed"


def ledger_decisions(path):
    """Entries in a Ledger open-items file's Open part marked as decided by the project manager."""
    p = Path(path)
    try:
        text = p.read_text(encoding="utf-8", errors="replace")[:2_000_000]
    except OSError as exc:
        return None, "could not read %s (%s)" % (clean_text(p.name, 80), exc.__class__.__name__)
    open_part = re.split(r"(?im)^##\s+Resolved\b", text)[0]
    found = []
    for block in re.split(r"(?m)^###\s+", open_part)[1:]:
        heading = block.splitlines()[0] if block.strip() else ""
        if DECIDED.search(block):
            found.append(clean_text(heading))
    return found, None


def person_checks(path):
    """Open rows of a project's docs/person-checks.md (the starter template's table: Check,
    Owner, Due, Blocks release, Done). A row is open while its Done cell is empty; the
    template's example row (with <<...>>) is skipped. Returns (project, open, blocking), error."""
    p = Path(path)
    text = read_plain(path)  # only a plain file, as for --usage-line: never a link, a folder or a pipe
    if text is None:
        return None, "could not read %s" % clean_text(str(p), 120)
    folder = p.absolute().parent
    project = clean_text((folder.parent if folder.name == "docs" else folder).name, 80)
    header, opened, blocking = None, 0, []
    for line in text.splitlines():
        if not line.strip().startswith("|"):
            header = None
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if header is None:
            low = [c.lower() for c in cells]
            header = low if ("check" in low and "done" in low) else None
            continue
        if set("".join(cells)) <= set("-: "):
            continue
        row = dict(zip(header, cells + [""] * len(header)))
        if row.get("done") or "<<" in row.get("check", ""):
            continue
        opened += 1
        if row.get("blocks release", "").lower().startswith("y"):
            blocking.append(clean_text(row.get("check"), 120))
    return (project, opened, blocking), None


def person_check_lines(paths):
    lines = []
    for path in paths:
        found, err = person_checks(path)
        if err:
            lines.append("- %s." % err)
            continue
        project, opened, blocking = found
        line = "- %s: %d open, %d blocking a release" % (project, opened, len(blocking))
        if blocking:
            more = ", and %d more" % (len(blocking) - 3) if len(blocking) > 3 else ""
            line += " (%s%s)" % ("; ".join(blocking[:3]), more)
        lines.append(line + ".")
    return lines


ROUND_STATE = Path(__file__).resolve().parent.parent / "coordinate" / "2026-12-06-round-state.py"
_spec_parser = []


def spec_parser():
    """The coordinate skill's own queue-file parser (parse_spec_text), so depends_on: is read the
    one way `ready` reads it. None when that script is missing or will not load."""
    if not _spec_parser:
        fn = None
        try:
            import importlib.util
            sys.dont_write_bytecode = True  # no __pycache__ beside the plugin's scripts
            spec = importlib.util.spec_from_file_location("zeroe_round_state", str(ROUND_STATE))
            mod = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(mod)
            fn = mod.parse_spec_text
        except Exception:  # noqa: BLE001 - any failure means "no parser": names only
            fn = None
        _spec_parser.append(fn)
    return _spec_parser[0]


def queue_task(path):
    """One queued task file: its name, title and depends_on entries (read-only)."""
    task = {"name": path.stem, "title": "", "depends_on": []}
    # A link is named but not read: like the writes here, the reads follow no link.
    parse = spec_parser() if path.suffix == ".md" and not path.is_symlink() else None
    if parse:
        try:
            with open(path, encoding="utf-8", errors="replace") as fh:
                meta, _ = parse(fh.read(200_000))
            task["title"] = clean_text(meta.get("title") or "", 120)
            task["depends_on"] = [d for d in meta.get("depends_on") or [] if isinstance(d, str)]
        except (OSError, ValueError):
            pass
    return task


def coordinator_queue():
    """Read-only look at coordinator/<run>/ for a queue. Returns [(run, [task])] or [], each task
    a dict with name, title and depends_on (the pull request URLs it waits for)."""
    root = HOME / "coordinator"
    try:
        runs = sorted(root.iterdir()) if root.is_dir() else []
    except OSError:
        return [("coordinator", [{"name": "(queue folder could not be read)", "title": "", "depends_on": []}])]
    out = []
    for run in runs:
        if not run.is_dir() or run.name.startswith("."):
            continue
        tasks = []
        qdir = run / "queue"
        for qfile in (run / "queue.jsonl", run / "queue.json"):
            if qfile.is_file():
                names = []
                try:
                    raw = qfile.read_text(encoding="utf-8", errors="replace")[:1_000_000]
                    rows = json.loads(raw) if qfile.suffix == ".json" else [json.loads(x) for x in raw.splitlines() if x.strip()]
                    if isinstance(rows, dict):
                        rows = rows.get("tasks") or rows.get("queue") or []
                    for row in rows if isinstance(rows, list) else []:
                        if isinstance(row, dict):
                            names.append(row.get("title") or row.get("name") or row.get("task") or row.get("id") or "")
                        elif isinstance(row, str):
                            names.append(row)
                except (OSError, ValueError, RecursionError):
                    names.append("(queue file could not be read)")
                tasks = [{"name": n, "title": "", "depends_on": []} for n in names if isinstance(n, str)]
                break
        else:
            try:
                if qdir.is_dir():
                    tasks = [queue_task(f) for f in sorted(qdir.iterdir()) if f.is_file() and not f.name.startswith(".")]
            except OSError:
                tasks = [{"name": "(queue folder could not be read)", "title": "", "depends_on": []}]
        for t in tasks:
            t["name"] = clean_text(t["name"], 120)
        tasks = [t for t in tasks if t["name"]]
        if tasks:
            out.append((clean_text(run.name, 60), tasks))
    return out


PR_ID = re.compile(r"^pr:([A-Za-z0-9-]+/[A-Za-z0-9._-]+)#([0-9]+)$")


def dep_key(value):
    """A depends_on entry or an item's link, in the form both are compared in."""
    return (value or "").strip().strip("`<>").rstrip("/").lower()


def item_keys(item):
    """What a queue file's depends_on may name to wait on this item: its link, and for a pull
    request item (id pr:<owner/name>#<n>) that pull request's URL."""
    keys = set()
    if item.get("link"):
        keys.add(dep_key(item["link"]))
    m = PR_ID.match(item.get("id") or "")
    if m:
        keys.add(dep_key("https://github.com/%s/pull/%s" % (m.group(1), m.group(2))))
    return keys


def held_up_by(item, queue):
    """The queued tasks whose depends_on names this item: ["<run>: <task>", ...]."""
    keys = item_keys(item)
    out = []
    for run, tasks in queue:
        for t in tasks:
            if keys & {dep_key(d) for d in t["depends_on"]}:
                label = t["name"] + (" (%s)" % t["title"] if t["title"] and t["title"] != t["name"] else "")
                out.append("%s: %s" % (run, label))
    return out


def round_gaps(since):
    """Gaps the rounds logged in coordinator/<run>/gaps.jsonl that ended at or after since
    (read-only). Returns [(end time, line)], oldest first; a damaged line is skipped."""
    root = HOME / "coordinator"
    out = []
    try:
        runs = sorted(root.iterdir()) if root.is_dir() else []
    except OSError:
        return [(since, "- The gap logs could not be read.")]
    for run in runs:
        path = run / "gaps.jsonl"
        if run.name.startswith(".") or path.is_symlink() or not path.is_file():
            continue
        try:
            raw = path.read_text(encoding="utf-8", errors="replace")[-1_000_000:]
        except OSError:
            out.append((since, "- %s: its gap log could not be read." % clean_text(run.name, 60)))
            continue
        for ln in raw.splitlines():
            try:
                g = json.loads(ln)
                start, end = parse_time(g["from"], "from"), parse_time(g["to"], "to")
                minutes = int(g["minutes"])
            except (ValueError, KeyError, TypeError, Refused):
                continue
            if end < since:
                continue
            out.append((end, "- %s: no step for %d minutes, %s to %s (the Mac asleep, a long step, or the round stuck)." % (
                clean_text(run.name, 60), minutes, local_label(start), local_label(end))))
    out.sort(key=lambda x: x[0])
    return out


USAGE_SCRIPT = Path(__file__).resolve().parent.parent / "coordinate" / "2026-12-08-usage.py"


def usage_lines(from_file=None):
    """The summary's usage section: both plans' figures, bands, resets and extra usage, from the
    usage script's `read` (decision 53). It runs the script as its own process, with python3 -I."""
    if not USAGE_SCRIPT.is_file():
        return ["- The usage script is not installed, so usage was not read."]
    cmd = [sys.executable, "-I", str(USAGE_SCRIPT), "read"] + (["--from", from_file] if from_file else [])
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=90)
        data = json.loads(r.stdout or "{}")
        assert isinstance(data, dict)
    except (OSError, subprocess.TimeoutExpired, ValueError, AssertionError) as exc:
        return ["- Could not read usage (%s)." % exc.__class__.__name__]
    if not data.get("ok"):
        return ["- Could not read usage: %s." % clean_text(data.get("error") or "no reason given", 160)]
    out = []
    for key, name in (("claude", "Claude"), ("codex", "Codex")):
        p = data.get(key)
        if not isinstance(p, dict):
            out.append("- %s: no reading." % name)
            continue
        windows = ", ".join("%s %s%%" % (w, fmt_pct(p.get(w))) for w in ("session", "weekly") if p.get(w) is not None)
        reset = ""
        try:
            if p.get("soonest_reset"):
                reset = ", next reset %s" % local_label(parse_time(p["soonest_reset"], "soonest_reset"))
        except Refused:
            reset = ""
        ex = p.get("extra_usage") or {}
        state = {"off": "off", "used-up": "on but used up, so blocked",
                 "room": "on with room (spent %s of %s): credits could be spent" % (fmt_pct(ex.get("spent")), fmt_pct(ex.get("spend_limit"))),
                 "unknown": "not readable"}.get(ex.get("state"), "not readable")
        out.append(clean_text("- %s: %s%% (%s; %s%s). Extra usage %s." % (
            name, fmt_pct(p.get("figure")), clean_text(p.get("band"), 20), windows, reset, state), 300))
    return out


def fmt_pct(v):
    return "%g" % v if isinstance(v, (int, float)) and not isinstance(v, bool) else "?"


def item_line(r):
    title = clean_text(r["title"])
    shown = "[%s](%s)" % (title, r["link"]) if r.get("link") else title
    return "- %s: %s, since %s" % (r["repo"], shown, local_label(parse_time(r["ts"], "ts")))


def usage_by_role_line(path):
    """The first line of the coordinator's usage-by-role file, as one bullet."""
    fd = None
    try:
        # Only a plain file: never a link, a folder or a pipe. O_NOFOLLOW refuses a link and
        # O_NONBLOCK keeps a pipe from holding the open; the type is checked on what was opened.
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise OSError
        with os.fdopen(fd, encoding="utf-8", errors="replace") as f:
            fd = None   # the file object closes it now
            first = f.readline(4096)
    except OSError:
        return "- Usage by role: the line could not be read."
    finally:
        if fd is not None:
            os.close(fd)
    text = clean_text(first.strip(), 300)
    return "- " + text if text else "- Usage by role: the line was empty."


def active_repos(items, since):
    """Repos worth asking gh about: those with an open item, or an item added or closed since."""
    out = set()
    for i in items.values():
        touched = [i.get("ts")] + ([i["closed_at"]] if i.get("closed_at") else [])
        if i["open"] or any(parse_time(ts, "ts") >= since for ts in touched):
            out.add(i["repo"])
    return out


def build_summary(a, items, summaries, t):
    if a.since:
        since = parse_time(a.since)
    elif summaries:
        since = parse_time(summaries[-1]["ts"], "ts")
    else:
        since = t - dt.timedelta(hours=24)
    rows = open_items(items)
    lines = ["# Morning summary, %d %s" % (t.day, t.strftime("%b %Y")), "",
             "Since %s." % local_label(since), ""]
    note = skipped_note()
    if note:
        lines += [note, ""]

    # Needs you: oldest first, each with its kind and what in the queue waits on it (KIT-140, G46).
    queue = coordinator_queue()
    needs = sorted((r for r in rows if r["kind"] not in ("decision", "failure")), key=lambda r: r.get("ts", ""))
    lines.append("## Needs you (%d)" % len(needs))
    for r in needs:
        lines.append("%s (%s%s)" % (item_line(r), NEEDS_LABEL.get(r["kind"], r["kind"]), ", blocking" if is_blocking(r) else ""))
        waiting = held_up_by(r, queue)
        if waiting:
            more = ", and %d more" % (len(waiting) - 5) if len(waiting) > 5 else ""
            lines.append("  - Holds up: %s%s" % ("; ".join(waiting[:5]), more))
        else:
            lines.append("  - Holds up: nothing in the queue.")
    if not needs:
        lines.append("Nothing.")
    lines.append("")

    repos = sorted(active_repos(items, since) | set(a.repo or []))
    merged_lines, merged_count = [], 0
    for repo in repos:
        prs, err = gh_merged(repo, since)
        if err:
            merged_lines.append("- %s: could not read merged pull requests: %s." % (repo, err))
            continue
        for pr in prs:
            merged_count += 1
            title = clean_text(pr.get("title"))
            url = link_or_empty(pr.get("url"))
            shown = "[#%s %s](%s)" % (pr.get("number"), title, url) if url else "#%s %s" % (pr.get("number"), title)
            merged_lines.append("- %s %s, %s" % (repo, shown, checks_result(pr.get("statusCheckRollup"))))
    lines.append("## Merged (%d)" % merged_count)
    lines += merged_lines or ["Nothing merged."]
    lines.append("")

    decisions = [r for r in rows if r["kind"] == "decision"]
    dec_lines = [item_line(r) for r in decisions]
    known = " ".join(r["title"] for r in decisions)
    for path in a.open_items or []:
        found, err = ledger_decisions(path)
        if err:
            dec_lines.append("- %s." % err)
            continue
        for heading in found:
            ref = heading.split()[0] if heading else ""
            if ref and re.search(r"(?<![\w-])%s(?![\w-])" % re.escape(ref), known):
                continue  # already listed from its decision item
            dec_lines.append("- %s (still open in %s)" % (heading, clean_text(Path(path).name, 80)))
    lines.append("## Decisions the project manager made (%d)" % len(dec_lines))
    lines += dec_lines or ["None."]
    lines.append("")

    failures = [r for r in rows if r["kind"] == "failure"]
    lines.append("## Failed or stuck (%d)" % len(failures))
    lines += [item_line(r) for r in failures] or ["Nothing."]

    # Open person checks per project (KIT-188): left out when no --person-checks file is given.
    if a.person_checks:
        lines += ["", "## Person checks"] + person_check_lines(a.person_checks)

    # Gaps the rounds logged (G80): left out when there were none since the last summary.
    gaps = round_gaps(since)
    if gaps:
        lines += ["", "## Gaps in the rounds (%d)" % len(gaps)] + [g for _, g in gaps]

    lines += ["", "## Usage"] + usage_lines(a.usage_from)
    if a.usage_line:
        lines.append(usage_by_role_line(a.usage_line))

    if queue:
        lines += ["", "## Runs next"]
        for run, tasks in queue:
            names = [t["name"] for t in tasks]
            more = ", and %d more" % (len(names) - 5) if len(names) > 5 else ""
            lines.append("- %s: %s%s" % (run, "; ".join(names[:5]), more))
    return "\n".join(lines) + "\n", since, [r["id"] for r in decisions]


def cmd_summary(a):
    for repo in a.repo or []:
        check_repo(repo)
    for path in a.open_items or []:
        if CONTROL.search(path):
            raise Refused("--open-items must be a file path with no control characters.")
    for path in a.person_checks or []:
        if CONTROL.search(path):
            raise Refused("--person-checks must be a file path with no control characters.")
    if a.usage_from and CONTROL.search(a.usage_from):
        raise Refused("--usage-from must be a file path with no control characters.")
    if a.usage_line and CONTROL.search(a.usage_line):
        raise Refused("--usage-line must be a file path with no control characters.")
    t = now()
    # The whole summary, gh calls included, is built first, with no lock held: a slow or failing
    # gh never holds up another round, and a crash here has written nothing.
    items, _, summaries = state(read_events())
    text, since, shown = build_summary(a, items, summaries, t)
    if a.preview:
        sys.stdout.write(text)
        return 0
    last_seen = summaries[-1]["ts"] if summaries else None
    folder = HOME / "summaries"
    tmp = None
    with Locked() as log:
        _, _, now_summaries = state(read_events())
        if (now_summaries[-1]["ts"] if now_summaries else None) != last_seen:
            raise Refused("Another summary was saved while this one was being built; nothing changed. "
                          "Run summary --preview to see the list.")
        # Everything that can be refused is done before the log changes.
        ensure_dir(folder)
        target = safe_target(folder / ("%s.md" % t.strftime("%Y-%m-%d")))
        if target.exists():
            minute = t.strftime("%Y-%m-%d-%H%M")
            target = safe_target(folder / ("%s.md" % minute))
            n = 1
            while target.exists():  # another summary this minute: -2, -3, ... never replace one
                n += 1
                if n > 999:
                    raise Refused("999 summaries are already saved for %s; nothing changed." % minute)
                target = safe_target(folder / ("%s-%d.md" % (minute, n)))
        tmp = safe_target(folder / (".%s.tmp" % target.name))
        try:
            fd = os.open(str(tmp), os.O_WRONLY | os.O_CREAT | os.O_TRUNC | getattr(os, "O_NOFOLLOW", 0), 0o600)
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                f.write(text)
            # The log first, as one write: the time mark and the decision items it closes.
            stamp = iso(t)
            log.append(*([{"v": 1, "event": "done", "id": i, "ts": stamp, "by": "summary"} for i in shown]
                         + [{"v": 1, "event": "summary", "ts": stamp, "since": iso(since), "file": target.name}]))
        except BaseException:
            if tmp.exists() and not tmp.is_symlink():
                tmp.unlink()
            raise
        # The saved copy last. Should this rename fail, the log is still whole: the summary
        # counts as made, and the text below is the copy.
        try:
            os.replace(str(tmp), str(target))
            saved = "Saved: %s" % target
        except OSError as exc:
            saved = ("The list is marked, but the copy was not saved (%s). Do not run summary again; "
                     "the text above is the summary." % exc.__class__.__name__)
    sys.stdout.write(text)
    print("\n" + saved)
    return 0


def morning_summary_saved(summaries, t):
    """True when the log holds a summary saved today, local time, at 7:00 or later."""
    for s in summaries:
        made = parse_time(s["ts"], "ts").astimezone(t.tzinfo)
        if made.date() == t.date() and made.hour >= MORNING_HOUR:
            return True
    return False


def cmd_due(a):
    t = now()
    _, _, summaries = state(read_events())
    if t.hour >= MORNING_HOUR and not morning_summary_saved(summaries, t):
        print("due")
        return 0
    print("not due")
    return 1


# ---------- the client update (G47): a draft for the person to edit and send

# The one list of words that must not reach a client. Each is matched as a whole word, in any
# case. Plain plural and verb forms are listed too: "workers" leaks as much as "worker".
INTERNAL_TERMS = [
    ("worker", r"workers?"),
    ("round", r"rounds?"),
    ("reviewer", r"reviewers?"),
    ("coordinator", r"coordinators?"),
    ("Ledger", r"ledgers?"),
    ("session", r"sessions?"),
    ("pull request", r"pull\s+requests?"),
    ("PR", r"PRs?"),
    ("merge", r"merge[sd]?|merging"),
    ("CI", r"CI"),
    ("KIT-", r"KIT-\w*"),
    ("decision <number>", r"decisions?\s+#?[0-9]+"),
]
TERMS_RE = [(label, re.compile(r"(?<![A-Za-z0-9_])(?:%s)(?![A-Za-z0-9_])" % rx, re.I)) for label, rx in INTERNAL_TERMS]
CLIENT_UPDATE_HEADINGS = ["What shipped", "What comes next", "What we need from you", "Risks"]
WEEK = dt.timedelta(days=7)
CLIENT_UPDATE_TITLE = "Client update draft ready to edit and send"
DATE_IN = re.compile(r"(\d{4}-\d{2}-\d{2})")
EXIT_JARGON = 2


def read_plain(path, limit=2_000_000):
    """A plain file's text: never through a link, never a folder or a pipe. None if unreadable."""
    fd = None
    try:
        fd = os.open(str(path), os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            return None
        with os.fdopen(fd, encoding="utf-8", errors="replace") as f:
            fd = None
            return f.read(limit)
    except OSError:
        return None
    finally:
        if fd is not None:
            os.close(fd)


def internal_terms(text):
    """[(line number, term, line)] for each line holding a word from INTERNAL_TERMS."""
    found = []
    for n, line in enumerate(text.splitlines(), 1):
        for label, rx in TERMS_RE:
            if rx.search(line):
                found.append((n, label, line.strip()))
    return found


def bullets(lines):
    """The list lines of a block, as plain text, leaving out template markers."""
    out = []
    for ln in lines:
        m = re.match(r"^\s*[-*+]\s+(.*\S)", ln)
        if m and "{{" not in m.group(1) and "<<" not in m.group(1):
            out.append(clean_text(m.group(1), 300))
    return out


def changelog_shipped(text, since):
    """Bullets of each CHANGELOG.md section whose ## heading holds a date on or after since.
    An undated heading, such as Unreleased, has not shipped and is left out."""
    out, keep = [], False
    for ln in text.splitlines():
        if re.match(r"^##(?!#)", ln):
            m = DATE_IN.search(ln)
            try:
                keep = bool(m) and dt.date.fromisoformat(m.group(1)) >= since
            except ValueError:
                keep = False
            continue
        if keep:
            out += bullets([ln])
    return out


def digest_parts(repo, since):
    """From the newest Ledger digest whose window ends on or after since: its key
    accomplishments and remaining priorities, and its file name. ([], [], None) when none."""
    folder = repo / "docs" / "digests"
    best = None
    try:
        names = sorted(p.name for p in folder.iterdir()) if folder.is_dir() and not folder.is_symlink() else []
    except OSError:
        names = []
    for name in names:
        m = re.fullmatch(r"digest-.*_to_(\d{4}-\d{2}-\d{2})\.md", name)
        try:
            if m and dt.date.fromisoformat(m.group(1)) >= since:
                best = name
        except ValueError:
            continue
    text = read_plain(folder / best) if best else None
    if not text:
        return [], [], None

    def part(label):
        block = re.search(r"\*\*%s:?\*\*:?\s*\n(.*?)(?:\n\s*\n|\Z)" % label, text, re.S | re.I)
        return bullets(block.group(1).splitlines()) if block else []
    return part("Key accomplishments"), part("Remaining priorities"), best


def client_update_draft(repo, since, t):
    shipped, nxt, sources = [], [], []
    log = read_plain(repo / "CHANGELOG.md")
    if log is not None:
        shipped += changelog_shipped(log, since)
        sources.append("CHANGELOG.md")
    done, todo, digest = digest_parts(repo, since)
    if digest:
        shipped += done
        nxt += todo
        sources.append("docs/digests/%s" % digest)
    lines = ["# Client update, week of %d %s" % (since.day, since.strftime("%b %Y")), "",
             "Draft from %s. Rewrite each line in the client's words before sending." % (
                 " and ".join(sources) if sources else "no release notes (no CHANGELOG.md found)"), ""]
    fill = {
        "What shipped": shipped or ["(Nothing in the release notes since %s. Say what the client can now see, or that this week was groundwork.)" % since.isoformat()],
        "What comes next": nxt or ["(What we work on next, and roughly when the client will see it.)"],
        "What we need from you": ["(A decision, an answer, access or material we are waiting for, and by when. Or: nothing this week.)"],
        "Risks": ["(Anything that could move a date or change the plan, and what we are doing about it. Or: none we know of.)"],
    }
    for h in CLIENT_UPDATE_HEADINGS:
        lines += ["## %s" % h] + ["- %s" % x for x in fill[h]] + [""]
    return "\n".join(lines)


def report_terms(text, what):
    found = internal_terms(text)
    for n, label, line in found:
        print("internal term: line %d: %s: %s" % (n, label, line), file=sys.stderr)
    if found:
        print("needs-you: %d line(s) in %s use internal terms; reword them before this goes to the client."
              % (len(found), what), file=sys.stderr)
        return EXIT_JARGON
    return 0


def cmd_client_update(a):
    if a.scan:
        if CONTROL.search(a.scan):
            raise Refused("--scan must be a file path with no control characters.")
        text = read_plain(a.scan)
        if text is None:
            raise Refused("could not read %s as a plain file." % clean_text(a.scan, 120))
        rc = report_terms(text, "the file")
        if rc == 0:
            print("No internal terms found.")
        return rc
    if not a.repo or CONTROL.search(a.repo):
        raise Refused("client-update needs --repo <the project's folder> or --scan <file>.")
    repo = Path(a.repo)
    if not repo.is_dir():
        raise Refused("--repo must be a folder: %s" % clean_text(a.repo, 120))
    t = now()
    if a.since:
        try:
            since = dt.date.fromisoformat(a.since)
        except ValueError:
            raise Refused("--since must be a date, such as 2026-12-06. Got: %s" % clean_text(a.since, 40))
    else:
        since = (t - WEEK).date()
    text = client_update_draft(repo, since, t)
    sys.stdout.write(text)
    return report_terms(text, "the draft")


def cmd_client_update_weekly(a):
    """Adds the weekly owner-step item for one project, at most once a week. The item's add
    event in the log is the record of the last draft: no other file is kept."""
    repo = check_repo(a.repo)
    t = now()
    prefix = "owner-step:client-update:%s:" % repo
    year, week, _ = t.isocalendar()
    item_id = check_id("%s%d-W%02d" % (prefix, year, week))
    with Locked() as log:
        items, _, _ = state(read_events())
        warn_skipped()
        last = max((parse_time(i["ts"], "ts") for k, i in items.items() if k.startswith(prefix)), default=None)
        if item_id in items or (last is not None and t - last < WEEK):
            print("not due: the last client update draft item was added %s" % local_label(last or t))
            return 1
        log.append({"v": 1, "event": "add", "id": item_id, "repo": repo, "kind": "owner-step",
                    "title": CLIENT_UPDATE_TITLE, "link": None, "blocking": False, "ts": iso(t)})
    print("added: %s" % item_id)
    return 0


# ---------- main

def main(argv=None):
    p = argparse.ArgumentParser(prog="needs-you", description="The needs-you list and the morning summary.")
    sub = p.add_subparsers(dest="cmd")
    s = sub.add_parser("add", help="add an item; the same id again changes nothing")
    s.add_argument("--id", required=True)
    s.add_argument("--repo", required=True)
    s.add_argument("--kind", required=True)
    s.add_argument("--title", required=True)
    s.add_argument("--link")
    s.add_argument("--blocking", action="store_true", help="it holds up work")
    s = sub.add_parser("done", help="close an item")
    s.add_argument("--id", required=True)
    s = sub.add_parser("list", help="the open items, oldest first, grouped by kind")
    s.add_argument("--json", action="store_true")
    s = sub.add_parser("alert", help="legacy local report only, unused in the loop")
    s.add_argument("--json", action="store_true")
    s = sub.add_parser("summary", help="the morning summary in Markdown")
    s.add_argument("--since")
    s.add_argument("--repo", action="append")
    s.add_argument("--open-items", action="append", dest="open_items")
    s.add_argument("--person-checks", action="append", dest="person_checks",
                   help="a project's docs/person-checks.md: counts its open checks")
    s.add_argument("--preview", action="store_true", help="print only; save nothing, close nothing")
    s.add_argument("--usage-from", dest="usage_from",
                   help="a stand-in answer of orca account list --json for the usage section; for tests")
    s.add_argument("--usage-line", dest="usage_line",
                   help="a file whose first line, the weekly usage-by-role line, is added to the usage section")
    sub.add_parser("due", help="exit 0 when the morning summary should run now")
    s = sub.add_parser("client-update", help="print a client update draft; exit 2 if it holds internal terms")
    s.add_argument("--repo", help="the project's folder")
    s.add_argument("--since", help="a date (YYYY-MM-DD); default 7 days ago")
    s.add_argument("--scan", help="check a file (an edited draft) for internal terms instead")
    s = sub.add_parser("client-update-weekly", help="add the weekly client update item, once a week")
    s.add_argument("--repo", required=True, help="owner/name")

    try:
        a = p.parse_args(argv)
    except SystemExit as exc:
        return 1 if exc.code else 0
    if not a.cmd:
        p.print_help()
        return 1
    global HOME
    try:
        HOME = home()
        return {"add": cmd_add, "done": cmd_done, "list": cmd_list, "alert": cmd_alert,
                "summary": cmd_summary, "due": cmd_due, "client-update": cmd_client_update,
                "client-update-weekly": cmd_client_update_weekly}[a.cmd](a)
    except Refused as exc:
        print("needs-you: refused: %s" % exc, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
