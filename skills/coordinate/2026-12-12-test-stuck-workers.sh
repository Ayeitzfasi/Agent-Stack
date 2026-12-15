#!/bin/bash
# Test for stuck and runaway workers (the plan task "Catch stuck and runaway workers"):
# 2026-12-12-stuck-workers.py, the caps in the state helper (init, set-limits), the precheck's
# reasons, and the skills' words for it. The plan task's Check, with stand-in workers:
#   - a worker past its time cap is stopped with a handoff note;
#   - an idle one is asked, then stopped;
#   - a planted limit message pauses the run until the named time and raises one item.
# Prints one line per check:  OK|WRONG | check.  Exits 1 if any check is wrong.
#
#   skills/coordinate/2026-12-12-test-stuck-workers.sh
#
# Everything happens in one mktemp folder, deleted at the end: a made-up repo with real git
# worktrees for the stand-in workers, a made-up run state, a made-up HOME with Claude Code
# session logs, and stand-in orca, gh and git-logging commands first on PATH. The stand-in orca
# answers from canned files and logs what it was asked. No network, no real Orca, no model call.

HERE=$(cd "$(dirname "$0")" && pwd -P)
ROOT=$(cd "$HERE/../.." && pwd -P)
STATE_PY="$HERE/2026-12-06-round-state.py"
STUCK="$HERE/2026-12-12-stuck-workers.py"
PRECHECK="$HERE/2026-12-06-precheck.sh"
WATCH="$ROOT/skills/watch-workers/2026-12-06-watch-workers.sh"
NEEDS="$ROOT/skills/needs-you/2026-12-06-needs-you.py"
SKILL="$HERE/SKILL.md"
REF="$HERE/2026-12-12-coordinate-stuck-workers.md"
WSKILL="$ROOT/skills/watch-workers/SKILL.md"
REAL_GIT=$(command -v git)
REAL_JQ=$(command -v jq || echo /usr/bin/jq)

export GIT_AUTHOR_NAME=Example GIT_AUTHOR_EMAIL=example@example.invalid
export GIT_COMMITTER_NAME=Example GIT_COMMITTER_EMAIL=example@example.invalid
export GIT_CONFIG_NOSYSTEM=1
unset CLAUDE_PLUGIN_ROOT

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-stuck-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
TMP=$(cd "$TMP" && pwd -P)
S="$TMP/stub"
mkdir -p "$TMP/bin" "$S" "$TMP/home" "$TMP/zeroe" "$TMP/ws"
export STUB_DIR="$S" ZEROE_AGENTIC_DIR="$TMP/zeroe" HOME="$TMP/home"

fails=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then echo "OK    | $name"; else echo "WRONG | $name"; fails=$((fails + 1)); fi
}
is() { [ "$1" = "$2" ]; }
has() { grep -qF -- "$2" "$1"; }
rs() { python3 -I "$STATE_PY" "$@"; }
q() { python3 -I -c 'import shlex,sys; print(shlex.quote(sys.argv[1]))' "$1"; }
sw() { python3 -I "$STUCK" "$@"; }
at() {  # at <minutes from now> -> a UTC time
  python3 -I -c 'import sys,datetime as d; print((d.datetime.now(d.timezone.utc)+d.timedelta(minutes=float(sys.argv[1]))).strftime("%Y-%m-%dT%H:%M:%SZ"))' "$1"
}
row() {  # row <check json file> <dispatch> <field>
  "$REAL_JQ" -r --arg d "$2" --arg f "$3" '.rows[] | select(.dispatch == $d) | .[$f] | tostring' "$1"
}
screen() { printf '%s\n' "${@:2}" > "$S/screen-$1.txt"; }   # screen <dispatch> <lines...>
plant() {  # plant <run> <python statement on st>: change the state as a test setup step
  python3 -I -c 'import json,sys; p=sys.argv[1]; st=json.load(open(p)); exec(sys.argv[2]); json.dump(st, open(p, "w"))' \
    "$ZEROE_AGENTIC_DIR/coordinator/$1/state.json" "$2"
}
mark() {  # mark <run> <python statement on m>: change what the check saw last
  python3 -I -c 'import json,sys; p=sys.argv[1]; m=json.load(open(p)); exec(sys.argv[2]); json.dump(m, open(p, "w"))' \
    "$ZEROE_AGENTIC_DIR/coordinator/$1/stuck-workers.json" "$2"
}

# ================================================================ the stand-in commands
cat > "$TMP/bin/orca" <<'__ORCA__'
#!/bin/bash
S="${STUB_DIR:?}"
printf 'orca %s\n' "$*" >> "$S/orca.log"
get() { local want=$1; shift; while [ $# -gt 0 ]; do if [ "$1" = "$want" ]; then printf '%s' "$2"; return; fi; shift; done; }
case "$1 $2" in
  "orchestration worker-show")
    d=$(get --dispatch "$@")
    if [ -f "$S/show-$d.json" ]; then cat "$S/show-$d.json"
    else printf '{"ok":true,"result":{"dispatch":{"status":"dispatched"},"observation":{"status":"live","exactWorker":true,"agentWait":null},"terminal":{"handle":"term_%s"}}}\n' "$d"; fi ;;
  "orchestration worker-read")
    d=$(get --dispatch "$@")
    [ -f "$S/unreadable-$d" ] && { echo "pane not readable" >&2; exit 1; }
    if [ -f "$S/screen-$d.txt" ]; then
      python3 -I -c 'import json,sys; print(json.dumps({"ok":True,"result":{"terminal":{"tail":open(sys.argv[1],encoding="utf-8").read().splitlines()}}}))' "$S/screen-$d.txt"
    else echo '{"ok":true,"result":{"terminal":{"tail":[]}}}'; fi ;;
  "orchestration worker-stop") printf '{"ok":true,"result":{"processAction":"closed_agent_terminal"}}\n' ;;
  "orchestration inbox") echo '{"ok":true,"result":{"messages":[],"count":0}}' ;;
  "account list")
    echo '{"ok":true,"result":{"rateLimits":{"claude":{"session":{"usedPercent":20},"weekly":{"usedPercent":10},"extraUsage":{"enabled":false}},"codex":{"session":{"usedPercent":5},"weekly":{"usedPercent":5}}}}}' ;;
  *) echo '{"ok":true,"result":{}}' ;;
esac
__ORCA__
cat > "$TMP/bin/gh" <<'__GH__'
#!/bin/bash
printf 'gh %s\n' "$*" >> "${STUB_DIR:?}/gh.log"
echo "stand-in gh: no GitHub here" >&2
exit 1
__GH__
# A git that logs each call, so a check can show the helper runs no git in a workspace.
cat > "$TMP/bin/git" <<__GIT__
#!/bin/bash
printf 'git %s\n' "\$*" >> "\${STUB_DIR:?}/git.log"
exec "$REAL_GIT" "\$@"
__GIT__
chmod +x "$TMP/bin/orca" "$TMP/bin/gh" "$TMP/bin/git"
export PATH="$TMP/bin:$PATH"

# ================================================================ the made-up world
"$REAL_GIT" init -q -b main "$TMP/repo"
printf '# Demo\n' > "$TMP/repo/README.md"
"$REAL_GIT" -C "$TMP/repo" add README.md && "$REAL_GIT" -C "$TMP/repo" commit -q -m "Start the demo repo"
worker() {  # worker <run> <short name> [agent]: a real worktree and a recorded worker
  local run=$1 n=$2
  "$REAL_GIT" -C "$TMP/repo" worktree add -q -b "session-90-kit1-$n" "$TMP/ws/$n" main
  rs record-worker "$run" --agent "${3:-claude}" --dispatch "ctx_$n" --task "task_$n" --branch "session-90-kit1-$n" --worktree "$TMP/ws/$n" >/dev/null
}
started() { plant "$1" "st['workers']['ctx_$2']['started_at']='$3'"; }

for f in "$0" "$PRECHECK"; do check "bash -n $(basename "$f")" bash -n "$f"; done
check "python parses the stuck-workers helper" python3 -I -c "import ast,sys; ast.parse(open(sys.argv[1]).read())" "$STUCK"

# ---------------------------------------------------------------- the caps: init, set-limits
R=run_stuck01
rs init "$R" --repo Example/stuck --repo-path "$TMP/repo" >/dev/null 2>&1
check "init: max_task_hours defaults to 2" is "$(rs get "$R" settings.max_task_hours)" 2
check "init: task_token_budget defaults to 3,000,000" is "$(rs get "$R" settings.task_token_budget)" 3000000
check "init: idle_minutes defaults to 45" is "$(rs get "$R" settings.idle_minutes)" 45
rs init run_stuck02 --repo Example/stuck2 --repo-path "$TMP/repo" --max-task-hours 1.5 --task-token-budget 2000000 --idle-minutes 30 >/dev/null 2>&1
check "init: --max-task-hours sets it (1.5)" is "$(rs get run_stuck02 settings.max_task_hours)" 1.5
check "init: --task-token-budget and --idle-minutes set them" sh -c '[ "$1" = 2000000 ] && [ "$2" = 30 ]' _ \
  "$(rs get run_stuck02 settings.task_token_budget)" "$(rs get run_stuck02 settings.idle_minutes)"
rs init run_stuck03 --repo Example/stuck3 --repo-path "$TMP/repo" --idle-minutes 2 >/dev/null 2>&1; rc=$?
check "init: an idle_minutes below 10 is refused (exit 2), and no state is made" \
  sh -c '[ "$1" = 2 ] && [ ! -e "$2" ]' _ "$rc" "$ZEROE_AGENTIC_DIR/coordinator/run_stuck03/state.json"
rs set-limits run_stuck02 max_task_hours=3 idle_minutes=60 > "$TMP/limits.json" 2>&1
check "set-limits: changes the caps on a run that exists" sh -c '[ "$1" = 3 ] && [ "$2" = 60 ]' _ \
  "$(rs get run_stuck02 settings.max_task_hours)" "$(rs get run_stuck02 settings.idle_minutes)"
check "set-limits: prints the caps in use" is "$("$REAL_JQ" -r .task_token_budget "$TMP/limits.json")" 2000000
before=$(shasum "$ZEROE_AGENTIC_DIR/coordinator/run_stuck02/state.json")
rs set-limits run_stuck02 max_task_hours=4 task_token_budget=lots > "$TMP/limits2.err" 2>&1; rc=$?
check "set-limits: a value that is not a number is refused (exit 2), nothing changed" \
  sh -c '[ "$1" = 2 ] && [ "$2" = "$3" ]' _ "$rc" "$before" "$(shasum "$ZEROE_AGENTIC_DIR/coordinator/run_stuck02/state.json")"
rs set-limits run_stuck02 max_workers=9 > "$TMP/limits3.err" 2>&1; rc=$?
check "set-limits: refuses any other setting (exit 2)" sh -c '[ "$1" = 2 ] && grep -q "Only idle_minutes, max_task_hours, task_token_budget may be set" "$2"' _ "$rc" "$TMP/limits3.err"
rs set-limits run_stuck02 task_token_budget=1e9 >/dev/null 2>&1; rc=$?
check "set-limits: the top of the token range is allowed" is "$rc" 0
rs set-limits run_stuck02 max_task_hours=nan >/dev/null 2>&1; rc=$?
check "set-limits: nan is refused" is "$rc" 2
plant run_stuck02 "[st['settings'].pop(k) for k in ('max_task_hours','task_token_budget','idle_minutes')]"
sw check run_stuck02 > "$TMP/old.json" 2>/dev/null
check "a run made before the caps reads the defaults" is "$("$REAL_JQ" -c .caps "$TMP/old.json")" '{"idle_minutes":45,"max_task_hours":2,"task_token_budget":3000000}'
plant run_stuck02 "st['settings']['idle_minutes']='soon'"
sw check run_stuck02 > "$TMP/old2.json" 2>/dev/null
check "a cap set by hand to nonsense reads as its default" is "$("$REAL_JQ" -r .caps.idle_minutes "$TMP/old2.json")" 45

# ---------------------------------------------------------------- a worker past its time cap: asked, then stopped with a handoff note
worker "$R" time
started "$R" time "$(at -180)"
screen ctx_time "⏺ Running the tests" "✻ Testing… (12s · esc to interrupt)"
sw check "$R" --now "$(at 0)" > "$TMP/t1.json" 2>"$TMP/t1.err"; rc=$?
check "time cap: check runs (exit 0)" is "$rc" 0
check "time cap: a worker 3 hours in, still changing, is asked" is "$(row "$TMP/t1.json" ctx_time action)" ask
check "time cap: why names max_task_hours" sh -c 'case "$1" in *"past max_task_hours 2"*) exit 0;; esac; exit 1' _ "$(row "$TMP/t1.json" ctx_time why)"
check "time cap: its age is in the row" sh -c 'awk "BEGIN{exit !($1 >= 2.9 && $1 <= 3.1)}"' _ "$(row "$TMP/t1.json" ctx_time age_hours)"
sw ask "$R" ctx_time > "$TMP/t-ask.json" 2>/dev/null
body=$("$REAL_JQ" -r .body_file "$TMP/t-ask.json")
check "ask: writes the status question to outbox/status-<dispatch>.md" is "$body" "$ZEROE_AGENTIC_DIR/coordinator/$R/outbox/status-ctx_time.md"
check "ask: the question asks for a handoff note when it cannot finish" has "$body" "write a handoff note with the handoff skill under handoffs/"
check "ask: the question names the cap it is past" has "$body" "past max_task_hours"
check "ask: the question says what happens without progress" has "$body" "orca orchestration worker-stop"
check "ask: the send command goes to the worker's dispatch, as an interrupt, from the body file" \
  is "$("$REAL_JQ" -r .command "$TMP/t-ask.json")" "orca orchestration send --to dispatch:ctx_time --run $R --subject 'Status check' --body-file $(q "$body") --interrupt"
check "ask: the reason to record is time" is "$("$REAL_JQ" -r .reason "$TMP/t-ask.json")" time
sw asked "$R" ctx_time --reason time --now "$(at 0)" > "$TMP/t-asked.json" 2>/dev/null
check "asked: recorded, first time" is "$("$REAL_JQ" -r .first "$TMP/t-asked.json")" true
sw check "$R" --now "$(at 5)" > "$TMP/t2.json" 2>/dev/null
check "time cap: 5 minutes after the question it waits for an answer" is "$(row "$TMP/t2.json" ctx_time action)" wait-answer
sw check "$R" --now "$(at 20)" > "$TMP/t3.json" 2>/dev/null
check "time cap: no change since the question, 20 minutes on -> stop" is "$(row "$TMP/t3.json" ctx_time action)" stop
check "time cap: why says no progress since the status question" sh -c 'case "$1" in *"no progress in 20 minutes since the status question (time)"*) exit 0;; esac; exit 1' _ "$(row "$TMP/t3.json" ctx_time why)"
sw stop "$R" ctx_time --now "$(at 20)" > "$TMP/t-stop.json" 2>/dev/null
note=$("$REAL_JQ" -r .resume_note "$TMP/t-stop.json")
check "stop: the resume note is outbox/resume-<dispatch>.md, where no-worker and the restart look" is "$note" "$ZEROE_AGENTIC_DIR/coordinator/$R/outbox/resume-ctx_time.md"
check "stop: the handoff note has the handoff skill's sections" sh -c 'for s in "## Goal" "## State" "## Why it stopped" "## Next step" "## Unverified"; do grep -qF -- "$s" "$1" || exit 1; done' _ "$note"
check "stop: the note names the branch, the workspace and why" sh -c 'grep -qF "session-90-kit1-time" "$1" && grep -qF "$2" "$1" && grep -qF "no progress in 20 minutes" "$1"' _ "$note" "$TMP/ws/time"
check "stop: the note is private (600)" sh -c '[ "$(stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1")" = 600 ]' _ "$note"
check "stop: first command is worker-stop on that dispatch" is "$("$REAL_JQ" -r '.commands[0]' "$TMP/t-stop.json")" "orca orchestration worker-stop --dispatch ctx_time --json"
check "stop: second command marks the worker failed" is "$("$REAL_JQ" -r '.commands[1]' "$TMP/t-stop.json")" "python3 -I $(q "$STATE_PY") set-worker $R ctx_time status=failed"
check "stop: the item is a blocking failure, id failure:<owner/name>:<task id>" \
  is "$("$REAL_JQ" -c '.item | [.id, .kind, .blocking]' "$TMP/t-stop.json")" '["failure:Example/stuck:task_time","failure",true]'
# The round runs what stop printed, as the reference file says.
: > "$S/orca.log"
eval "$("$REAL_JQ" -r '.commands[0]' "$TMP/t-stop.json")" >/dev/null
eval "$("$REAL_JQ" -r '.commands[1]' "$TMP/t-stop.json")" >/dev/null
check "time cap: the stand-in Orca was asked to stop exactly that worker" is "$(cat "$S/orca.log")" "orca orchestration worker-stop --dispatch ctx_time --json"
check "time cap: the worker is failed in the state, so it holds no slot" is "$(rs get "$R" workers.ctx_time.status)" failed
python3 -I "$NEEDS" add --id "$("$REAL_JQ" -r .item.id "$TMP/t-stop.json")" --repo Example/stuck --kind failure \
  --title "$("$REAL_JQ" -r .item.title "$TMP/t-stop.json")" --blocking > "$TMP/t-item.out" 2>&1; rc=$?
check "time cap: needs-you takes the item as printed (title within its rules)" is "$rc" 0
sw check "$R" --now "$(at 25)" > "$TMP/t4.json" 2>/dev/null
check "time cap: a stopped worker is no longer checked" is "$("$REAL_JQ" '[.rows[] | select(.dispatch == "ctx_time")] | length' "$TMP/t4.json")" 0

# Past the cap, answers and keeps working: it has idle_minutes from the question, then stops anyway.
worker "$R" long
started "$R" long "$(at -150)"
screen ctx_long "✻ Working… (1s · esc to interrupt)"
sw check "$R" --now "$(at 0)" > /dev/null 2>&1
sw asked "$R" ctx_long --reason time --now "$(at 0)" > /dev/null 2>&1
screen ctx_long "✻ Working… (20m · esc to interrupt)"
sw check "$R" --now "$(at 20)" > "$TMP/l1.json" 2>/dev/null
check "time cap: past the cap but changing, 20 minutes after the question -> still waits" is "$(row "$TMP/l1.json" ctx_long action)" wait-answer
screen ctx_long "✻ Working… (46m · esc to interrupt)"
sw check "$R" --now "$(at 46)" > "$TMP/l2.json" 2>/dev/null
check "time cap: still past the cap idle_minutes after the question -> stop, even with progress" is "$(row "$TMP/l2.json" ctx_long action)" stop
check "time cap: why names the cap and the time since the question" sh -c 'case "$1" in *"past max_task_hours 2, 46 minutes after the status question"*) exit 0;; esac; exit 1' _ "$(row "$TMP/l2.json" ctx_long why)"
rs set-worker "$R" ctx_long status=failed >/dev/null

# ---------------------------------------------------------------- an idle worker: asked, then stopped
worker "$R" idle
screen ctx_idle "⏺ Wrote the brief." "" "│ >                            │"
sw check "$R" --now "$(at 0)" > "$TMP/i1.json" 2>/dev/null
check "idle: first seen, within its caps -> ok" is "$(row "$TMP/i1.json" ctx_idle action)" ok
sw check "$R" --now "$(at 30)" > "$TMP/i2.json" 2>/dev/null
check "idle: the same screen and git for 30 minutes -> still ok (idle_minutes 45)" is "$(row "$TMP/i2.json" ctx_idle action)" ok
sw check "$R" --now "$(at 46)" > "$TMP/i3.json" 2>/dev/null
check "idle: no change for 46 minutes -> ask" is "$(row "$TMP/i3.json" ctx_idle action)" ask
check "idle: why says no change on screen or in git" sh -c 'case "$1" in *"no change on screen or in git for 46 minutes (idle_minutes 45)"*) exit 0;; esac; exit 1' _ "$(row "$TMP/i3.json" ctx_idle why)"
sw ask "$R" ctx_idle > "$TMP/i-ask.json" 2>/dev/null
check "idle: the reason to record is idle" is "$("$REAL_JQ" -r .reason "$TMP/i-ask.json")" idle
sw asked "$R" ctx_idle --reason idle --now "$(at 46)" >/dev/null 2>&1
sw check "$R" --now "$(at 66)" > "$TMP/i4.json" 2>/dev/null
check "idle: no change 20 minutes after the question -> stop" is "$(row "$TMP/i4.json" ctx_idle action)" stop
sw stop "$R" ctx_idle --now "$(at 66)" > "$TMP/i-stop.json" 2>/dev/null
check "idle: stop writes its handoff note too" sh -c 'grep -qF "## Why it stopped" "$1" && grep -qF "no progress in 20 minutes since the status question (idle)" "$1"' _ "$("$REAL_JQ" -r .resume_note "$TMP/i-stop.json")"
rs set-worker "$R" ctx_idle status=failed >/dev/null

# An idle worker that answers carries on: the ask is cleared.
worker "$R" wakes
screen ctx_wakes "⏺ Waiting." "│ >                            │"
sw check "$R" --now "$(at 0)" >/dev/null 2>&1
sw check "$R" --now "$(at 50)" > "$TMP/w1.json" 2>/dev/null
check "idle: a second idle worker is asked" is "$(row "$TMP/w1.json" ctx_wakes action)" ask
sw asked "$R" ctx_wakes --reason idle --now "$(at 50)" >/dev/null 2>&1
screen ctx_wakes "⏺ Status: writing the tests now." "✻ Writing… (3s · esc to interrupt)"
sw check "$R" --now "$(at 70)" > "$TMP/w2.json" 2>/dev/null
check "idle: a worker whose screen changed after the question carries on -> ok" is "$(row "$TMP/w2.json" ctx_wakes action)" ok
check "idle: and its ask is cleared" is "$("$REAL_JQ" -r '.ctx_wakes | has("asked_at")' "$ZEROE_AGENTIC_DIR/coordinator/$R/stuck-workers.json")" false

# A commit in the workspace is progress too, with the same screen.
worker "$R" commits
screen ctx_commits "⏺ Committing." "│ >                            │"
sw check "$R" --now "$(at 0)" >/dev/null 2>&1
sw asked "$R" ctx_commits --reason idle --now "$(at 0)" >/dev/null 2>&1
printf 'one\n' > "$TMP/ws/commits/one.txt"
"$REAL_GIT" -C "$TMP/ws/commits" add one.txt && "$REAL_GIT" -C "$TMP/ws/commits" commit -q -m "Add one"
: > "$S/git.log"
sw check "$R" --now "$(at 20)" > "$TMP/c1.json" 2>/dev/null
check "git: a new commit after the question is progress -> ok" is "$(row "$TMP/c1.json" ctx_commits action)" ok
check "git: the check ran no git at all (it reads the workspace's files)" sh -c '[ ! -s "$1" ]' _ "$S/git.log"
rs set-worker "$R" ctx_commits status=failed >/dev/null
rs set-worker "$R" ctx_wakes status=failed >/dev/null

# ---------------------------------------------------------------- the token budget
worker "$R" tok
started "$R" tok "$(at -30)"
screen ctx_tok "✻ Working… (2s · esc to interrupt)"
folder=$(python3 -I -c 'import re,sys; print(re.sub(r"[^A-Za-z0-9]", "-", sys.argv[1]))' "$TMP/ws/tok")
mkdir -p "$HOME/.claude/projects/$folder/sess1/subagents"
logline() {  # logline <minutes from now> <request id> <input> <cache write> <cache read> <output>
  printf '{"type":"assistant","timestamp":"%s","requestId":"%s","message":{"model":"claude-opus-5-5","usage":{"input_tokens":%s,"cache_creation_input_tokens":%s,"cache_read_input_tokens":%s,"output_tokens":%s}}}\n' \
    "$(at "$1")" "$2" "$3" "$4" "$5" "$6"
}
{ logline -60 req_old 9000000 0 0 0      # before the worker started: not counted
  logline -20 req_a 1000 1000000 50000000 500000
  logline -20 req_a 1000 1000000 50000000 500000   # the same request twice: counted once
  logline -10 req_b 0 500000 90000000 0
} > "$HOME/.claude/projects/$folder/sess1.jsonl"
logline -5 req_c 0 0 0 200000 > "$HOME/.claude/projects/$folder/sess1/subagents/agent-1.jsonl"
sw check "$R" > "$TMP/k1.json" 2>/dev/null
check "tokens: input, cache writes and output since the start, each request once, subagents in; cache reads out" is "$(row "$TMP/k1.json" ctx_tok tokens)" 2201000
check "tokens: under the budget -> ok" is "$(row "$TMP/k1.json" ctx_tok action)" ok
logline -1 req_d 0 0 0 900000 >> "$HOME/.claude/projects/$folder/sess1.jsonl"
sw check "$R" > "$TMP/k2.json" 2>/dev/null
check "tokens: 3.1 million -> ask" is "$(row "$TMP/k2.json" ctx_tok action)" ask
check "tokens: why names task_token_budget" sh -c 'case "$1" in *"3101000 tokens, past task_token_budget 3000000"*) exit 0;; esac; exit 1' _ "$(row "$TMP/k2.json" ctx_tok why)"
sw check "$R" --projects "$TMP/nowhere" > "$TMP/k3.json" 2>/dev/null
check "tokens: no session log found -> tokens null, with why, and no token cap" sh -c '[ "$1" = null ] && [ "$2" = "no session log for its workspace since it started" ]' _ \
  "$(row "$TMP/k3.json" ctx_tok tokens)" "$(row "$TMP/k3.json" ctx_tok tokens_why)"
rs set-worker "$R" ctx_tok status=failed >/dev/null

# ---------------------------------------------------------------- a planted usage limit: paused until the named time, one item
worker "$R" limit
screen ctx_limit "⏺ Running the tests" "" "  ⎿  You've hit your 5-hour limit · resets 9:20pm" "     /upgrade to increase your usage limit." "" "│ >                            │"
sw check "$R" --now "$(at 0)" >/dev/null 2>&1
sw check "$R" --now "$(at 90)" > "$TMP/u1.json" 2>/dev/null
check "limit: a screen at a usage limit, unchanged for 90 minutes, is paused, not asked" is "$(row "$TMP/u1.json" ctx_limit action)" paused
check "limit: the watcher sees the same screen as kind usage-limit (the one pattern)" sh -c '
  printf "%s\n" ctx_limit > "$1/d.txt"
  "$2" --once --dispatch-file "$1/d.txt" 2>/dev/null | grep -q "\"kind\": \"usage-limit\""' _ "$TMP" "$WATCH"
reset=$(at 60)
rs set-worker "$R" ctx_limit waiting_reset="$reset" >/dev/null
screen ctx_limit "⏺ Waiting." "│ >                            │"
mark "$R" "m['ctx_limit']['changed_at']='$(at -120)'"
sw check "$R" > "$TMP/u2.json" 2>/dev/null
check "limit: a worker with its reset recorded is paused until that time, even idle" sh -c '[ "$1" = paused ] && [ "$2" = "$3" ]' _ \
  "$(row "$TMP/u2.json" ctx_limit action)" "$(row "$TMP/u2.json" ctx_limit until)" "$reset"
bash "$PRECHECK" "$R" > "$TMP/u-pre.out" 2>"$TMP/u-pre.err"
check "limit: the precheck wakes no round for a paused worker" sh -c '! grep -q "ctx_limit" "$1"' _ "$TMP/u-pre.out"
sw check "$R" --now "$(at 80)" > "$TMP/u3.json" 2>/dev/null
check "limit: past the reset and its grace, still idle -> asked as stuck" is "$(row "$TMP/u3.json" ctx_limit action)" ask
rs set-worker "$R" ctx_limit waiting_reset="$(at -2)" >/dev/null
rs continue-due "$R" > "$TMP/u-due.json" 2>/dev/null
check "limit: after the named time, continue-due lists it (Resume workers in place)" is "$("$REAL_JQ" -r '.[0].dispatch' "$TMP/u-due.json")" ctx_limit
screen ctx_limit "  ⎿  You've hit your 5-hour limit · resets 9:20pm" "│ >                            │"
: > "$TMP/u-actions.txt"
for i in 1 2 3 4; do
  bash "$WATCH" --continue --run "$R" --dispatch ctx_limit --reset-at "$("$REAL_JQ" -r '.[0].reset_at' "$TMP/u-due.json")" 2>/dev/null \
    | "$REAL_JQ" -r .action >> "$TMP/u-actions.txt"
done
check "limit: the watcher hands out three continues, then cap-reached" is "$(tr '\n' ' ' < "$TMP/u-actions.txt")" "type-continue type-continue type-continue cap-reached "
uid="usage-continue:ctx_limit:$("$REAL_JQ" -r '.[0].reset_at' "$TMP/u-due.json")"
python3 -I "$NEEDS" add --id "$uid" --repo Example/stuck --kind failure --title "worker task_limit: still paused at a usage limit after three continues" --blocking >/dev/null 2>&1
python3 -I "$NEEDS" add --id "$uid" --repo Example/stuck --kind failure --title "worker task_limit: still paused at a usage limit after three continues" --blocking >/dev/null 2>&1
check "limit: one open item, however often a round adds it" \
  is "$(python3 -I "$NEEDS" list --json 2>/dev/null | "$REAL_JQ" --arg id "$uid" '[.. | objects | select(.id? == $id)] | length')" 1
rs set-worker "$R" ctx_limit status=failed >/dev/null

# ---------------------------------------------------------------- never stuck: held, Codex, not live, unreadable
worker "$R" held
screen ctx_held "Do you want to proceed?" "❯ 1. Yes" "  2. No"
printf '{"ok":true,"result":{"dispatch":{"status":"dispatched"},"observation":{"status":"live","agentWait":{"source":"hook"}}}}\n' > "$S/show-ctx_held.json"
worker "$R" codex codex
worker "$R" gone
printf '{"ok":true,"result":{"dispatch":{"status":"dispatched"},"observation":{"status":"exited"}}}\n' > "$S/show-ctx_gone.json"
worker "$R" dark
: > "$S/unreadable-ctx_dark"
for d in held codex gone dark; do started "$R" "$d" "$(at -30)"; done
sw check "$R" --now "$(at 0)" >/dev/null 2>&1
sw check "$R" --now "$(at 50)" > "$TMP/n1.json" 2>/dev/null   # 80 minutes old: within the time cap, idle 50
check "held: a worker on a prompt only a person can answer is left to step h" is "$(row "$TMP/n1.json" ctx_held action)" held
check "codex: a Codex worker is left alone" is "$(row "$TMP/n1.json" ctx_codex action)" leave
check "gone: a worker Orca says exited is left to step f" sh -c '[ "$1" = leave ] && case "$2" in *"Orca says exited"*) exit 0;; esac; exit 1' _ "$(row "$TMP/n1.json" ctx_gone action)" "$(row "$TMP/n1.json" ctx_gone why)"
check "unreadable screen: git alone still judges idleness" is "$(row "$TMP/n1.json" ctx_dark action)" ask
for d in held codex gone dark; do rs set-worker "$R" "ctx_$d" status=failed >/dev/null; done

# Asked while nothing could be read (QA N4): the first reading later is the baseline, not progress.
worker "$R" blind
screen ctx_blind "⏺ Idle." "│ >                            │"
sw check "$R" --now "$(at 0)" >/dev/null 2>&1
sw asked "$R" ctx_blind --reason idle --now "$(at 0)" >/dev/null 2>&1
mark "$R" "m['ctx_blind']['asked_fp']=None"
sw check "$R" --now "$(at 20)" > "$TMP/b1.json" 2>/dev/null
check "blind ask: readable again later -> waits, does not count as progress" is "$(row "$TMP/b1.json" ctx_blind action)" wait-answer
sw check "$R" --now "$(at 40)" > "$TMP/b2.json" 2>/dev/null
check "blind ask: still unchanged 20 minutes after that first reading -> stop" is "$(row "$TMP/b2.json" ctx_blind action)" stop
rs set-worker "$R" ctx_blind status=failed >/dev/null

# ---------------------------------------------------------------- stopped without reporting: one Continue, then stalled (G79)
worker "$R" quiet
screen ctx_quiet "⏺ Self-check done." "│ >                            │"
sw asked "$R" ctx_quiet --reason continue > "$TMP/q1.json" 2>/dev/null
check "continue: the first carry-on is recorded (first true)" is "$("$REAL_JQ" -r .first "$TMP/q1.json")" true
screen ctx_quiet "⏺ Pushing the branch." "✻ Working… (2s · esc to interrupt)"
sw check "$R" --now "$(at 20)" > "$TMP/q2.json" 2>/dev/null
check "continue: it carried on -> ok" is "$(row "$TMP/q2.json" ctx_quiet action)" ok
sw asked "$R" ctx_quiet --reason continue > "$TMP/q3.json" 2>/dev/null
check "continue: a second stop without reporting is a stall: first false, next stop" is "$("$REAL_JQ" -c '[.first, .next]' "$TMP/q3.json")" '[false,"stop"]'
sw stop "$R" ctx_quiet > "$TMP/q4.json" 2>/dev/null
check "continue: the stall's handoff note says why" has "$("$REAL_JQ" -r .resume_note "$TMP/q4.json")" "stopped without reporting again after its one carry-on (G79)"
rs set-worker "$R" ctx_quiet status=failed >/dev/null

# ---------------------------------------------------------------- the precheck wakes a round
worker "$R" pre
screen ctx_pre "⏺ Idle." "│ >                            │"
sw check "$R" >/dev/null 2>&1
mark "$R" "m['ctx_pre']['changed_at']='$(at -60)'"
bash "$PRECHECK" "$R" > "$TMP/p1.out" 2>"$TMP/p1.err"; rc=$?
check "precheck: an idle worker wakes a round (exit 0)" is "$rc" 0
check "precheck: the reason names the worker and its status question" grep -q "worker ctx_pre needs its status question: no change on screen or in git" "$TMP/p1.out"
sw asked "$R" ctx_pre --reason idle >/dev/null 2>&1
bash "$PRECHECK" "$R" > "$TMP/p2.out" 2>"$TMP/p2.err"; rc=$?
check "precheck: just asked -> no stuck reason (waits for the answer)" sh -c '! grep -q "ctx_pre" "$1"' _ "$TMP/p2.out"
mark "$R" "m['ctx_pre']['asked_at']='$(at -20)'"
bash "$PRECHECK" "$R" > "$TMP/p3.out" 2>"$TMP/p3.err"; rc=$?
check "precheck: no progress 20 minutes after the question wakes a round for the stop" grep -q "worker ctx_pre needs a stop: no progress" "$TMP/p3.out"
rs lock "$R" --holder test > "$TMP/lock.json" 2>/dev/null
bash "$PRECHECK" "$R" > "$TMP/p4.out" 2>&1; rc=$?
check "precheck: while a round holds the lock it gives nothing (exit 1)" is "$rc" 1
rs unlock "$R" --token "$("$REAL_JQ" -r .token "$TMP/lock.json")" >/dev/null 2>&1
# A copy of the coordinate skill's scripts without the helper, in the temp folder: the precheck
# must still run.
mkdir -p "$TMP/alt/skills"
cp -R "$HERE" "$TMP/alt/skills/coordinate"
rm -f "$TMP/alt/skills/coordinate/2026-12-12-stuck-workers.py"
bash "$TMP/alt/skills/coordinate/2026-12-06-precheck.sh" "$R" > "$TMP/p5.out" 2>"$TMP/p5.err"; rc=$?
check "precheck: without the helper it still runs, and says why on stderr" grep -q "Could not check for stuck workers" "$TMP/p5.err"

# ---------------------------------------------------------------- refusals
sw asked "$R" ctx_pre --reason sleepy >/dev/null 2>&1; rc=$?
check "asked: an unknown reason is refused (exit 2)" is "$rc" 2
sw ask "$R" ctx_nobody >/dev/null 2>&1; rc=$?
check "ask: a dispatch not in the state is refused (exit 1)" is "$rc" 1
sw stop "$R" 'ctx_x;rm' >/dev/null 2>&1; rc=$?
check "stop: a dispatch id with other characters is refused (exit 2)" is "$rc" 2
sw check "$R" --now yesterday >/dev/null 2>&1; rc=$?
check "check: a --now that is not a UTC time is refused (exit 2)" is "$rc" 2
sw check '../escape' >/dev/null 2>&1; rc=$?
check "check: a run id that is a path is refused (exit 2)" is "$rc" 2
check "the helper only read Orca: worker-show, worker-read and the precheck's reads" sh -c '! grep -v -E "^orca (orchestration (worker-show --dispatch ctx_[a-z]+ --json --full|worker-read --dispatch ctx_[a-z]+ --source terminal --json|inbox .*|worker-stop --dispatch ctx_time --json)|account list --json|terminal read .*)$" "$1"' _ "$S/orca.log"

# ---------------------------------------------------------------- the skills' words for it
check "SKILL.md h: every round runs the stuck-workers check" grep -q '2026-12-12-stuck-workers.py check <run id>' "$SKILL"
check "SKILL.md h: points to the reference file" grep -q '2026-12-12-coordinate-stuck-workers.md' "$SKILL"
check "SKILL.md b: stopped without reporting goes to watch-workers step 7, then stalled" grep -q 'Worker stopped without reporting.*watch-workers.*step 7' "$SKILL"
check "reference: asks once, then stops with worker-stop" sh -c 'grep -q "stuck-workers.py ask <run id> <dispatch>" "$1" && grep -q "stuck-workers.py stop <run id> <dispatch>" "$1" && grep -q "orca orchestration worker-stop" "$1"' _ "$REF"
check "reference: the item through needs-you, kind failure, blocking" grep -q 'needs-you.py add --id <item.id>.*--kind failure.*--blocking' "$REF"
check "reference: the three settings and set-limits" sh -c 'grep -q max_task_hours "$1" && grep -q task_token_budget "$1" && grep -q idle_minutes "$1" && grep -q "round-state.py set-limits" "$1"' _ "$REF"
check "watch-workers 7: a second stop without reporting is stalled, and recorded with asked --reason continue" sh -c 'grep -q "asked <run id> <dispatch id> --reason continue" "$1" && grep -q "stalled" "$1"' _ "$WSKILL"
check "precheck header: names the stuck-worker reason" grep -q 'max_task_hours' "$PRECHECK"
check "nothing written to the real ~/.zeroe-agentic" sh -c '[ "$ZEROE_AGENTIC_DIR" = "$1" ]' _ "$TMP/zeroe"

echo
if [ "$fails" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$fails check(s) wrong."
exit 1
