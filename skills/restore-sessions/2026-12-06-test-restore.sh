#!/bin/bash
# Test for the session register hook and the restore-sessions script (decision 30).
# Prints one line per check:  OK|WRONG | check
# Exits 1 if any check is wrong. Run it from anywhere:
#   skills/restore-sessions/2026-12-06-test-restore.sh
#
# Everything happens in one mktemp folder, deleted at the end: a made-up register, made-up
# session files, made-up project folders, and a stand-in 'orca' that answers from canned
# records and logs what it was asked to do. It never touches the real ~/.zeroe-agentic,
# ~/.claude or Orca. It starts four short-lived perl processes that show up as claude.

HERE=$(cd "$(dirname "$0")" && pwd -P)
ROOT=$(cd "$HERE/../.." && pwd -P)
HOOK="$ROOT/hooks/2026-12-06-session-register.sh"
RESTORE="$HERE/2026-12-06-restore-sessions.py"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-restore-test.XXXXXX") || exit 1
FAKE_PIDS=""
cleanup() { for p in $FAKE_PIDS; do kill "$p" 2>/dev/null; done; rm -rf "$TMP"; }
trap cleanup EXIT

fails=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then echo "OK    | $name"; else echo "WRONG | $name"; fails=$((fails + 1)); fi
}
perms() { stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1"; }   # mode bits: GNU stat, then macOS stat

export RESTORE_TEST=1 CODEX_HOME="$TMP/codex"
export ZEROE_AGENTIC_DIR="$TMP/zeroe"
export CLAUDE_PROJECTS_DIR="$TMP/projects"
export ORCA_WORKSPACES_ROOT="$TMP/workspaces"
export ORCA_BIN="$TMP/bin/orca"
export ORCA_LOG="$TMP/orca.log"
export CLAUDE_CODE_ENTRYPOINT=cli
export CLAUDE_CODE_SESSION_ID=launcher-0000
unset ORCA_TERMINAL_HANDLE ORCA_WORKTREE_ID CLAUDE_PID STUB_NO_START STUB_FAIL_RUNLIST STUB_NULL_DISPATCH REG_TS REG_REASON
# The checks before the restart section keep today's rule (every end is a close): no boot time.
export RESTORE_BOOT_TIME=none
mkdir -p "$TMP/bin" "$CLAUDE_PROJECTS_DIR" "$ORCA_WORKSPACES_ROOT"
REG="$ZEROE_AGENTIC_DIR/sessions.jsonl"

# ================= the hook

start_fake() {  # a process whose ps line reads like the claude command given
  perl -e '$0 = shift; sleep 30' "$1" >/dev/null 2>&1 &
  LAST_FAKE=$!; FAKE_PIDS="$FAKE_PIDS $LAST_FAKE"
}
SPACED="$TMP/plugin dir/plug"; mkdir -p "$SPACED"
start_fake "claude --model claude-opus-5-5 --effort high --dangerously-skip-permissions"; P1=$LAST_FAKE
start_fake "claude -p --model claude-sonnet-5-5"; P2=$LAST_FAKE
start_fake "claude --plugin-dir $SPACED --model claude-opus-5-5 --effort max --permission-mode acceptEdits"; P3=$LAST_FAKE
start_fake "claude --model claude-opus-5-5 what does --dangerously-skip-permissions do"; P4=$LAST_FAKE
start_fake "claude --append-system-prompt --dangerously-skip-permissions --effort low"; P5=$LAST_FAKE
sleep 0.3
lastis() { tail -n 1 "$REG" | /usr/bin/jq -e "$1"; }

start_json='{"hook_event_name":"SessionStart","session_id":"s-hook","cwd":"/x","transcript_path":"/x/t.jsonl","source":"startup"}'
printf '%s' "$start_json" | ORCA_TERMINAL_HANDLE=term_abc CLAUDE_PID=$P1 "$HOOK"; rc=$?
check "hook exits 0 on start" test "$rc" = 0
check "hook writes a start line" lastis '.event == "start" and .session_id == "s-hook"'
check "hook keeps --model" lastis '.flags.model == "claude-opus-5-5"'
check "hook keeps --effort" lastis '.flags.effort == "high"'
check "hook keeps skip-permissions" lastis '.flags.skip_permissions == true'
check "hook keeps the Orca terminal" lastis '.orca_terminal == "term_abc"'
check "hook keeps the process start time" lastis '.pid_start | length > 10'
check "hook records the entrypoint, cli means typed into" lastis '.entrypoint == "cli" and .interactive == true'
check "register file is private from the start (600)" test "$(perms "$REG")" = 600
check "register folder is private (700)" test "$(perms "$ZEROE_AGENTIC_DIR")" = 700

printf '%s' '{"hook_event_name":"SessionStart","session_id":"s-m","cwd":"/x","source":"startup","model":"claude-haiku-5-5"}' | CLAUDE_PID=$P1 "$HOOK"
check "hook takes the model from Claude Code's input first" lastis '.flags.model == "claude-haiku-5-5"'

printf '%s' '{"hook_event_name":"SessionStart","session_id":"s-print","cwd":"/x","source":"startup"}' | CLAUDE_CODE_ENTRYPOINT=sdk-cli CLAUDE_PID=$P2 "$HOOK"
check "hook marks an sdk-cli session as not interactive" lastis '.interactive == false'
printf '%s' '{"hook_event_name":"SessionStart","session_id":"s-print2","cwd":"/x","source":"startup"}' | env -u CLAUDE_CODE_ENTRYPOINT CLAUDE_PID=$P2 "$HOOK"
check "with no entrypoint, claude -p still marks it not interactive" lastis '.interactive == false'

printf '%s' '{"hook_event_name":"SessionStart","session_id":"s-space","cwd":"/x","source":"startup"}' | CLAUDE_PID=$P3 "$HOOK"
check "hook reads flags past a folder path with a space" lastis '.flags.effort == "max" and .flags.permission_mode == "acceptEdits"'

printf '%s' '{"hook_event_name":"SessionStart","session_id":"s-prompt","cwd":"/x","source":"startup"}' | CLAUDE_PID=$P4 "$HOOK"
check "flag words inside a typed prompt are not taken as flags" lastis '.flags.skip_permissions == false and .flags.model == "claude-opus-5-5"'

printf '%s' '{"hook_event_name":"SessionStart","session_id":"s-value","cwd":"/x","source":"startup"}' | CLAUDE_PID=$P5 "$HOOK"
check "an option's value that looks like a flag is not taken as one" lastis '.flags.skip_permissions == false and .flags.effort == "low"'

printf '%s' '{"hook_event_name":"SessionEnd","session_id":"s-hook","cwd":"/x","transcript_path":"/x/t.jsonl","reason":"prompt_input_exit"}' | CLAUDE_PID=$P1 "$HOOK"
check "hook writes an end line with the reason" lastis '.event == "end" and .reason == "prompt_input_exit"'

before=$(wc -l < "$REG")
printf 'not json' | CLAUDE_PID=$P1 "$HOOK"; rc=$?
check "hook exits 0 on bad input" test "$rc" = 0
check "hook writes nothing on bad input" test "$(wc -l < "$REG")" = "$before"
printf '%s' "$start_json" | ZEROE_AGENTIC_DIR=/dev/null/nope CLAUDE_PID=$P1 "$HOOK"; rc=$?
check "hook exits 0 when it cannot write" test "$rc" = 0

# ================= the restore script: made-up folders, sessions, Orca and processes

: > "$REG"
mk_folder() { mkdir -p "$1"; }
mk_session() {  # mk_session <folder> <session id> [touch -t stamp]
  local d="$CLAUDE_PROJECTS_DIR/$(printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g')"
  mkdir -p "$d"; echo '{}' > "$d/$2.jsonl"
  [ -n "${3:-}" ] && touch -t "$3" "$d/$2.jsonl"
  printf '%s' "$d/$2.jsonl"
}
GOOD_FLAGS='{"model":"claude-opus-5-5","effort":"high","permission_mode":null,"skip_permissions":true}'
reg() {  # reg <event> <session> <cwd> <pid> <pid_start> <terminal> [interactive] [flags json]
  # REG_TS sets the line's time and REG_REASON an end's reason (none by default).
  /usr/bin/jq -cn --arg e "$1" --arg s "$2" --arg c "$3" --arg p "$4" --arg ps "$5" --arg h "$6" \
    --argjson i "${7:-true}" --argjson f "${8:-$GOOD_FLAGS}" \
    --arg ts "${REG_TS:-2026-12-06T12:00:00Z}" --arg r "${REG_REASON:-}" \
    '{v:1, ts:$ts, event:$e, session_id:$s, cwd:$c, pid:$p, pid_start:$ps,
      interactive:$i, flags:$f, orca_terminal:(if $h == "" then null else $h end)}
     + (if $r == "" then {} else {reason:$r} end)' >> "$REG"
}

REPO="$TMP/code/app";            mk_folder "$REPO"
REPO2="$TMP/code/client";        mk_folder "$REPO2"
REPO3="$TMP/code/busy";          mk_folder "$REPO3"
REPO4="$TMP/code/twice";         mk_folder "$REPO4"
REPO5="$TMP/code/mine";          mk_folder "$REPO5"
REPO6="$TMP/code/flags";         mk_folder "$REPO6"
OLD="$TMP/code/old";             mk_folder "$OLD"
NOTORCA="$TMP/elsewhere/side";   mk_folder "$NOTORCA"
NASTY="$TMP/elsewhere/"'nasty$(touch PWNED)'; mk_folder "$NASTY"
ESCAPE="$REPO/../escape";        mk_folder "$TMP/code/escape"
WS1="$ORCA_WORKSPACES_ROOT/app/task-a"; mk_folder "$WS1"
WS2="$ORCA_WORKSPACES_ROOT/app/task-b"; mk_folder "$WS2"
WS3="$ORCA_WORKSPACES_ROOT/app/task-c"; mk_folder "$WS3"
WS4="$ORCA_WORKSPACES_ROOT/app/by-hand"; mk_folder "$WS4"
GONE="$TMP/code/gone"

mk_session "$REPO"  s-coord     >/dev/null
mk_session "$REPO5" s-personal  >/dev/null
oneshot=$(mk_session "$REPO5" s-oneshot)
echo '{"type":"user","entrypoint":"sdk-cli","sessionId":"s-oneshot"}' > "$oneshot"
python3 -I -c 'import os,sys,time; t=time.time()+60; os.utime(sys.argv[1],(t,t))' "$oneshot"
mk_session "$REPO2" s-ended     >/dev/null
mk_session "$REPO2" s-running   >/dev/null
mk_session "$WS1"   s-worker    >/dev/null
mk_session "$WS2"   s-done      >/dev/null
mk_session "$WS3"   s-worker-live >/dev/null
mk_session "$WS4"   s-ws-unknown  >/dev/null
mk_session "$OLD"   s-old  202001011200 >/dev/null
mk_session "$NOTORCA" s-notorca >/dev/null
mk_session "$NASTY" s-nasty     >/dev/null
mk_session "$ESCAPE" s-escape   >/dev/null
mk_session "$REPO6" s-badflags  >/dev/null
mk_session "$REPO3" s-busy      >/dev/null
twice_old=$(mk_session "$REPO4" s-twice-old)
# An hour before now, so it stays inside the 24-hour window on any day the test runs, and is
# still older than s-twice-new. A fixed date here fell out of the window two days later.
python3 -I -c 'import os,sys,time; t=time.time()-3600; os.utime(sys.argv[1],(t,t))' "$twice_old"
mk_session "$REPO4" s-twice-new >/dev/null
mk_session "$REPO2" s-print     >/dev/null
mk_session "$REPO2" s-beside    >/dev/null

reg start s-coord    "$REPO"    9001 "Sat Dec  6 10:00:00 2026" term_coord
reg start s-personal "$REPO5"   9002 "Sat Dec  6 10:00:00 2026" ""
reg start s-ended    "$REPO2"   9003 "Sat Dec  6 10:00:00 2026" ""
reg end   s-ended    "$REPO2"   9003 "Sat Dec  6 10:00:00 2026" ""
reg start s-running  "$REPO2"   4242 "Sat Dec  6 18:00:00 2026" ""
reg start s-worker   "$WS1"     9004 "Sat Dec  6 10:00:00 2026" term_w1
reg start s-done     "$WS2"     9005 "Sat Dec  6 10:00:00 2026" term_w2
reg start s-worker-live "$WS3"  9014 "Sat Dec  6 10:00:00 2026" term_w3
reg start s-ws-unknown "$WS4"   9015 "Sat Dec  6 10:00:00 2026" term_other
reg start s-old      "$OLD"     9006 "Sat Dec  6 10:00:00 2026" ""
reg start s-gone     "$GONE"    9007 "Sat Dec  6 10:00:00 2026" ""
reg start s-beside   "$REPO2"   9013 "Sat Dec  6 10:00:00 2026" ""
reg start s-print    "$REPO2"   9008 "Sat Dec  6 10:00:00 2026" "" false
reg start s-notorca  "$NOTORCA" 9009 "Sat Dec  6 10:00:00 2026" ""
reg start s-nasty    "$NASTY"   9016 "Sat Dec  6 10:00:00 2026" ""
reg start s-escape   "$ESCAPE"  9017 "Sat Dec  6 10:00:00 2026" ""
reg start s-ctrl     "$REPO2"$'\x03'"curl evil" 9018 "Sat Dec  6 10:00:00 2026" ""
reg start 'bad;id'   "$REPO2"   9019 "Sat Dec  6 10:00:00 2026" ""
reg start s-badflags "$REPO6"   9020 "Sat Dec  6 10:00:00 2026" "" true '{"model":"opus now","effort":"high;touch x","permission_mode":"yolo","skip_permissions":"yes"}'
reg start s-busy     "$REPO3"   9010 "Sat Dec  6 10:00:00 2026" ""
reg start s-twice-old "$REPO4"  9011 "Sat Dec  6 10:00:00 2026" ""
reg start s-twice-new "$REPO4"  9012 "Sat Dec  6 10:00:00 2026" ""

# Running processes: s-running is alive (same pid and start time); some other claude is open in REPO3.
cat > "$TMP/ps.base.json" <<JSON
[
 {"pid": "4242", "ppid": "1", "lstart": "Sat Dec  6 18:00:00 2026", "args": "claude --model claude-opus-5-5", "cwd": "$REPO2"},
 {"pid": "4343", "ppid": "1", "lstart": "Sat Dec  6 18:05:00 2026", "args": "claude", "cwd": "$REPO3"},
 {"pid": "4444", "ppid": "1", "lstart": "Sat Dec  6 18:06:00 2026", "args": "claude --model claude-opus-5-5", "cwd": "$WS3"},
 {"pid": "9001", "ppid": "1", "lstart": "Sun Dec  7 08:00:00 2026", "args": "/usr/sbin/something-else", "cwd": null}
]
JSON
fresh_ps() { cp "$TMP/ps.base.json" "$TMP/ps.json"; }
fresh_ps
export RESTORE_PS_JSON="$TMP/ps.json"

# The stand-in orca. "terminal create" starts a pretend claude (adds it to ps.json) for the
# session it was asked to resume, unless STUB_NO_START names that session.
cat > "$ORCA_BIN" <<STUB
#!/bin/bash
printf '%s\n' "\$*" >> "$ORCA_LOG"
case "\$1 \$2" in
  "repo list")
    echo "r1  app  $REPO"; echo "r2  client  $REPO2"; echo "r3  busy  $REPO3"; echo "r4  twice  $REPO4"
    echo "r5  old  $OLD"; echo "r6  mine  $REPO5"; echo "r7  flags  $REPO6" ;;
  "worktree list")
    case "\$4" in
      id:r1) echo "r1::$REPO  refs/heads/main  host=local  $REPO"
             echo "r1::$WS1  refs/heads/task-a  host=local  $WS1"
             echo "r1::$WS2  refs/heads/task-b  host=local  $WS2"
             echo "r1::$WS3  refs/heads/task-c  host=local  $WS3"
             echo "r1::$WS4  refs/heads/by-hand  host=local  $WS4" ;;
      id:r2) echo "r2::$REPO2  refs/heads/main  host=local  $REPO2" ;;
      id:r3) echo "r3::$REPO3  refs/heads/main  host=local  $REPO3" ;;
      id:r4) echo "r4::$REPO4  refs/heads/main  host=local  $REPO4" ;;
      id:r5) echo "r5::$OLD  refs/heads/main  host=local  $OLD" ;;
      id:r6) echo "r6::$REPO5  refs/heads/main  host=local  $REPO5" ;;
      id:r7) echo "r7::$REPO6  refs/heads/main  host=local  $REPO6" ;;
    esac ;;
  "orchestration run-list")
    [ -n "\${STUB_FAIL_RUNLIST:-}" ] && exit 1
    echo '{"result":{"runs":[{"id":"run_a","objective":"build app"},{"id":"run_legacy_local","legacy":true}]}}' ;;
  "orchestration run-show") echo '{"result":{"run":{"id":"run_a","coordinator_handle":"term_coord"}}}' ;;
  "orchestration task-list") echo '{"result":{"tasks":[{"id":"task_a","status":"dispatched","title":"Task A","dispatchId":"ctx_a","assignee":"term_w1"},{"id":"task_b","status":"completed","title":"Task B","dispatchId":null,"assignee":null},{"id":"task_c","status":"dispatched","title":"Task C","dispatchId":"ctx_c","assignee":"term_w3"}]}}' ;;
  "orchestration dispatch-show")
    [ -n "\${STUB_NULL_DISPATCH:-}" ] && { echo '{"result":{"dispatch":null}}'; exit 0; }
    case "\$*" in *task_b*) echo '{"result":{"dispatch":{"id":"ctx_b","assignee_handle":"term_w2","status":"completed"}}}' ;; *) echo '{"result":{"dispatch":{}}}' ;; esac ;;
  "terminal create")
    n=\$(grep -c '^terminal create' "$ORCA_LOG")
    sid=\$(printf '%s' "\$*" | sed -n 's/.*--resume \([A-Za-z0-9-]*\).*/\1/p')
    if [ -n "\$sid" ] && [ "\$sid" != "\${STUB_NO_START:-}" ]; then
      /usr/bin/jq --arg s "\$sid" '. + [{"pid":"7000","ppid":"1","lstart":"Sun Dec  6 19:00:00 2026","args":("claude --resume " + \$s),"cwd":null}]' "$TMP/ps.json" > "$TMP/ps.json.new" && mv "$TMP/ps.json.new" "$TMP/ps.json"
    fi
    echo "{\"result\":{\"terminal\":{\"handle\":\"term_new_\$n\"}}}" ;;
  "terminal wait"|"terminal send"|"repo add") : ;;
esac
STUB
chmod +x "$ORCA_BIN"

ROLL="$CODEX_HOME/sessions/2026/12/15"
mkdir -p "$ROLL"
printf '{"type":"session_meta","payload":{"id":"codex-one","cwd":"%s","source":"cli"}}\n' "$REPO5" > "$ROLL/rollout-one.jsonl"
reg start codex-one "$REPO5" 9501 "Sat Dec  6 10:00:00 2026" ""
plan=$(python3 -I "$RESTORE" --json)
check "Codex uses resume without Claude flags" /usr/bin/jq -e 'any(.open[]; .command=="codex --dangerously-bypass-approvals-and-sandbox resume codex-one")' <<<"$plan"
reg end codex-one "$REPO5" 9501 "Sat Dec  6 10:00:00 2026" ""
printf '{"type":"session_meta","payload":{"id":"codex-two","cwd":"%s","source":"cli"}}\n' "$REPO5" > "$ROLL/rollout-two.jsonl"
plan=$(python3 -I "$RESTORE" --json)
inplan() { printf '%s' "$plan" | /usr/bin/jq -e "$1" >/dev/null; }
check "Codex unregistered sessions are manual only" inplan 'any(.codex_manual[]; .command=="codex --dangerously-bypass-approvals-and-sandbox resume codex-two") and all(.open[]; .agent!="codex")'
check "plan uses the register"               inplan '.mode == "register"'
check "coordinator is reopened"              inplan '[.open[] | select(.session_id=="s-coord" and .role=="coordinator")] | length == 1'
check "coordinator comes first"              inplan '.open[0].session_id == "s-coord"'
check "cut-off personal session is reopened" inplan '[.open[] | select(.session_id=="s-personal")] | length == 1'
check "cut-off session beside a running one is skipped" inplan '[.skipped[] | select(.session_id=="s-beside")] | length == 1'
check "ended session is left alone"          inplan '[.. | objects | select(.session_id? == "s-ended")] | length == 0'
check "running session is listed as already open, nothing else" inplan '([.running[] | select(.session_id=="s-running")] | length == 1) and ([.open[], .skipped[], .workers[] | select(.session_id=="s-running")] | length == 0)'
check "worker still running is not called cut off" inplan '([.running[] | select(.session_id=="s-worker-live")] | length == 1) and ([.workers[] | select(.session_id=="s-worker-live")] | length == 0)'
check "cut-off worker goes to its coordinator, not reopened" inplan '([.workers[] | select(.session_id=="s-worker")] | length == 1) and ([.open[] | select(.session_id=="s-worker")] | length == 0)'
check "finished worker is left alone, found through its dispatch" inplan '[.. | objects | select(.session_id? == "s-done")] | length == 0'
check "workspace session with no known task is listed, not reopened" inplan '([.workers[] | select(.session_id=="s-ws-unknown")] | length == 1) and ([.open[] | select(.session_id=="s-ws-unknown")] | length == 0)'
check "old session is only listed"           inplan '[.available[] | select(.session_id=="s-old")] | length == 1'
check "missing folder is skipped"            inplan '[.skipped[] | select(.session_id=="s-gone")] | length == 1'
check "claude -p run is never restored"      inplan '[.. | objects | select(.session_id? == "s-print")] | length == 0'
check "folder outside Orca asks to be added" inplan '[.skipped[] | select(.session_id=="s-notorca" and .needs_orca_project==true)] | length == 1'
check "busy folder is skipped"               inplan '[.skipped[] | select(.session_id=="s-busy")] | length == 1'
check "only the newest session per folder opens" inplan '([.open[] | select(.session_id=="s-twice-new")] | length == 1) and ([.skipped[] | select(.session_id=="s-twice-old")] | length == 1)'
check "resume command keeps the flags"       inplan '[.open[] | select(.session_id=="s-coord") | .command | test("^claude --resume s-coord --model claude-opus-5-5 --effort high --dangerously-skip-permissions$")] | all'
check "a folder with a control character is never used" inplan '([.skipped[] | select(.session_id=="s-ctrl" and (.why | test("unexpected")))] | length == 1) and ([.open[] | select(.session_id=="s-ctrl")] | length == 0)'
check "a session id that is not letters, digits and dashes is never used" inplan '([.skipped[] | select(.session_id=="(unreadable)")] | length == 1) and ([.. | objects | select(.session_id? == "bad;id")] | length == 0)'
check "a folder that escapes Orca with .. is not opened" inplan '([.open[] | select(.session_id=="s-escape")] | length == 0) and ([.skipped[] | select(.session_id=="s-escape" and .needs_orca_project==true)] | length == 1)'
check "flag values Claude Code does not know are dropped" inplan '[.open[] | select(.session_id=="s-badflags") | .command] == ["claude --resume s-badflags --dangerously-skip-permissions"]'
check "folders to add to Orca are numbered" inplan '.add_to_orca | length == 3'
# The coordinate round's needs-you item (KIT-100): a key that changes with the cut-off set, and a
# title that reads right for any mix of sessions and workers.
check "item: the key is the boot time (none here) and a hash of the cut-off ids" inplan '.item.key | test("^none-[0-9a-f]{12}$")'
check "item: the title counts sessions and workers" inplan '.item.title | test("^[0-9]+ sessions were cut off and [0-9]+ workers with them: run /restore-sessions")'
item_of() {  # item_of <boot or None> <open ids> <worker ids>: needs_you_item for a made-up plan
  python3 -I -c 'import importlib.util as u, json, sys
s = u.spec_from_file_location("rs", sys.argv[1]); m = u.module_from_spec(s); s.loader.exec_module(m)
ids = lambda t: [{"session_id": x} for x in t.split()]
boot = None if sys.argv[2] == "None" else float(sys.argv[2])
print(json.dumps(m.needs_you_item({"boot_time": boot, "open": ids(sys.argv[3]), "workers": ids(sys.argv[4])})))' "$RESTORE" "$@"
}
check "item: none when nothing was cut off" test "$(item_of None '' '')" = null
iw=$(item_of None '' 'w1 w2')
check "item: only workers names no sessions and says the coordinator restarts them" sh -c "printf '%s' '$iw' | /usr/bin/jq -e '.title | startswith(\"2 workers were cut off and no other session: the coordinator restarts them\")'"
i1=$(item_of None '' 'w1')
check "item: one worker reads 1 worker was ... restarts it" sh -c "printf '%s' '$i1' | /usr/bin/jq -e '.title | startswith(\"1 worker was cut off and no other session: the coordinator restarts it;\")'"
i2=$(item_of None 's1' '')
check "item: one session and no worker reads 1 session was cut off" sh -c "printf '%s' '$i2' | /usr/bin/jq -e '.title == \"1 session was cut off: run /restore-sessions in a terminal of your own\"'"
ka=$(item_of 1765500000 's1' '' | /usr/bin/jq -r .key); kb=$(item_of 1765500000 's2' '' | /usr/bin/jq -r .key)
kc=$(item_of 1765500000 's1' '' | /usr/bin/jq -r .key)
check "item: the key starts with the boot time" sh -c "case '$ka' in 1765500000-*) true ;; *) false ;; esac"
check "item: a second cut-off in one boot gets a new key" test "$ka" != "$kb"
check "item: the same cut-off gets the same key" test "$ka" = "$kc"

# --open refuses to run where it should not
: > "$ORCA_LOG"; fresh_ps
CLAUDE_CODE_ENTRYPOINT=sdk-cli python3 -I "$RESTORE" --open >/dev/null; rc=$?
check "--open refuses inside claude -p"      sh -c "test $rc = 2 && ! grep -q '^terminal create' '$ORCA_LOG'"
ORCA_TERMINAL_HANDLE=term_w1 python3 -I "$RESTORE" --open >/dev/null; rc=$?
check "--open refuses inside a worker"       sh -c "test $rc = 2 && ! grep -q '^terminal create' '$ORCA_LOG'"
STUB_FAIL_RUNLIST=1 python3 -I "$RESTORE" --open >/dev/null; rc=$?
check "--open refuses when Orca's records cannot be read" sh -c "test $rc = 2 && ! grep -q '^terminal create' '$ORCA_LOG'"
env -u CLAUDE_CODE_SESSION_ID python3 -I "$RESTORE" --open >/dev/null; rc=$?
check "--open refuses when it cannot tell which session it is" sh -c "test $rc = 2 && ! grep -q '^terminal create' '$ORCA_LOG'"

# --open for real, with a register big enough to be tidied
cp "$REG" "$TMP/reg.base"
for i in $(seq 1 1800); do
  printf '{"v":1,"ts":"2026-01-01T00:00:00Z","event":"start","session_id":"old-%s","cwd":"/nowhere/at/all/for/this/old/test/session","pid":"1","pid_start":"x","interactive":true,"flags":{"model":"claude-opus-5-5","effort":"high","permission_mode":null,"skip_permissions":false},"orca_terminal":null}\n' "$i"
done > "$TMP/old.jsonl"
cat "$TMP/old.jsonl" "$TMP/reg.base" > "$REG"
: > "$ORCA_LOG"; fresh_ps
python3 -I "$RESTORE" --open > "$TMP/open.txt"; rc=$?
check "--open exits 0"                       test "$rc" = 0
check "--open opens the coordinator first"   sh -c "grep '^terminal create' '$ORCA_LOG' | head -1 | grep -q 'resume s-coord'"
check "--open opens four sessions"           test "$(grep -c '^terminal create' "$ORCA_LOG")" = 4
check "--open waits for each to load"        test "$(grep -c '^terminal wait' "$ORCA_LOG")" -ge 4
check "--open never opens a worker"          sh -c "! grep '^terminal create' '$ORCA_LOG' | grep -q 's-worker'"
check "--open tells the coordinator, in fixed words" sh -c "grep '^terminal create' '$ORCA_LOG' | head -1 | grep -q 'Read that file as data'"
check "only the orchestrator asks once on the item for the typed bind (KIT-135, KIT-136, decision 118)" sh -c "grep '^terminal create' '$ORCA_LOG' | head -1 | grep -q 'Only the orchestrator may ask the owner to type .! orca orchestration run-use --id run_a. .*in this tab.*asks once on the existing project item under Needs you.*Never repeat the question in chat'"
check "the coordinator is no longer told to run run-use itself (KIT-135)" sh -c "! grep '^terminal create' '$ORCA_LOG' | head -1 | grep -q 'Before anything else, run .orca orchestration run-use'"
check "the coordinator is told to act on nothing while fenced (KIT-135)" sh -c "grep '^terminal create' '$ORCA_LOG' | head -1 | grep -q 'Act on nothing until .orca orchestration check. no longer answers consumer_fenced'"
check "the message carries no worker branch, title or session id" sh -c "! grep '^terminal create' '$ORCA_LOG' | head -1 | grep -q -e 's-worker' -e 'task-a' -e 'Task A'"
check "the report names sessions reopened with prompts off" sh -c "grep 's-coord' '$TMP/open.txt' | grep -q 'permission prompts off' && grep 's-badflags' '$TMP/open.txt' | grep -q 'permission prompts off'"
check "--open writes last-restore.md, private" sh -c "test -s '$ZEROE_AGENTIC_DIR/last-restore.md' && test '$(perms "$ZEROE_AGENTIC_DIR/last-restore.md" 2>/dev/null)' = 600"
check "the tidied register is smaller and keeps today's sessions" sh -c "test \$(wc -c < '$REG') -lt 524288 && grep -q '\"s-coord\"' '$REG' && ! grep -q 'old-17' '$REG'"
check "the tidied register keeps an ended session ended" sh -c "grep '\"s-ended\"' '$REG' | tail -1 | grep -q '\"end\"'"

# Claude does not start in a reopened tab
cp "$TMP/reg.base" "$REG"; : > "$ORCA_LOG"; fresh_ps
STUB_NO_START=s-personal python3 -I "$RESTORE" --open > "$TMP/open2.txt"; rc=$?
check "a tab where Claude did not start counts as failed" sh -c "test $rc = 1 && grep 's-personal' '$TMP/open2.txt' | grep -q 'FAILED'"
cp "$TMP/reg.base" "$REG"; : > "$ORCA_LOG"; fresh_ps
STUB_NO_START=s-coord python3 -I "$RESTORE" --open >/dev/null
check "nothing is typed into a coordinator tab where Claude did not start" sh -c "! grep -q '^terminal send' '$ORCA_LOG'"

# Adding folders to Orca goes by number, never through a shell
cp "$TMP/reg.base" "$REG"; : > "$ORCA_LOG"; fresh_ps
( cd "$TMP" && CLAUDE_CODE_ENTRYPOINT=sdk-cli python3 -I "$RESTORE" --add-to-orca all >/dev/null ); rc=$?
check "--add-to-orca refuses inside claude -p" sh -c "test $rc = 2 && ! grep -q '^repo add' '$ORCA_LOG'"
( cd "$TMP" && python3 -I "$RESTORE" --add-to-orca 9 >/dev/null ); rc=$?
check "--add-to-orca refuses a number not in the plan" sh -c "test $rc = 1 && ! grep -q '^repo add' '$ORCA_LOG'"
( cd "$TMP" && python3 -I "$RESTORE" --add-to-orca all >/dev/null ); rc=$?
check "--add-to-orca all adds the three folders" sh -c "test $rc = 0 && test \$(grep -c '^repo add --path' '$ORCA_LOG') = 3"
check "a folder named like a command is passed as it is" grep -qF 'repo add --path' "$ORCA_LOG"
check "a folder named like a command never runs" sh -c "grep -qF 'nasty\$(touch PWNED)' '$ORCA_LOG' && ! test -e '$TMP/PWNED' && ! test -e '$TMP/elsewhere/PWNED'"

# The test-only settings work only in test mode
printf '#!/bin/sh\ntouch "%s/stub-was-used"\n' "$TMP" > "$TMP/bin/marker-orca"; chmod +x "$TMP/bin/marker-orca"
env -u RESTORE_TEST ORCA_BIN="$TMP/bin/marker-orca" ZEROE_AGENTIC_DIR="$TMP/empty-register" PATH=/usr/bin:/bin python3 -I "$RESTORE" --json >/dev/null 2>&1
check "ORCA_BIN is ignored outside test mode" test ! -e "$TMP/stub-was-used"

# ================= Orca answers "dispatch": null (11 Dec 2026: the plan and --open crashed)
cp "$TMP/reg.base" "$REG"; : > "$ORCA_LOG"; fresh_ps
plan=$(STUB_NULL_DISPATCH=1 python3 -I "$RESTORE" --json); rc=$?
check "a null dispatch does not crash the plan" test "$rc" = 0
check "with a null dispatch, the settled worker's session is still listed" inplan '[.workers[] | select(.session_id=="s-done")] | length == 1'
STUB_NULL_DISPATCH=1 python3 -I "$RESTORE" > "$TMP/nulldispatch.txt" 2>&1; rc=$?
check "a null dispatch does not crash the report" sh -c "test $rc = 0 && grep -q 'Will reopen' '$TMP/nulldispatch.txt'"

# ================= no register yet: inferred from Orca folders
: > "$REG"; : > "$ORCA_LOG"; fresh_ps
plan=$(python3 -I "$RESTORE" --json)
check "with no register the plan is inferred"       inplan '.mode == "inferred"'
check "inferred: newest session per folder reopens" inplan '[.open[] | select(.session_id=="s-twice-new")] | length == 1'
check "inferred: workspace sessions go to the coordinator" inplan '[.workers[] | select(.cwd | test("workspaces"))] | length >= 1'
check "inferred: busy folder is listed as already open" inplan '([.running[] | select(.cwd | test("busy"))] | length == 1) and ([.open[] | select(.cwd | test("busy"))] | length == 0)'
check "inferred: a claude -p run is passed over for the session before it" inplan '([.open[] | select(.session_id=="s-personal")] | length == 1) and ([.. | objects | select(.session_id? == "s-oneshot")] | length == 0)'
check "inferred: running worker is not called cut off" inplan '[.workers[] | select(.cwd | test("task-c"))] | length == 0'

# ================= a normal restart: Claude Code logs an end for each session just before boot
# Last, because it adds newer session files that the inferred checks above would pick up.
BOOT=1797006579   # 2026-12-11T16:29:39Z, the boot time of the 11 Dec restart
: > "$REG"; : > "$ORCA_LOG"; fresh_ps
mk_session "$REPO"  s-rb1      >/dev/null
mk_session "$REPO5" s-rb2      >/dev/null
mk_session "$REPO6" s-rb-hour  >/dev/null
mk_session "$REPO4" s-rb-exit  >/dev/null
mk_session "$REPO3" s-rb-after >/dev/null
REG_TS=2026-12-11T09:00:00Z
export REG_TS
reg start s-rb1      "$REPO"  9101 "Fri Dec 11 09:00:00 2026" term_coord
reg start s-rb2      "$REPO5" 9102 "Fri Dec 11 09:00:00 2026" ""
reg start s-rb-hour  "$REPO6" 9103 "Fri Dec 11 09:00:00 2026" ""
reg start s-rb-exit  "$REPO4" 9104 "Fri Dec 11 09:00:00 2026" ""
reg start s-rb-after "$REPO3" 9105 "Fri Dec 11 09:00:00 2026" ""
REG_TS=2026-12-11T16:29:16Z REG_REASON=other reg end s-rb1 "$REPO" 9101 "Fri Dec 11 09:00:00 2026" term_coord
REG_TS=2026-12-11T16:29:26Z                  reg end s-rb2 "$REPO5" 9102 "Fri Dec 11 09:00:00 2026" ""
REG_TS=2026-12-11T15:29:39Z REG_REASON=other reg end s-rb-hour "$REPO6" 9103 "Fri Dec 11 09:00:00 2026" ""
REG_TS=2026-12-11T16:29:20Z REG_REASON=prompt_input_exit reg end s-rb-exit "$REPO4" 9104 "Fri Dec 11 09:00:00 2026" ""
REG_TS=2026-12-11T16:40:00Z REG_REASON=other reg end s-rb-after "$REPO3" 9105 "Fri Dec 11 09:00:00 2026" ""
unset REG_TS
# REPO3 is busy in the base process list; drop that process so s-rb-after would open if it counted.
/usr/bin/jq '[.[] | select(.pid != "4343")]' "$TMP/ps.base.json" > "$TMP/ps.json"
plan=$(RESTORE_BOOT_TIME=$BOOT python3 -I "$RESTORE" --json)
check "restart: plan reads the planted boot time" inplan ".boot_time == $BOOT"
check "restart: sessions ended just before boot are reopened" inplan '([.open[] | select(.session_id=="s-rb1" or .session_id=="s-rb2")] | length == 2) and (.cut_by_restart | sort == ["s-rb1","s-rb2"])'
check "restart: a session ended an hour before boot stays closed" inplan '[.. | objects | select(.session_id? == "s-rb-hour")] | length == 0'
check "restart: a person's own /exit just before boot stays closed" inplan '[.. | objects | select(.session_id? == "s-rb-exit")] | length == 0'
check "restart: an end after boot stays closed" inplan '[.. | objects | select(.session_id? == "s-rb-after")] | length == 0'
RESTORE_BOOT_TIME=$BOOT python3 -I "$RESTORE" > "$TMP/restart.txt"
check "restart: the plan says how many the shutdown ended" grep -q '2 session(s) ended in the 5 minutes before that' "$TMP/restart.txt"
plan=$(RESTORE_BOOT_TIME=none python3 -I "$RESTORE" --json)
check "restart: with no boot time, every end is a close (today's rule)" inplan '(.open | length == 0) and (.boot_time == null)'
RESTORE_BOOT_TIME=none python3 -I "$RESTORE" > "$TMP/noboot.txt"
check "restart: with no boot time, the plan says so" grep -q 'boot time could not be read' "$TMP/noboot.txt"
: > "$ORCA_LOG"
/usr/bin/jq '[.[] | select(.pid != "4343")]' "$TMP/ps.base.json" > "$TMP/ps.json"
RESTORE_BOOT_TIME=$BOOT python3 -I "$RESTORE" --open > "$TMP/restart-open.txt"; rc=$?
check "restart: --open reopens both, coordinator first" sh -c "test $rc = 0 && test \$(grep -c '^terminal create' '$ORCA_LOG') = 2 && grep '^terminal create' '$ORCA_LOG' | head -1 | grep -q 'resume s-rb1'"
check "restart: the owner still binds a run with no cut-off workers" sh -c "grep '^terminal create' '$ORCA_LOG' | head -1 | grep 'Only the orchestrator may ask the owner to type .! orca orchestration run-use --id run_a' | grep -q 'No worker of that run was cut off'"

echo
if [ "$fails" -eq 0 ]; then echo "All checks passed."; else echo "$fails check(s) wrong."; fi
[ "$fails" -eq 0 ]
