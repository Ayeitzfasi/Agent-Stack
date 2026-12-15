#!/bin/bash
# Held-prompt watcher for the coordinator (decision 29). It tells the coordinator when a
# running worker is held on a prompt that only someone at the Mac would otherwise answer:
#   - a permission prompt ("Do you want to proceed?"), for example from gstack's delete check;
#   - a local question prompt (AskUserQuestion), which Orca cannot pass on.
#
# Usage:
#   2026-12-06-watch-workers.sh --watch --run <run id> [--interval <seconds>]
#       Runs as a loop, for a Monitor. Default interval 10 seconds. On every pass it lists the
#       run's dispatches with `orca orchestration worker-list --run <run id> --json` and
#       watches each one that is not settled, so a new dispatch id needs no hand edit (C4).
#   2026-12-06-watch-workers.sh --once --run <run id>
#       One pass, then exit 0.
#   2026-12-06-watch-workers.sh (--watch | --once) --dispatch-file <file> [--interval <seconds>]
#       The same, for the dispatch ids in a file, one per line (ctx_...). Blank lines and lines
#       that start with # are skipped. The file is read again on every pass.
# Give exactly one of --run and --dispatch-file. A run id is run_ then letters, digits, _ or -.
#   2026-12-06-watch-workers.sh --continue --run <run id> --dispatch <id> --reset-at <UTC time>
#       One look at one worker paused at a usage limit ("Resume workers in place after a usage
#       limit", G51, G75). The reset time is the usage script's soonest_reset (resetsAt), never
#       the screen's. It prints one JSON line with an "action":
#         carried-on   the screen no longer ends at the limit: Claude Code went on by itself
#         wait         the limit shows, and it is not yet the reset plus a margin ("until"):
#                      300 seconds when the screen says "set to continue automatically", else 60
#         type-continue  type "continue" now: "command" is the exact line to run,
#                      orca terminal send --terminal <its terminal> --text continue --enter,
#                      and "continues" is the count for this reset, counted when handed out
#         cap-reached  three continues for this reset did not get it going: raise one needs-you item
#         gone         the dispatch is settled, or Orca says exited or lost: no terminal to type into
#         unknown      the screen or the terminal handle could not be read: type nothing
#       Like the other modes it only reads: it never types. The session runs "command" itself, so
#       the guard checks it: since PR #39 only the coordinator's own session may type into a
#       worker's terminal. Anywhere else the guard refuses it, the count still rises, and the cap
#       brings the needs-you item.
#   2026-12-06-watch-workers.sh --stop-alert --run <run id> --dispatch <id>
#       One look at a dispatch Orca raised "Worker stopped without reporting" for (watch-workers
#       step 7, W0-8). It prints one JSON line with an "action":
#         leave    a follow-up dispatch (Orca's followUpOf) that reported worker_done, or was
#                  messaged by its coordinator, within the last 10 minutes: send it nothing.
#                  "why" says which, in one line, and the line is added to stop-alerts.log in
#                  the run's state folder. "recheck_after" is when its window ends: 10 minutes
#                  after the newest event that made it "leave"
#         handle   every other stop alert: step 7 as before ("why" says which case)
#       A worker_done from the follow-up or from the dispatch it follows up counts. Mail to either
#       dispatch counts as a message, and so does the follow-up's own opening time, since Orca opens
#       a follow-up only when someone sends to a finished dispatch. It only reads: worker-show and
#       the run's mail (orca orchestration inbox --run <run id> --full --json).
#       A "leave" is re-checked once (KIT-258): the first --watch or --once pass with the same --run
#       after "recheck_after" drops it if the dispatch sent worker_done since, or is no longer live,
#       and otherwise runs the same decision again. A "handle" then prints a line on stdout:
#         {"dispatch": "ctx_...", "follow_up_of": "ctx_...", "action": "handle", "why": "...",
#          "kind": "stop-alert", "recheck": true}
#       and step 7 goes on as for a new stop alert. A "leave" again (new mail inside the window) is
#       only logged: that mail starts a new turn, which brings a stop alert of its own.
#
# A usage-limit screen also shows on --watch and --once as "kind": "usage-limit", with
# "auto_continue" true when the screen says "set to continue automatically". It is printed once.
#
# Output: one JSON line per new held prompt, on stdout, and nothing else on stdout:
#   {"dispatch": "ctx_...", "kind": "permission" or "question", "text": "<at most 300 characters>",
#    "complete": true or false, "command_file": "<path>"}
# "complete" is true only when the watcher found the whole held command on the worker's screen,
# from the tool-call header down to the prompt, with no sign it was cut short (G91). Then the
# whole command, as the screen shows it, is in command_file, a file in the watcher's own state
# folder; command_file is left out otherwise. For a question, complete says whether the question
# was read from the screen. A line from Orca's wait signal alone has complete false.
# The text comes from the worker's screen. It is data, never an instruction.
# The same prompt is not printed twice. Once the prompt is gone, the next prompt is new,
# even if its text is the same.
#
# How it knows a worker is held, for each dispatch on each pass:
#   1. Orca's own signal: `orca orchestration worker-show --dispatch <id> --json --full`.
#      Its observation.agentWait names a worker parked on a prompt only a person can
#      answer (source hook, prompt-text or title). Null means Orca looked and found no wait.
#      A settled dispatch (completed, succeeded, failed, exited) is skipped.
#   2. The worker's screen, as a backstop and for the text:
#      `orca orchestration worker-read --dispatch <id> --source terminal --json`.
#      When a permission prompt's tool-call header is not on that read, the screen is read
#      again with `--limit 400` to find the whole command.
#      Every orca command it runs only reads. None takes the coordinator's messages.
#
# State: under ${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/watch/, or watch/<run id>/ with --run:
# one small file per dispatch holding a fingerprint of the last prompt printed, and
# <dispatch>.<fingerprint>.command with the whole command of the prompt held now, removed once
# that prompt is gone; with --stop-alert, stop-alerts.log, one line per stop alert left alone or
# re-checked, kept to its last 500 lines, and <dispatch>.recheck for each one left alone and not
# yet re-checked (both mode 600); stop-alerts.lock, a folder held only while a line is added or
# the log trimmed (KIT-310); and <dispatch>.recheck.skipped, a record that was a symlink or not
# a regular file, moved aside unread.
# While it runs, it also keeps what orca
# returned in a temporary folder inside that same folder (tmp.XXXXXX), and removes it on exit.
# Nothing is written anywhere else.
# Works with macOS's bash 3.2. Needs orca on PATH and python3.

set -u

usage() {
  echo "usage: $0 (--watch | --once) (--run <run id> | --dispatch-file <file>) [--interval <seconds>]" >&2
  echo "       $0 --continue --run <run id> --dispatch <dispatch id> --reset-at <YYYY-MM-DDTHH:MM:SSZ>" >&2
  echo "       $0 --stop-alert --run <run id> --dispatch <dispatch id>" >&2
  exit 2
}

mode=""
dispatch_file=""
run_id=""
have_run=0
interval=10
cont_dispatch=""
reset_at=""
while [ $# -gt 0 ]; do
  case "$1" in
    --watch|--once|--continue|--stop-alert)
      [ -n "$mode" ] && usage
      mode="${1#--}" ;;
    --dispatch)
      [ $# -ge 2 ] || usage
      cont_dispatch="$2"; shift ;;
    --reset-at)
      [ $# -ge 2 ] || usage
      reset_at="$2"; shift ;;
    --dispatch-file)
      [ $# -ge 2 ] || usage
      dispatch_file="$2"; shift ;;
    --run)
      [ $# -ge 2 ] || usage
      run_id="$2"; have_run=1; shift ;;
    --interval)
      [ $# -ge 2 ] || usage
      interval="$2"; shift ;;
    -h|--help) usage ;;
    *) echo "unknown argument: $1" >&2; usage ;;
  esac
  shift
done
[ -n "$mode" ] || usage
if [ "$mode" = continue ] || [ "$mode" = stop-alert ]; then
  # --continue and --stop-alert act on one worker of one run: the run names the state folder.
  [ "$have_run" = 1 ] && [ -z "$dispatch_file" ] || { echo "--$mode needs --run, not --dispatch-file" >&2; exit 2; }
  case "$cont_dispatch" in
    ctx_*) ;;
    *) echo "--$mode needs --dispatch ctx_..." >&2; exit 2 ;;
  esac
  case "${cont_dispatch#ctx_}" in
    ''|*[!A-Za-z0-9_-]*) echo "not a dispatch id: only letters, digits, _ and - after ctx_" >&2; exit 2 ;;
  esac
  [ "${#cont_dispatch}" -le 68 ] || { echo "not a dispatch id: too long" >&2; exit 2; }
  if [ "$mode" = continue ]; then
    printf '%s' "$reset_at" | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$' \
      || { echo "--reset-at takes a UTC time like 2026-12-08T13:20:00Z (the usage script's soonest_reset)" >&2; exit 2; }
  elif [ -n "$reset_at" ]; then
    echo "--reset-at goes only with --continue" >&2
    exit 2
  fi
elif [ -n "$cont_dispatch" ] || [ -n "$reset_at" ]; then
  echo "--dispatch goes only with --continue or --stop-alert, --reset-at only with --continue" >&2
  exit 2
fi
if [ "$have_run" = 1 ] && [ -n "$dispatch_file" ]; then
  echo "give --run or --dispatch-file, not both" >&2
  exit 2
fi
[ "$have_run" = 1 ] || [ -n "$dispatch_file" ] || usage
case "$interval" in
  ''|*[!0-9]*|0) echo "--interval takes a whole number of seconds, 1 or more" >&2; exit 2 ;;
esac
if [ "$have_run" = 1 ]; then
  # The run id becomes a folder name: only run_ and then letters, digits, _ and -.
  case "$run_id" in
    run_*) ;;
    *) echo "not a run id: it must start with run_" >&2; exit 2 ;;
  esac
  case "${run_id#run_}" in
    ''|*[!A-Za-z0-9_-]*) echo "not a run id: only letters, digits, _ and - after run_" >&2; exit 2 ;;
  esac
  [ "${#run_id}" -le 80 ] || { echo "not a run id: longer than 80 characters" >&2; exit 2; }
fi
if [ "$mode" = once ] && [ -n "$dispatch_file" ] && [ ! -r "$dispatch_file" ]; then
  echo "cannot read the dispatch file: $dispatch_file" >&2
  exit 2
fi

base_dir="${ZEROE_AGENTIC_DIR:-$HOME/.zeroe-agentic}/watch"
state_dir="$base_dir"
[ "$have_run" = 1 ] && state_dir="$base_dir/$run_id"
if ! mkdir -p "$state_dir" 2>/dev/null; then
  echo "cannot make the state folder: $state_dir" >&2
  exit 1
fi
chmod 700 "$base_dir" "$state_dir" 2>/dev/null

work=$(mktemp -d "$state_dir/tmp.XXXXXX") || exit 1
# A watcher stopped while it holds the stop-alerts log's lock gives it back on the way out.
log_lock_held=0
trap '[ "$log_lock_held" = 1 ] && log_lock_release; rm -rf "$work"' EXIT
trap 'exit 0' INT TERM

# The states that mean a dispatch is settled, shared by both parsers below.
SETTLED_STATES="completed succeeded failed circuit_broken cancelled canceled abandoned stopped released"

# Reads worker-list (argv 1) and prints the dispatch ids that are not settled, one per line,
# then "next<TAB><cursor>" when Orca has a further page. "error" when the answer is not usable.
read -r -d '' LISTER <<'PY'
import json, os, re, sys

SETTLED = set(os.environ.get("SETTLED_STATES", "").split())
try:
    with open(sys.argv[1], encoding="utf-8", errors="replace") as f:
        data = json.loads(f.read(), strict=False)
    res = data["result"]
    rows = res["workers"]
    assert isinstance(rows, list)
except Exception:
    print("error")
    sys.exit(0)
for w in rows:
    if not isinstance(w, dict):
        continue
    did = str(w.get("dispatchId") or "")
    # Checked here and again, on purpose, where one_pass reads every id it watches.
    if re.fullmatch(r"ctx_[A-Za-z0-9_-]{1,64}", did) and str(w.get("state") or "").lower() not in SETTLED:
        print(did)
cur = res.get("nextCursor")
# A cursor never starts with "-", so orca cannot read it as a flag.
if rows and isinstance(cur, str) and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_=-]{0,1999}", cur):
    print("next\t" + cur)
PY

# Reads worker-show (argv 2) and worker-read (argv 3) for dispatch argv 1. argv 4 is 1 when
# the read is already the larger one. A whole command goes to the file argv 5, and the line
# names it as <argv 6>.<first 12 of the fingerprint>.command. Prints one of:
#   settled | none | more | <fingerprint><TAB><JSON line>
# "more" asks for the larger read: a permission prompt whose tool-call header is not on screen.
# A command folded on screen ("… +N lines") is not asked again: a larger read cannot unfold it.
read -r -d '' PARSER <<'PY'
import calendar, hashlib, json, os, re, sys, time

SETTLED = set(os.environ.get("SETTLED_STATES", "").split())
ANSI = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]|\x1b\][^\x07\x1b]*(\x07|\x1b\\)|\x1b[@-Z\\-_]")
CTRL = re.compile(r"[\x00-\x08\x0b-\x1f\x7f" + chr(0x2028) + chr(0x2029) + "]")
BOX = "│┃╭╮╰╯├┤┬┴┼─━╌╍┄┅═║ "
PERM = re.compile(r"Do you want to (proceed|make this edit|create|allow|run|overwrite|delete)", re.I)
YES = re.compile(r"^\s*(?:[❯>›]\s*)?1\.\s+Yes\b")
WORKING = re.compile(r"esc to interrupt", re.I)
QMARK = re.compile(r"Enter to select|Type something\.?|Chat about this|to navigate")
# A worker paused at a usage limit (G51, G75). The texts seen: "You've hit your 5-hour limit ·
# resets 9:20pm" (7 Dec 2026) and "Usage limit reached · set to continue automatically" (pass 2).
# Only a short line near the bottom of the screen, with no sign of work below it, counts, so a
# worker that writes about usage limits is not taken for one at a limit.
LIMIT = re.compile(r"hit your [^.\n]{0,40}limit|usage limit reached|limit will reset|limit reached\s*·", re.I)
AUTO = re.compile(r"continue automatically", re.I)
# How long after resetsAt the --continue mode waits before typing "continue": Claude Code continues
# a session that says "set to continue automatically" by itself (G75), so it gets longer.
AUTO_GRACE = 300
PLAIN_GRACE = 60
CONTINUE_CAP = 3
OPT1 = re.compile(r"^\s*(?:[❯>›]\s*)?1\.\s+\S")
# HEADER is loose and only finds where to start the text of a command that is not whole.
# DIALOG_HEADER is the dialog's own header line, matched whole and with its case, at its indent.
HEADER = re.compile(r"^(Bash command|Bash|Edit file|Edit|Write|Create file|Read file|Fetch|Web fetch|Tool use)\b", re.I)
DIALOG_HEADER = re.compile(r"Bash command|Edit file|Create file|Write file|Read file|Fetch|Web fetch|Tool use")
# Signs that the screen shows the command cut short.
CUT = re.compile(r"…\s*\(?\+?\s*\d+\s+(more\s+)?lines?\b|\(\s*\d+\s+more\s+lines?|…\s*$|\.\.\.\s*$|\bctrl\+o to expand\b", re.I)


def load(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return json.loads(f.read(), strict=False)
    except Exception:
        return None


def clean(line):
    line = ANSI.sub("", str(line)).replace(chr(0xA0), " ")
    return CTRL.sub("", line).rstrip()


def inner(line):
    return line.strip(BOX).strip()


def is_rule(line):
    s = line.strip()
    return len(s) >= 5 and all(c in BOX for c in s)


def indent(line):
    """Spaces before the text, after one leading box side if there is one."""
    t = line[1:] if line[:1] in "│┃" else line
    return len(t) - len(t.lstrip(" "))


def permission_text(lines, idx):
    """The held command above the prompt at lines[idx]: (lines of it, found whole?, header seen?).
    Claude Code's dialog draws its own lines (the header such as "Bash command", its rules, the
    hook's reason and the prompt) at an indent of 0 to 2, and the command at 3 or more. The command
    is untrusted text, so only the dialog's indent decides where it starts and ends: a command line
    that starts with "bash", or holds a rule or "Hook PreToolUse", stays part of the command.
    Whole means the dialog's header is on screen, the command lies between it and the dialog's
    next own line, nothing from the command shows up below that, and nothing shows it was cut."""
    header = None
    for i in range(idx - 1, -1, -1):
        if PERM.search(lines[i]):
            break  # an older prompt: this one's header is not on screen
        if indent(lines[i]) <= 2 and DIALOG_HEADER.fullmatch(inner(lines[i])):
            header = i
            break
    if header is not None:
        seg, end = [], idx
        for i in range(header + 1, idx):
            if not inner(lines[i]):
                continue
            if indent(lines[i]) <= 2:
                end = i
                break
            seg.append(inner(lines[i]))
        # Below the command, only the dialog's own lines: a command line there means it was split.
        split = any(inner(l) and indent(l) > 2 for l in lines[end:idx])
        whole = bool(seg) and not split and not any(CUT.search(s) for s in seg)
        if seg:
            return seg, whole, True
    start = max(0, idx - 25)
    for i in range(idx - 1, start - 1, -1):
        if HEADER.match(inner(lines[i])):
            start = i + 1
            break
    seg = []
    for line in lines[start:idx]:
        s = inner(line)
        if s.startswith("Hook PreToolUse") or (is_rule(line) and seg):
            break
        if s and not is_rule(line):
            seg.append(s)
    if not seg:
        seg = [inner(l) for l in lines[max(0, idx - 6):idx] if inner(l) and not is_rule(l)]
    return seg[-12:], False, header is not None


def question_text(lines, idx):
    first_opt = None
    for i in range(idx - 1, max(-1, idx - 40), -1):
        if OPT1.match(inner(lines[i])):
            first_opt = i
            break
    end = first_opt if first_opt is not None else idx
    above = [inner(l) for l in lines[max(0, end - 8):end]]
    above = [s for s in above if s and not s.startswith(("☐", "☒", "✔", "←", "→"))]
    for j in range(len(above) - 1, -1, -1):
        if "?" in above[j]:
            return above[j]
    return above[-1] if above else ""


def limit_held(lines):
    """(the limit line, says it continues by itself?) when the screen ends at a usage limit, else None.
    The limit line must be among the last 12 lines with text, be short, and have no sign of work
    ("esc to interrupt") below it."""
    filled = [i for i, l in enumerate(lines) if inner(l)]
    tail = filled[-12:]
    hits = [i for i in tail if len(inner(lines[i])) <= 160 and LIMIT.search(lines[i])]
    if not hits:
        return None
    i = hits[-1]
    if any(WORKING.search(l) for l in lines[i + 1:]):
        return None
    return inner(lines[i]), any(AUTO.search(lines[j]) for j in tail)


def show_parts(show_path):
    show = load(show_path) or {}
    res = show.get("result") if isinstance(show.get("result"), dict) else {}
    dispatch = res.get("dispatch") if isinstance(res.get("dispatch"), dict) else {}
    obs = res.get("observation") if isinstance(res.get("observation"), dict) else {}
    settled = str(dispatch.get("status") or "").lower() in SETTLED or obs.get("status") in ("exited", "lost")
    return res, obs, settled


def screen_lines(read_path):
    read = load(read_path) or {}
    rres = read.get("result") if isinstance(read.get("result"), dict) else {}
    term = rres.get("terminal") if isinstance(rres.get("terminal"), dict) else {}
    tail = term.get("tail")
    if isinstance(tail, list):
        return [clean(l) for l in tail]
    if isinstance(tail, str):
        return [clean(l) for l in tail.splitlines()]
    return []


def main_continue(did, show_path, read_path, reset_at, count):
    """--continue: one decision for one worker. Prints <action><TAB><JSON line>. It types nothing:
    for "type-continue" the JSON carries the command the coordinator's session runs itself."""
    out = {"dispatch": did, "reset_at": reset_at}
    res, obs, settled = show_parts(show_path)
    if settled:
        out.update(action="gone", observation=str(obs.get("status") or "settled"))
        print("gone\t" + json.dumps(out))
        return
    lines = screen_lines(read_path)
    if not lines:
        out.update(action="unknown", why="the worker's screen could not be read; nothing was typed")
        print("unknown\t" + json.dumps(out))
        return
    held = limit_held(lines[-40:])
    if held is None:
        out.update(action="carried-on")
        print("carried-on\t" + json.dumps(out))
        return
    text, auto = held
    out.update(text=text[:300], auto_continue=auto, continues=count)
    due = calendar.timegm(time.strptime(reset_at, "%Y-%m-%dT%H:%M:%SZ")) + (AUTO_GRACE if auto else PLAIN_GRACE)
    if time.time() < due:
        out.update(action="wait", until=time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(due)))
        print("wait\t" + json.dumps(out))
        return
    if count >= CONTINUE_CAP:
        out.update(action="cap-reached")
        print("cap\t" + json.dumps(out))
        return
    term = res.get("terminal")
    handle = term.get("handle") if isinstance(term, dict) else term
    if not isinstance(handle, str) or not re.fullmatch(r"term_[A-Za-z0-9_-]{1,80}", handle):
        out.update(action="unknown", why="Orca gave no usable terminal handle; nothing was typed")
        print("unknown\t" + json.dumps(out))
        return
    out.update(action="type-continue", continues=count + 1, terminal=handle,
               command="orca terminal send --terminal %s --text continue --enter" % handle)
    print("type\t" + json.dumps(out))


def main():
    did, show_path, read_path, final, cmd_out, cmd_prefix = sys.argv[1:7]
    res, obs, settled = show_parts(show_path)
    if settled:
        print("settled")
        return
    wait = obs.get("agentWait") if isinstance(obs.get("agentWait"), dict) else None

    everything = screen_lines(read_path)
    # The prompt is found on the last 40 lines; the command above it may reach further up.
    off = max(0, len(everything) - 40)
    lines = everything[off:]

    kind, text, complete, command = None, "", False, None
    p = [i for i, l in enumerate(lines) if PERM.search(l)]
    # Codex offers persistent approvals too. Never feed this menu to the Claude keystroke path.
    codex = [i for i, line in enumerate(lines) if re.search(
        r"Would you like to (?:run the following command|make the following edits)", line, re.I)]
    if codex and any(YES.match(inner(line)) for line in lines[codex[-1]+1:]) and not any(
            WORKING.search(line) for line in lines[codex[-1]+1:]):
        kind, text = "permission", "Codex approval pending. Inspect the current prompt in Orca."
    elif p:
        idx = p[-1]
        after = lines[idx + 1:]
        if any(YES.match(inner(l)) for l in after) and not any(WORKING.search(l) for l in after):
            seg, whole, seen = permission_text(everything, off + idx)
            if not seen and final != "1":
                print("more")
                return
            kind, text, complete = "permission", " ".join(seg), whole
            if whole:
                command = "\n".join(seg)
    if kind is None:
        q = [i for i, l in enumerate(lines) if QMARK.search(l)]
        if q and not any(WORKING.search(l) for l in lines[q[-1] + 1:]):
            kind, text = "question", question_text(lines, q[-1])
            complete = bool(text)
    auto = None
    if kind is None:
        held = limit_held(lines)
        if held is not None:
            kind, text, complete = "usage-limit", held[0], True
            auto = held[1]
    if kind is None and wait is not None:
        source = str(wait.get("source") or "unknown")
        kind = "permission" if source == "hook" else "question"
        reason = str(wait.get("reason") or "").strip()
        text = "Orca says this worker waits on a prompt (" + source + ((": " + reason) if reason else "") + ")."
    if kind is None:
        print("none")
        return

    text = re.sub(r"\s+", " ", text).strip() or "A prompt is waiting on the worker's screen."
    if len(text) > 300:
        text = text[:297] + "..."
    out = {"dispatch": did, "kind": kind, "text": text, "complete": complete}
    if auto is not None:
        out["auto_continue"] = auto
    fp = kind + "\0" + text + "\0" + str(complete)
    if command is not None:
        fp += "\0" + command
    key = hashlib.sha1(fp.encode("utf-8")).hexdigest()
    if command is not None:
        # One file per prompt, named by its fingerprint, so a line never points at another prompt's command.
        with open(cmd_out, "w", encoding="utf-8") as f:
            f.write(command + "\n")
        out["command_file"] = cmd_prefix + "." + key[:12] + ".command"
    print(key + "\t" + json.dumps(out, ensure_ascii=False))


# A stop alert on a follow-up dispatch is left alone when the worker reported, or was messaged,
# this recently (W0-8). A little time ahead is allowed for clocks that disagree.
FOLLOW_UP_WINDOW = 600
CLOCK_SLACK = 120
DISPATCH_ID = re.compile(r"ctx_[A-Za-z0-9_-]{1,64}")


def stamp(value):
    """Orca's times as seconds since 1970, all UTC: "2026-12-12 15:23:16" (dispatchedAt),
    "2026-12-12T15:52:53Z" (mail) and "2026-12-12T15:52:53.925Z". None when it is not one."""
    m = re.fullmatch(r"(\d{4}-\d{2}-\d{2})[T ](\d{2}:\d{2}:\d{2})(?:\.\d{1,9})?Z?", str(value or "").strip())
    if not m:
        return None
    try:
        return calendar.timegm(time.strptime(m.group(1) + " " + m.group(2), "%Y-%m-%d %H:%M:%S"))
    except ValueError:
        return None


def follow_up_parent(res):
    """The dispatch a follow-up follows up (Orca's followUpOf), or None when it is not a valid id."""
    dispatch = res.get("dispatch") if isinstance(res.get("dispatch"), dict) else {}
    parent = dispatch.get("followUpOf")
    return parent if isinstance(parent, str) and DISPATCH_ID.fullmatch(parent) else None


def run_mail(inbox_path):
    """The run's mail as a list of dicts; empty when it cannot be read."""
    inbox = load(inbox_path)
    ires = inbox.get("result") if isinstance(inbox, dict) else None
    mails = ires.get("messages") if isinstance(ires, dict) else None
    return [m for m in mails if isinstance(m, dict)] if isinstance(mails, list) else []


def done_sender(m):
    """The dispatch a worker_done mail names, else None."""
    if m.get("type") != "worker_done":
        return None
    payload = m.get("payload")
    if isinstance(payload, str):
        try:
            payload = json.loads(payload)
        except ValueError:
            payload = None
    return payload.get("dispatchId") if isinstance(payload, dict) else None


def judge(did, show_path, inbox_path):
    """The --stop-alert decision for one dispatch: (the JSON dict, when its window ends).
    The window ends 10 minutes after the newest event that made it "leave"; None for "handle"."""
    out = {"dispatch": did}
    show = load(show_path)
    res = show.get("result") if isinstance(show, dict) else None
    if not isinstance(res, dict):
        out.update(action="handle", why="orca could not show the dispatch: handle it as step 7 says")
        return out, None
    dispatch = res.get("dispatch") if isinstance(res.get("dispatch"), dict) else {}
    parent = follow_up_parent(res)
    if parent is None:
        out.update(action="handle", why="not a follow-up dispatch: handle it as step 7 says")
        return out, None
    out["follow_up_of"] = parent
    now = time.time()
    newest = [None]

    def age(t):
        """Seconds since t when t is inside the window, else None. Keeps the newest such t."""
        if t is None or not -CLOCK_SLACK <= now - t <= FOLLOW_UP_WINDOW:
            return None
        if newest[0] is None or t > newest[0]:
            newest[0] = t
        return max(0, int(now - t))

    reported, messaged = None, None
    opened = age(stamp(dispatch.get("dispatchedAt") or dispatch.get("createdAt")))
    if opened is not None:
        messaged = (opened, "it was opened by a message")
    ours = {did, parent}
    to_us = {"dispatch:" + did, "dispatch:" + parent}
    for m in run_mail(inbox_path):
        sender = done_sender(m)
        if m.get("type") == "worker_done" and sender not in ours:
            continue
        if m.get("type") != "worker_done" and m.get("to_handle") not in to_us:
            continue
        a = age(stamp(m.get("created_at")))
        if a is None:
            continue
        if m.get("type") == "worker_done":
            if reported is None or a < reported[0]:
                reported = (a, sender)
        elif messaged is None or a < messaged[0]:
            messaged = (a, "mail to " + str(m.get("to_handle")))
    minutes = FOLLOW_UP_WINDOW // 60
    if reported is not None:
        out.update(action="leave", why="a follow-up of %s whose worker sent worker_done (from %s) %d seconds ago, "
                   "inside %d minutes: it is finishing its earlier turn, so it gets no nudge"
                   % (parent, reported[1], reported[0], minutes))
    elif messaged is not None:
        out.update(action="leave", why="a follow-up of %s that the coordinator messaged %d seconds ago (%s), "
                   "inside %d minutes: it is still taking that message in, so it gets no nudge"
                   % (parent, messaged[0], messaged[1], minutes))
    else:
        out.update(action="handle", why="a follow-up of %s with no worker_done and no message in the last "
                   "%d minutes: handle it as step 7 says" % (parent, minutes))
        return out, None
    ends = int(newest[0]) + FOLLOW_UP_WINDOW
    out["recheck_after"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(ends))
    return out, ends


def main_stop_alert(did, show_path, inbox_path):
    """--stop-alert: leave or handle one "Worker stopped without reporting".
    Prints <window end in seconds since 1970, or -><TAB><JSON line>."""
    out, ends = judge(did, show_path, inbox_path)
    print(("-" if ends is None else str(ends)) + "\t" + json.dumps(out))


def main_recheck(did, show_path, inbox_path, left_at):
    """One re-check of a stop alert left alone, after its window ended (KIT-258).
    Prints <drop | handle | leave><TAB><JSON line>."""
    left_at = int(left_at)
    res, obs, settled = show_parts(show_path)
    out = {"dispatch": did, "kind": "stop-alert", "recheck": True}
    if settled:
        out.update(action="drop", why="no longer live (%s): nothing to re-check"
                   % (str(obs.get("status") or "") or "settled"))
        print("drop\t" + json.dumps(out))
        return
    parent = follow_up_parent(res)
    for m in run_mail(inbox_path):
        sender = done_sender(m)
        t = stamp(m.get("created_at"))
        # The parent's worker_done from before it was left alone is often why it was left: it does not count again.
        if sender == did or (parent is not None and sender == parent and t is not None and t >= left_at):
            out.update(action="drop", why="it sent worker_done (from %s) after it was left alone" % sender)
            print("drop\t" + json.dumps(out))
            return
    decided, _ = judge(did, show_path, inbox_path)
    decided.pop("recheck_after", None)
    decided.update(kind="stop-alert", recheck=True)
    if decided["action"] == "leave":
        decided["why"] = "re-checked once; " + decided["why"] + "; its next turn brings a stop alert of its own"
    print(decided["action"] + "\t" + json.dumps(decided))


if sys.argv[1:2] == ["--continue"]:
    main_continue(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], int(sys.argv[6]))
elif sys.argv[1:2] == ["--stop-alert"]:
    main_stop_alert(sys.argv[2], sys.argv[3], sys.argv[4])
elif sys.argv[1:2] == ["--recheck"]:
    main_recheck(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5])
else:
    main()
PY
export SETTLED_STATES

tab="$(printf '\t')"

# warn_once <marker> <message>: says it on stderr once, until the marker is cleared.
warn_once() {
  if [ ! -e "$1" ]; then
    echo "$2" >&2
    : >"$1"
  fi
}

# check_dispatch <dispatch id>: one look at one worker; prints a JSON line for a new prompt.
check_dispatch() {
  local id=$1 out key line prev state
  state="$state_dir/$id"
  # Each orca call reads /dev/null, never a file a loop around it is reading.
  if ! orca orchestration worker-show --dispatch "$id" --json --full </dev/null >"$work/show.json" 2>/dev/null; then
    warn_once "$state.err" "orca could not show $id; it is skipped until it can"
    return 0
  fi
  [ -e "$state.err" ] && rm -f "$state.err"
  rm -f "$work/command.txt"
  orca orchestration worker-read --dispatch "$id" --source terminal --json </dev/null >"$work/read.json" 2>/dev/null || : >"$work/read.json"
  out="$(python3 -I -c "$PARSER" "$id" "$work/show.json" "$work/read.json" 0 "$work/command.txt" "$state" </dev/null 2>/dev/null)" || out=""
  if [ "$out" = more ]; then
    # If the larger read fails, the first read is parsed again as final, so the prompt is still told.
    if orca orchestration worker-read --dispatch "$id" --source terminal --json --limit 400 </dev/null >"$work/read400.json" 2>/dev/null; then
      mv -f "$work/read400.json" "$work/read.json"
    fi
    out="$(python3 -I -c "$PARSER" "$id" "$work/show.json" "$work/read.json" 1 "$work/command.txt" "$state" </dev/null 2>/dev/null)" || out=""
  fi
  case "$out" in
    ''|none|settled|more)
      # The prompt is gone: so is the file with its command.
      rm -f "$state".*.command
      [ -s "$state" ] && : >"$state" ;;
    *)
      key="${out%%"$tab"*}"
      line="${out#*"$tab"}"
      prev="$(cat "$state" 2>/dev/null)"
      if [ "$key" != "$prev" ]; then
        rm -f "$state".*.command
        if [ -s "$work/command.txt" ]; then
          mv -f "$work/command.txt" "$state.$(printf '%s' "$key" | cut -c1-12).command"
          chmod 600 "$state".*.command 2>/dev/null
        fi
        printf '%s\n' "$line"
        printf '%s\n' "$key" >"$state"
      fi ;;
  esac
  return 0
}

# list_run: writes the run's dispatches that are not settled to $work/ids.txt.
# Returns 1 when Orca's list cannot be read, so the pass is skipped.
list_run() {
  local cursor="" pages=0 next line
  : >"$work/ids.txt"
  while [ "$pages" -lt 20 ]; do
    pages=$((pages + 1))
    if [ -n "$cursor" ]; then
      orca orchestration worker-list --run "$run_id" --json --cursor "$cursor" </dev/null >"$work/list.json" 2>/dev/null || return 1
    else
      orca orchestration worker-list --run "$run_id" --json </dev/null >"$work/list.json" 2>/dev/null || return 1
    fi
    python3 -I -c "$LISTER" "$work/list.json" </dev/null >"$work/page.txt" 2>/dev/null || return 1
    [ "$(head -1 "$work/page.txt")" = error ] && return 1
    next=""
    while IFS= read -r line; do
      case "$line" in
        "next$tab"*) next="${line#next"$tab"}" ;;
        ?*) printf '%s\n' "$line" >>"$work/ids.txt" ;;
      esac
    done <"$work/page.txt"
    [ -n "$next" ] && [ "$next" != "$cursor" ] || return 0
    cursor="$next"
  done
  warn_once "$state_dir/pages.err" "the run has more than 20 pages of dispatches; only the first 20 were read"
  return 0
}

one_pass() {
  local id src
  recheck_pass
  if [ "$have_run" = 1 ]; then
    if ! list_run; then
      warn_once "$state_dir/list.err" "orca could not list the workers of $run_id; this pass is skipped"
      return 0
    fi
    [ -e "$state_dir/list.err" ] && rm -f "$state_dir/list.err"
    src="$work/ids.txt"
  else
    [ -r "$dispatch_file" ] || { echo "cannot read the dispatch file: $dispatch_file" >&2; return 0; }
    src="$dispatch_file"
  fi
  while IFS= read -r id || [ -n "$id" ]; do
    id="${id%%#*}"
    id="$(printf '%s' "$id" | tr -d '[:space:]')"
    [ -z "$id" ] && continue
    case "$id" in
      ctx_*) ;;
      *) echo "skipped a line that is not a dispatch id" >&2; continue ;;
    esac
    case "${id#ctx_}" in
      ''|*[!A-Za-z0-9_-]*) echo "skipped a line that is not a dispatch id" >&2; continue ;;
    esac
    check_dispatch "$id"
  done <"$src"
  return 0
}

# continue_one: the --continue mode, for one worker. Prints one JSON line, exit 0.
continue_one() {
  local id=$cont_dispatch out action count_file count prev_reset n
  count_file="$state_dir/$id.continues"
  count=0
  if [ -s "$count_file" ]; then
    read -r prev_reset n <"$count_file"
    case "$n" in ''|*[!0-9]*) n=0 ;; esac
    [ "$prev_reset" = "$reset_at" ] && count=$n
  fi
  if ! orca orchestration worker-show --dispatch "$id" --json --full </dev/null >"$work/show.json" 2>/dev/null; then
    printf '{"dispatch": "%s", "action": "unknown", "why": "orca could not show the worker; nothing was typed"}\n' "$id"
    return 0
  fi
  orca orchestration worker-read --dispatch "$id" --source terminal --json </dev/null >"$work/read.json" 2>/dev/null || : >"$work/read.json"
  out="$(python3 -I -c "$PARSER" --continue "$id" "$work/show.json" "$work/read.json" "$reset_at" "$count" </dev/null 2>/dev/null)" || out=""
  action="${out%%"$tab"*}"
  case "$action" in
    type)
      # Counted when it is handed out: a session that may not type (the guard refuses it) or whose
      # continue does nothing reaches the cap, and the cap raises the needs-you item.
      printf '%s %s\n' "$reset_at" "$((count + 1))" >"$count_file"
      printf '%s\n' "${out#*"$tab"}" ;;
    carried-on|gone)
      rm -f "$count_file"
      printf '%s\n' "${out#*"$tab"}" ;;
    wait|cap|unknown)
      printf '%s\n' "${out#*"$tab"}" ;;
    *)
      printf '{"dispatch": "%s", "action": "unknown", "why": "the screen could not be judged; nothing was typed"}\n' "$id" ;;
  esac
  return 0
}

# The log's lock (KIT-310): stop-alerts.lock in the state folder, a folder made with mkdir,
# which either makes it or fails, so only one process holds it (macOS has no flock). The append
# and the trim both take it, so no line is appended between the trim's tail and its move, where
# it would be lost. The holder writes its process id into it. A lock whose process is gone, or
# older than LOG_LOCK_STALE seconds, or that is not a plain folder, is stale: it is moved into the
# temporary folder and the lock is taken again. If it still cannot be had after LOG_LOCK_TRIES
# tries a tenth of a second apart, the line is added without it and the trim waits for the next
# line, so a stuck lock never stops logging.
LOG_KEEP=500
LOG_LOCK_STALE=10
LOG_LOCK_TRIES=150
log_lock="$state_dir/stop-alerts.lock"

# log_lock_stale: true when the lock is not a plain folder, its process is gone, or it is older
# (or, by a clock jump, newer) than LOG_LOCK_STALE seconds.
log_lock_stale() {
  local pid="" age
  [ -L "$log_lock" ] && return 0
  [ -e "$log_lock" ] || return 1
  [ -d "$log_lock" ] || return 0
  if [ -f "$log_lock/pid" ] && [ ! -L "$log_lock/pid" ]; then
    read -r pid _ 2>/dev/null <"$log_lock/pid"
    case "$pid" in
      ''|*[!0-9]*) ;;
      *) kill -0 "$pid" 2>/dev/null || return 0 ;;
    esac
  fi
  age="$(python3 -I -c 'import os, sys, time; print(abs(int(time.time() - os.lstat(sys.argv[1]).st_mtime)))' "$log_lock" </dev/null 2>/dev/null)"
  case "$age" in ''|*[!0-9]*) return 1 ;; esac
  [ "$age" -gt "$LOG_LOCK_STALE" ]
}

# log_lock_take: takes the lock, breaking a stale one. Returns 1 when it cannot be had.
log_lock_take() {
  local tries=0
  while [ "$tries" -lt "$LOG_LOCK_TRIES" ]; do
    if (umask 077; mkdir "$log_lock") 2>/dev/null; then
      (umask 077; printf '%s\n' "$$" >"$log_lock/pid")
      log_lock_held=1
      return 0
    fi
    tries=$((tries + 1))
    if log_lock_stale; then
      mv -f "$log_lock" "$work/lock.stale.$tries" 2>/dev/null
    else
      sleep 0.1
    fi
  done
  return 1
}

# log_lock_release: removes the lock, only while it still names this process (a lock broken as
# stale and taken by another process is that process's to remove).
log_lock_release() {
  local pid=""
  [ "$log_lock_held" = 1 ] || return 0
  log_lock_held=0
  read -r pid _ 2>/dev/null <"$log_lock/pid"
  [ "$pid" = "$$" ] || return 0
  rm -f "$log_lock/pid"
  rmdir "$log_lock" 2>/dev/null
  return 0
}

# log_stop_alert <JSON line>: adds one line to the run's stop-alerts.log, then keeps only its
# last LOG_KEEP lines (KIT-258), both under the log's lock (KIT-310). The trim goes through a file
# in the temporary folder and a move inside the same state folder, so the log is never left half
# written.
log_stop_alert() {
  local log="$state_dir/stop-alerts.log" locked=0
  if log_lock_take; then
    locked=1
  else
    echo "the stop-alerts log's lock could not be had: the line is added without it, and the log is trimmed later" >&2
  fi
  (umask 077; printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" >>"$log")
  chmod 600 "$log" 2>/dev/null
  if [ "$locked" = 1 ]; then
    if [ "$(wc -l <"$log" | tr -d ' ')" -gt "$LOG_KEEP" ]; then
      (umask 077; tail -n "$LOG_KEEP" "$log" >"$work/log.trim") && mv -f "$work/log.trim" "$log"
    fi
    log_lock_release
  fi
  return 0
}

# stop_alert_one: the --stop-alert mode, for one dispatch. Prints one JSON line, exit 0.
# Whatever cannot be read gives "handle", so a stop alert is never dropped by mistake.
# A "leave" also writes <dispatch>.recheck, "<window end> <time left alone>" in whole seconds,
# so a later --watch or --once pass re-checks it once after its window (recheck_pass).
stop_alert_one() {
  local id=$cont_dispatch raw out ends
  orca orchestration worker-show --dispatch "$id" --json --full </dev/null >"$work/show.json" 2>/dev/null || : >"$work/show.json"
  orca orchestration inbox --run "$run_id" --full --json --limit 500 </dev/null >"$work/inbox.json" 2>/dev/null || : >"$work/inbox.json"
  raw="$(python3 -I -c "$PARSER" --stop-alert "$id" "$work/show.json" "$work/inbox.json" </dev/null 2>/dev/null)" || raw=""
  ends="${raw%%"$tab"*}"
  out="${raw#*"$tab"}"
  case "$raw" in
    *"$tab"'{'*'}') ;;
    *) ends=-
       out="{\"dispatch\": \"$id\", \"action\": \"handle\", \"why\": \"the stop alert could not be judged: handle it as step 7 says\"}" ;;
  esac
  printf '%s\n' "$out"
  case "$ends" in
    ''|*[!0-9]*) ;;
    *)
      log_stop_alert "$out"
      # Written in the temporary folder and moved into place, so a symlink planted at the
      # record's name is replaced, never written through (KIT-310).
      (umask 077; printf '%s %s\n' "$ends" "$(date -u +%s)" >"$work/recheck.new") \
        && mv -f "$work/recheck.new" "$state_dir/$id.recheck" ;;
  esac
  return 0
}

# recheck_pass: on --watch and --once with --run, re-checks each stop alert left alone whose
# window has ended, once (KIT-258). Its record is moved into the temporary folder first, so a
# new "leave" for the same dispatch written meanwhile keeps a record of its own. A dispatch that
# sent worker_done, or is no longer live, is dropped; any other gets the --stop-alert decision
# again, and a "handle" prints one JSON line with "kind": "stop-alert". Every outcome is logged.
recheck_pass() {
  local f id ends left now raw act line have_inbox=0
  [ "$have_run" = 1 ] || return 0
  now="$(date -u +%s)"
  for f in "$state_dir"/ctx_*.recheck; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    id="${f##*/}"
    id="${id%.recheck}"
    case "${id#ctx_}" in
      ''|*[!A-Za-z0-9_-]*) continue ;;
    esac
    # A record that is a symlink, a FIFO or anything but a regular file is never read or
    # followed (KIT-310): it is moved aside to <dispatch>.recheck.skipped, kept for a look, and
    # logged once.
    if [ -L "$f" ] || [ ! -f "$f" ]; then
      mv -f "$f" "$f.skipped" 2>/dev/null \
        && log_stop_alert "{\"dispatch\": \"$id\", \"kind\": \"stop-alert\", \"recheck\": true, \"action\": \"skip\", \"why\": \"its re-check record is a symlink or not a regular file: skipped unread, moved to $id.recheck.skipped\"}"
      continue
    fi
    ends=""
    left=""
    read -r ends left _ <"$f"
    case "$ends" in ''|*[!0-9]*) ends="" ;; esac
    case "$left" in ''|*[!0-9]*) left="" ;; esac
    # A record that cannot be read is re-checked now, never dropped unseen.
    if [ -n "$ends" ] && [ -n "$left" ]; then
      [ "$now" -gt "$ends" ] || continue
    else
      left="$now"
    fi
    mv -f "$f" "$work/recheck.claimed" 2>/dev/null || continue
    if [ "$have_inbox" = 0 ]; then
      orca orchestration inbox --run "$run_id" --full --json --limit 500 </dev/null >"$work/inbox.json" 2>/dev/null || : >"$work/inbox.json"
      have_inbox=1
    fi
    orca orchestration worker-show --dispatch "$id" --json --full </dev/null >"$work/show.json" 2>/dev/null || : >"$work/show.json"
    raw="$(python3 -I -c "$PARSER" --recheck "$id" "$work/show.json" "$work/inbox.json" "$left" </dev/null 2>/dev/null)" || raw=""
    act="${raw%%"$tab"*}"
    line="${raw#*"$tab"}"
    case "$raw" in
      drop"$tab"'{'*'}'|handle"$tab"'{'*'}'|leave"$tab"'{'*'}') ;;
      *) act=handle
         line="{\"dispatch\": \"$id\", \"kind\": \"stop-alert\", \"recheck\": true, \"action\": \"handle\", \"why\": \"the re-check could not be judged: handle it as step 7 says\"}" ;;
    esac
    [ "$act" = handle ] && printf '%s\n' "$line"
    log_stop_alert "$line"
  done
  return 0
}

if [ "$mode" = continue ]; then
  continue_one
  exit 0
fi
if [ "$mode" = stop-alert ]; then
  stop_alert_one
  exit 0
fi
if [ "$mode" = once ]; then
  one_pass
  exit 0
fi
while :; do
  one_pass
  sleep "$interval"
done
