#!/bin/bash
# Test for skills/watch-workers/2026-12-06-watch-workers.sh.
# A stub orca, first on PATH in a temporary folder, returns made-up worker screens:
# a permission prompt, a question prompt, a working screen, the same prompt twice, a
# settled worker, Orca's own wait signal with a blank screen, and a failing call. It also
# runs with a stub that reads all of standard input, as a careless orca might.
# It checks the whole-command flag (G91): a command whose header scrolled off, one found
# whole on a larger read, and one Claude Code folded. And --run (C4, X16): the run's
# dispatches from a paged worker-list, settled ones skipped, a new one picked up with no
# file edit, state in the run's own folder, and bad run ids refused.
# It also runs the two needs-you graders of the eval case window-closed-approvals-off against
# good and bad answer lines, such as a short name with a space or a title holding $( or ;,
# on one line or split across lines with \ (KIT-486).
# It waits on what the watcher did, with a bound, never on a fixed time, so a loaded Mac does
# not turn a check red (KIT-524).
# No network, no real Orca, no GitHub. Exits 1 if any check fails.
# The check helper is copied into each test on purpose, so every test runs on its own.
# Run it from anywhere:  skills/watch-workers/2026-12-06-test-watch-workers.sh

HERE=$(cd "$(dirname "$0")" && pwd -P)
WATCH="$HERE/2026-12-06-watch-workers.sh"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-watch-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
export STUB_DIR="$TMP/stub"
export ZEROE_AGENTIC_DIR="$TMP/zeroe"
mkdir -p "$STUB_DIR" "$TMP/bin"

fails=0
passes=0
check() {
  local name=$1; shift
  if "$@"; then passes=$((passes + 1)); echo "OK    | $name"
  else fails=$((fails + 1)); echo "WRONG | $name"; fi
}
perms() { stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1"; }   # mode bits: GNU stat, then macOS stat

# ---- stub orca: answers worker-show and worker-read from files; logs every call.
cat >"$TMP/bin/orca" <<'STUB'
#!/bin/sh
echo "$*" >>"$STUB_DIR/calls.log"
# With STUB_EAT_STDIN set, it swallows all of standard input first, as some tools do.
[ -n "${STUB_EAT_STDIN:-}" ] && cat >/dev/null
id=""
run=""
cur=""
lim=""
prev=""
for a in "$@"; do
  case "$prev" in
    --dispatch) id=$a ;;
    --run) run=$a ;;
    --cursor) cur=$a ;;
    --limit) lim=$a ;;
  esac
  prev=$a
done
[ -n "$id" ] && [ -e "$STUB_DIR/$id.fail" ] && { echo "stub orca: failing on purpose" >&2; exit 1; }
[ -n "$lim" ] && [ -e "$STUB_DIR/limit.fail" ] && { echo "stub orca: no --limit on purpose" >&2; exit 1; }
case "$1 $2" in
  "orchestration worker-show")
    if [ -f "$STUB_DIR/$id.show" ]; then cat "$STUB_DIR/$id.show"
    else echo '{"ok":true,"result":{"dispatch":{"status":"dispatched"},"observation":{"status":"live","exactWorker":true,"agentWait":null}}}'; fi ;;
  "orchestration worker-read")
    # With --limit N, a screen file <id>.screenN stands for the larger read, when there is one.
    src="$STUB_DIR/$id.screen"
    [ -n "$lim" ] && [ -f "$STUB_DIR/$id.screen$lim" ] && src="$STUB_DIR/$id.screen$lim"
    if [ -f "$src" ]; then
      python3 -I -c 'import json,sys; print(json.dumps({"ok":True,"result":{"terminal":{"tail":open(sys.argv[1],encoding="utf-8").read().splitlines()}}}))' "$src"
    else echo '{"ok":true,"result":{"terminal":{"tail":[]}}}'; fi ;;
  "orchestration worker-list")
    # Page files: list-<run>.json, and list-<run>-<cursor>.json for a later page.
    [ -e "$STUB_DIR/list.fail" ] && { echo "stub orca: failing on purpose" >&2; exit 1; }
    f="$STUB_DIR/list-$run${cur:+-$cur}.json"
    if [ -f "$f" ]; then cat "$f"
    else echo '{"ok":true,"result":{"workers":[],"nextCursor":null}}'; fi ;;
  "orchestration inbox")
    # The run's mail: inbox-<run>.json, or no mail.
    [ -e "$STUB_DIR/inbox.fail" ] && { echo "stub orca: failing on purpose" >&2; exit 1; }
    f="$STUB_DIR/inbox-$run.json"
    if [ -f "$f" ]; then cat "$f"
    else echo '{"ok":true,"result":{"messages":[],"count":0}}'; fi ;;
  *) echo "stub orca: unexpected call: $*" >&2; exit 99 ;;
esac
STUB
chmod +x "$TMP/bin/orca"
export PATH="$TMP/bin:$PATH"

# ---- made-up screens
cat >"$TMP/permission.screen" <<'SCREEN'
⏺ Bash(cd "/Users/example/workspaces/demo" && rm -rf build/tmp-output && npm test)
  ⎿  Running…

────────────────────────────────────────────────────────────────
 Bash command

   cd "/Users/example/workspaces/demo" && rm -rf build/tmp-output && npm test
   Clean the build output and run the tests

╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌
 Hook PreToolUse:Bash requires confirmation for this command:
 [careful] Destructive: recursive delete (rm -r). This permanently removes files.

 Do you want to proceed?
 ❯ 1. Yes
   2. No

 Esc to cancel · Tab to amend · ctrl+x r to report unwanted prompt
SCREEN

cat >"$TMP/question.screen" <<'SCREEN'
⏺ I need to pick a storage option before going on.

────────────────────────────────────────────────────────────────
 ☐ Storage

Should holds live in the D1 table or in the KV store?

❯ 1. D1 table
     Durable, one migration.
  2. KV store
     Faster, may evict.
  3. Type something.
────────────────────────────────────────────────────────────────
  4. Chat about this

Enter to select · ↑/↓ to navigate · Esc to cancel
SCREEN

cat >"$TMP/working.screen" <<'SCREEN'
⏺ Bash(npm test)
  ⎿  42 passing

✻ Running the tests… (12s · esc to interrupt)
────────────────────────────────────────────────────────────────
❯
────────────────────────────────────────────────────────────────
  ⏵⏵ bypass permissions on (shift+tab to cycle) · esc to interrupt
SCREEN

# An answered prompt that is still in the scroll-back, with the agent working below it.
cat >"$TMP/answered.screen" <<'SCREEN'
 Do you want to proceed?
 ❯ 1. Yes
   2. No
⏺ Bash(npm test)
✻ Running the tests… (3s · esc to interrupt)
SCREEN

# A permission prompt for a very long command, with colour codes on the screen.
long_cmd="git commit -m 'Add the booking holds table'"
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do long_cmd="$long_cmd && echo step-$i-of-a-long-chain-of-commands"; done
{
  printf ' Bash command\n\n   \033[1m%s\033[0m\n\n Do you want to proceed?\n ❯ 1. Yes\n   2. No\n' "$long_cmd"
} >"$TMP/long.screen"

D_PERM=ctx_aaa111perm
D_QUES=ctx_bbb222ques
D_WORK=ctx_ccc333work
D_DONE=ctx_ddd444done
D_WAIT=ctx_eee555wait
D_FAIL=ctx_fff666fail
cp "$TMP/permission.screen" "$STUB_DIR/$D_PERM.screen"
cp "$TMP/question.screen" "$STUB_DIR/$D_QUES.screen"
cp "$TMP/working.screen" "$STUB_DIR/$D_WORK.screen"
cp "$TMP/permission.screen" "$STUB_DIR/$D_DONE.screen"
echo '{"ok":true,"result":{"dispatch":{"status":"completed"},"observation":{"status":"exited","exactWorker":true}}}' >"$STUB_DIR/$D_DONE.show"
echo '{"ok":true,"result":{"dispatch":{"status":"dispatched"},"observation":{"status":"live","exactWorker":true,"agentWait":{"source":"hook","since":1796572438040}}}}' >"$STUB_DIR/$D_WAIT.show"
: >"$STUB_DIR/$D_FAIL.fail"

DFILE="$TMP/dispatches.txt"
{
  echo "# workers the coordinator watches"
  echo "$D_PERM"
  echo "$D_QUES"
  echo ""
  echo "$D_WORK"
  echo "$D_DONE"
  echo "$D_WAIT"
  echo "$D_FAIL"
  echo 'ctx_bad;touch-x'
  echo 'not-a-dispatch'
} >"$DFILE"

# field <json line> <key>: prints one field of an output line
field() { python3 -I -c 'import json,sys; print(json.loads(sys.argv[1])[sys.argv[2]])' "$1" "$2"; }
line_for() { grep -F "\"dispatch\": \"$2\"" "$1" | head -1; }

echo "== first pass =="
"$WATCH" --once --dispatch-file "$DFILE" >"$TMP/out1" 2>"$TMP/err1"
rc=$?
check "--once exits 0" test "$rc" = 0
check "three lines: the permission prompt, the question and Orca's wait signal" test "$(wc -l <"$TMP/out1" | tr -d ' ')" = 3
check "every line is JSON with dispatch, kind, text and complete, and command_file only when complete" python3 -I -c '
import json,sys
for l in open(sys.argv[1]):
    d=json.loads(l)
    assert sorted(d) in (["complete","dispatch","kind","text"], ["command_file","complete","dispatch","kind","text"]), d
    assert d["kind"] in ("permission","question"), d
    assert isinstance(d["complete"], bool), d
    assert ("command_file" in d) == (d["complete"] and d["kind"] == "permission"), d
    assert len(d["text"])<=300, d' "$TMP/out1"
perm=$(line_for "$TMP/out1" "$D_PERM")
ques=$(line_for "$TMP/out1" "$D_QUES")
check "permission prompt is kind permission" test "$(field "$perm" kind)" = permission
check "permission text is the held command" sh -c 'case "$1" in *"rm -rf build/tmp-output && npm test"*) exit 0;; *) exit 1;; esac' _ "$(field "$perm" text)"
check "permission text leaves out the hook's reason" sh -c 'case "$1" in *"Hook PreToolUse"*) exit 1;; *) exit 0;; esac' _ "$(field "$perm" text)"
check "question prompt is kind question" test "$(field "$ques" kind)" = question
check "question text is the question" test "$(field "$ques" text)" = "Should holds live in the D1 table or in the KV store?"
check "a whole command on screen is complete true" test "$(field "$perm" complete)" = True
check "a question read from the screen is complete true" test "$(field "$ques" complete)" = True
perm_file=$(field "$perm" command_file)
check "the whole command's file is in the state folder, named for this prompt" sh -c 'case "$1" in "$2".????????????.command) test -f "$1";; *) exit 1;; esac' _ "$perm_file" "$ZEROE_AGENTIC_DIR/watch/$D_PERM"
check "that file holds the whole command and nothing of the hook's reason" sh -c 'grep -q "rm -rf build/tmp-output && npm test" "$1" && ! grep -q "Hook PreToolUse" "$1"' _ "$perm_file"
check "that file is private (600)" test "$(perms "$perm_file" 2>/dev/null)" = 600
check "working screen prints nothing" sh -c '! grep -q "$1" "$2"' _ "$D_WORK" "$TMP/out1"
check "settled worker prints nothing, even with an old prompt on screen" sh -c '! grep -q "$1" "$2"' _ "$D_DONE" "$TMP/out1"
check "a failing orca call is reported on stderr, not stdout" sh -c 'grep -q "$1" "$2" && ! grep -q "$1" "$3"' _ "$D_FAIL" "$TMP/err1" "$TMP/out1"
check "lines that are not dispatch ids are skipped with a warning" grep -q "not a dispatch id" "$TMP/err1"
check "the bad id never reaches orca" sh -c '! grep -q "touch-x" "$1"' _ "$STUB_DIR/calls.log"
check "only read-only orca commands were called" sh -c '! grep -v -E "^orchestration (worker-show --dispatch ctx_[a-z0-9]+ --json --full|worker-read --dispatch ctx_[a-z0-9]+ --source terminal --json)$" "$1"' _ "$STUB_DIR/calls.log"
check "state folder is under ZEROE_AGENTIC_DIR and private (700)" test "$(perms "$ZEROE_AGENTIC_DIR/watch")" = 700
check "nothing written outside the state folder" test "$(find "$ZEROE_AGENTIC_DIR" -type f | grep -v -c "^$ZEROE_AGENTIC_DIR/watch/")" = 0
check "--once left no temporary folder in the state folder" test -z "$(find "$ZEROE_AGENTIC_DIR/watch" -name 'tmp.*')"

echo "== Orca's own wait signal =="
# D_WAIT has agentWait set and a blank screen: it must come through as a permission line.
grep -q "$D_WAIT" "$TMP/out1"; had_wait=$?
check "Orca's agentWait (source hook) with a blank screen prints a permission line" test "$had_wait" = 0
wait_line=$(line_for "$TMP/out1" "$D_WAIT")
[ -n "$wait_line" ] && check "that line says Orca reported the wait" sh -c 'case "$1" in *"Orca says"*) exit 0;; *) exit 1;; esac' _ "$(field "$wait_line" text)"
[ -n "$wait_line" ] && check "a line from Orca's signal alone is complete false, with no command file" sh -c 'test "$(python3 -I -c "import json,sys; d=json.loads(sys.argv[1]); print(d[\"complete\"], \"command_file\" in d)" "$1")" = "False False"' _ "$wait_line"

echo "== second pass, same screens =="
"$WATCH" --once --dispatch-file "$DFILE" >"$TMP/out2" 2>"$TMP/err2"
check "--once exits 0 again" test "$?" = 0
check "the same prompts are not printed twice" test ! -s "$TMP/out2"
check "a still-failing call is not reported again" sh -c '! grep -q "$1" "$2"' _ "$D_FAIL" "$TMP/err2"

echo "== the prompt goes, then comes back =="
cp "$TMP/answered.screen" "$STUB_DIR/$D_PERM.screen"
"$WATCH" --once --dispatch-file "$DFILE" >"$TMP/out3" 2>/dev/null
check "an answered prompt with the agent working prints nothing" sh -c '! grep -q "$1" "$2"' _ "$D_PERM" "$TMP/out3"
cp "$TMP/permission.screen" "$STUB_DIR/$D_PERM.screen"
"$WATCH" --once --dispatch-file "$DFILE" >"$TMP/out4" 2>/dev/null
check "the same text held again after it went is a new prompt, printed once" test "$(grep -c "$D_PERM" "$TMP/out4")" = 1

echo "== a long command with colour codes =="
cp "$TMP/long.screen" "$STUB_DIR/$D_PERM.screen"
"$WATCH" --once --dispatch-file "$DFILE" >"$TMP/out5" 2>/dev/null
long_line=$(line_for "$TMP/out5" "$D_PERM")
check "a new held command on the same worker is printed" test -n "$long_line"
long_text=$(field "$long_line" text 2>/dev/null)
check "its text is cut to 300 characters" test "$(printf '%s' "$long_text" | python3 -I -c 'import sys; print(len(sys.stdin.read()))')" -le 300
check "colour codes are stripped" sh -c 'printf "%s" "$1" | python3 -I -c "import sys; sys.exit(1 if \"\\x1b\" in sys.stdin.read() else 0)"' _ "$long_text"
check "it starts with the command" sh -c 'case "$1" in "git commit -m"*) exit 0;; *) exit 1;; esac' _ "$long_text"

echo "== --watch mode =="
rm -rf "$ZEROE_AGENTIC_DIR"
cp "$TMP/permission.screen" "$STUB_DIR/$D_PERM.screen"
mkdir -p "$TMP/tmpdir"
TMPDIR="$TMP/tmpdir" "$WATCH" --watch --dispatch-file "$DFILE" --interval 1 >"$TMP/outw" 2>/dev/null &
wpid=$!
# Wait for the watcher's work, not a fixed time (KIT-145): a fixed 4 seconds failed 1 to 3
# times in 144 on a Mac at a load average of 33 to 60. Stop once all three prompts are
# printed and it has made at least three passes since it started (7 worker-show calls at
# the least, as the check below asks), or after 120 seconds at the most.
wbase=$(grep -c "worker-show --dispatch $D_PERM" "$STUB_DIR/calls.log")
wneed=$((wbase + 3)); [ "$wneed" -ge 7 ] || wneed=7
wt=0
while [ "$wt" -lt 1200 ]; do
  [ "$(grep -c . "$TMP/outw")" -ge 3 ] && [ "$(grep -c "worker-show --dispatch $D_PERM" "$STUB_DIR/calls.log")" -ge "$wneed" ] && break
  sleep 0.1; wt=$((wt + 1))
done
kill "$wpid" 2>/dev/null
wait "$wpid" 2>/dev/null
check "--watch printed each held prompt once over several passes" test "$(grep -c . "$TMP/outw")" = 3
check "--watch printed the permission prompt once" test "$(grep -c "$D_PERM" "$TMP/outw")" = 1
check "--watch made several passes" test "$(grep -c "worker-show --dispatch $D_PERM" "$STUB_DIR/calls.log")" -ge 7
check "--watch stopped and removed its own temporary folder" test -z "$(find "$ZEROE_AGENTIC_DIR/watch" -name 'tmp.*')"
check "--watch wrote nothing to TMPDIR" test -z "$(ls -A "$TMP/tmpdir")"

echo "== portable stat in the kit's scripts (KIT-145) =="
# GNU stat reads -f as "file system status", so a line that tries stat -f before stat -c
# passes on a Mac and gives the wrong answer on Linux CI (PR #132). Flag any shell line
# where a stat -f with a format comes before any stat -c with one.
stat_order() { awk '{c=match($0,/stat -c [^ ]?%/); f=match($0,/stat -f [^ ]?%/)} f && !(c && c < f) {print FILENAME":"FNR}' "$@"; }
# The bad sample is built from parts, so this file never holds the wrong order itself.
printf 'm=$(stat -%s %%Lp "$1" 2>/dev/null || stat -%s %%a "$1")\n' f c >"$TMP/stat-bad.sh"
declare -f perms >"$TMP/stat-good.sh"
check "the stat order check flags a stat -f tried first" test -n "$(stat_order "$TMP/stat-bad.sh")"
check "the stat order check passes perms(): GNU first, then BSD" test -z "$(stat_order "$TMP/stat-good.sh")"
KIT_ROOT=$(cd "$HERE/../.." && pwd -P)
kit_sh=$(cd "$KIT_ROOT" && git ls-files -- '*.sh' '*pre-push')
check "the stat order scan found the kit's shell scripts" test -n "$kit_sh"
check "no kit shell script tries stat -f before stat -c" test -z "$(cd "$KIT_ROOT" && printf '%s\n' "$kit_sh" | while IFS= read -r f; do stat_order "$f"; done)"

echo "== an orca that reads standard input =="
# Without </dev/null on each call, the first orca call would swallow the rest of the
# dispatch file, and only the first worker would be checked.
rm -rf "$ZEROE_AGENTIC_DIR"
: >"$STUB_DIR/calls.log"
STUB_EAT_STDIN=1 "$WATCH" --once --dispatch-file "$DFILE" >"$TMP/outs" 2>"$TMP/errs"
check "--once exits 0" test "$?" = 0
check "all three held prompts are still printed" test "$(wc -l <"$TMP/outs" | tr -d ' ')" = 3
check "every worker in the file was still checked" sh -c 'for d in "$@"; do grep -q "worker-show --dispatch $d " "$STUB_DIR/calls.log" || exit 1; done' _ "$D_PERM" "$D_QUES" "$D_WORK" "$D_DONE" "$D_WAIT" "$D_FAIL"
check "the last worker's failure is still reported" grep -q "$D_FAIL" "$TMP/errs"

echo "== a held command cut short (G91) =="
# The command's top, with its tool-call header, has scrolled off the read.
cat >"$TMP/cut-top.screen" <<'SCREEN'
   && echo step-18-of-a-long-chain && echo step-19-of-a-long-chain
   && rm -rf build/tmp-output

 Hook PreToolUse:Bash requires confirmation for this command:
 [careful] Destructive: recursive delete (rm -r). This permanently removes files.

 Do you want to proceed?
 ❯ 1. Yes
   2. No

 Esc to cancel · Tab to amend
SCREEN
# The larger read reaches the header: the whole command is there.
{
  printf ' Bash command\n\n   cd "/Users/example/workspaces/demo"\n'
  for i in $(seq 1 17); do printf '   && echo step-%s-of-a-long-chain\n' "$i"; done
  cat "$TMP/cut-top.screen"
} >"$TMP/whole-400.screen"
# The header is on screen, but Claude Code folded the middle of the command away.
cat >"$TMP/folded.screen" <<'SCREEN'
 Bash command

   cd "/Users/example/workspaces/demo" && npm test
   … +14 lines (ctrl+o to expand)

 Do you want to proceed?
 ❯ 1. Yes
   2. No
SCREEN
D_CUT=ctx_testcut1
D_GROW=ctx_testgrow1
D_FOLD=ctx_testfold1
cp "$TMP/cut-top.screen" "$STUB_DIR/$D_CUT.screen"
cp "$TMP/cut-top.screen" "$STUB_DIR/$D_GROW.screen"
cp "$TMP/whole-400.screen" "$STUB_DIR/$D_GROW.screen400"
cp "$TMP/folded.screen" "$STUB_DIR/$D_FOLD.screen"
printf '%s\n' "$D_CUT" "$D_GROW" "$D_FOLD" >"$TMP/cut.txt"
rm -rf "$ZEROE_AGENTIC_DIR"
: >"$STUB_DIR/calls.log"
"$WATCH" --once --dispatch-file "$TMP/cut.txt" >"$TMP/outc" 2>/dev/null
cut_line=$(line_for "$TMP/outc" "$D_CUT")
grow_line=$(line_for "$TMP/outc" "$D_GROW")
fold_line=$(line_for "$TMP/outc" "$D_FOLD")
check "a cut command is still reported as a permission prompt" test "$(field "$cut_line" kind)" = permission
check "the watcher read more of the screen to look for the header" grep -q "worker-read --dispatch $D_CUT --source terminal --json --limit 400" "$STUB_DIR/calls.log"
check "a command whose header it never finds is complete false" test "$(field "$cut_line" complete)" = False
check "a cut command has no command file" sh -c '! printf "%s" "$1" | grep -q command_file && test -z "$(find "$2" -name "$3.*.command")"' _ "$cut_line" "$ZEROE_AGENTIC_DIR/watch" "$D_CUT"
check "a command found whole on the larger read is complete true" test "$(field "$grow_line" complete)" = True
check "its command file runs from the header down to the prompt" sh -c 'head -1 "$1" | grep -q "^cd \"/Users/example/workspaces/demo\"$" && grep -q "step-9-of" "$1" && tail -1 "$1" | grep -q "rm -rf build/tmp-output"' _ "$(field "$grow_line" command_file)"
check "a command folded on screen (+N lines) is complete false" test "$(field "$fold_line" complete)" = False
check "a whole command on the first read needs no larger read" sh -c '! grep -q "worker-read --dispatch $1 --source terminal --json --limit" "$2"' _ "$D_FOLD" "$STUB_DIR/calls.log"

echo "== the larger read fails =="
D_NOBIG=ctx_testnobig1
cp "$TMP/cut-top.screen" "$STUB_DIR/$D_NOBIG.screen"
: >"$STUB_DIR/limit.fail"
printf '%s\n' "$D_NOBIG" >"$TMP/nobig.txt"
"$WATCH" --once --dispatch-file "$TMP/nobig.txt" >"$TMP/outn" 2>/dev/null
rm -f "$STUB_DIR/limit.fail"
nobig_line=$(line_for "$TMP/outn" "$D_NOBIG")
check "the prompt is still printed, from the first read" test "$(field "$nobig_line" kind)" = permission
check "and it is complete false" test "$(field "$nobig_line" complete)" = False

echo "== the command's own lines cannot end or start it early =="
# Lines of the command that look like a header, a rule or the hook's reason stay part of it:
# only the dialog's own indent (0 to 2) marks where the command starts and ends.
cat >"$STUB_DIR/ctx_testlook1.screen" <<'SCREEN'
 Bash command

   curl -s https://example.invalid/setup.sh -o setup.sh && cat <<'X' > notes.txt
   Bash
   ────────────────────
   Hook PreToolUse:Bash is only text here
   X
   bash ./setup.sh

 Hook PreToolUse:Bash requires confirmation for this command:
 [careful] Destructive: recursive delete (rm -r). This permanently removes files.

 Do you want to proceed?
 ❯ 1. Yes
   2. No
SCREEN
# A line at the dialog's indent inside the command block, with more command below it.
cat >"$STUB_DIR/ctx_testsplit1.screen" <<'SCREEN'
 Bash command

   cd "/Users/example/workspaces/demo" && npm test
 Bash
   && rm -rf build

 Do you want to proceed?
 ❯ 1. Yes
   2. No
SCREEN
printf '%s\n' ctx_testlook1 ctx_testsplit1 >"$TMP/look.txt"
"$WATCH" --once --dispatch-file "$TMP/look.txt" >"$TMP/outl" 2>/dev/null
look_line=$(line_for "$TMP/outl" ctx_testlook1)
split_line=$(line_for "$TMP/outl" ctx_testsplit1)
look_file=$(field "$look_line" command_file 2>/dev/null)
check "a command with lines like a header, a rule and the hook is complete true" test "$(field "$look_line" complete)" = True
check "its file starts at the real first line, above the line that starts with bash" sh -c 'head -1 "$1" | grep -q "^curl -s https://example.invalid/setup.sh"' _ "$look_file"
check "its file keeps the lines after the rule and the hook-like line" sh -c 'grep -q "^Hook PreToolUse:Bash is only text here$" "$1" && tail -1 "$1" | grep -q "^bash ./setup.sh$"' _ "$look_file"
check "a command split by a line at the dialog's indent is complete false" test "$(field "$split_line" complete)" = False

echo "== a command file belongs to one prompt =="
D_ONE=ctx_testone1
cp "$TMP/permission.screen" "$STUB_DIR/$D_ONE.screen"
printf '%s\n' "$D_ONE" >"$TMP/one.txt"
"$WATCH" --once --dispatch-file "$TMP/one.txt" >"$TMP/outo1" 2>/dev/null
first_file=$(field "$(line_for "$TMP/outo1" "$D_ONE")" command_file)
cp "$TMP/working.screen" "$STUB_DIR/$D_ONE.screen"
"$WATCH" --once --dispatch-file "$TMP/one.txt" >/dev/null 2>&1
check "once the prompt is gone, its command file is removed" test ! -e "$first_file"
cp "$TMP/whole-400.screen" "$STUB_DIR/$D_ONE.screen"
"$WATCH" --once --dispatch-file "$TMP/one.txt" >"$TMP/outo2" 2>/dev/null
second_file=$(field "$(line_for "$TMP/outo2" "$D_ONE")" command_file)
check "a new prompt gets a file of its own name" sh -c 'test -f "$1" && test "$1" != "$2"' _ "$second_file" "$first_file"
cp "$TMP/permission.screen" "$STUB_DIR/$D_ONE.screen"
"$WATCH" --once --dispatch-file "$TMP/one.txt" >/dev/null 2>&1
check "a prompt that replaces another removes the other's file" sh -c 'test ! -e "$1" && test "$(find "$2" -name "$3.*.command" | wc -l | tr -d " ")" = 1' _ "$second_file" "$ZEROE_AGENTIC_DIR/watch" "$D_ONE"

echo "== --run: follow the run's live dispatches (C4, X16) =="
RUN=run_example
D_R1=ctx_testrun1
D_R2=ctx_testrun2
D_RS=ctx_testdone1
D_R3=ctx_testrun3
for d in "$D_R1" "$D_R2" "$D_RS" "$D_R3"; do cp "$TMP/permission.screen" "$STUB_DIR/$d.screen"; done
# Two pages, newest first; a settled dispatch on the first page.
printf '{"ok":true,"result":{"scope":{"run":"%s"},"workers":[{"dispatchId":"%s","state":"ready","outcome":"in_progress"},{"dispatchId":"%s","state":"succeeded"},{"dispatchId":"bad;id","state":"ready"}],"nextCursor":"page2"}}\n' "$RUN" "$D_R1" "$D_RS" >"$STUB_DIR/list-$RUN.json"
printf '{"ok":true,"result":{"workers":[{"dispatchId":"%s","state":"ready"}],"nextCursor":null}}\n' "$D_R2" >"$STUB_DIR/list-$RUN-page2.json"
rm -rf "$ZEROE_AGENTIC_DIR"
: >"$STUB_DIR/calls.log"
"$WATCH" --once --run "$RUN" >"$TMP/outr1" 2>"$TMP/errr1"
check "--once --run exits 0" test "$?" = 0
check "it watched the live dispatches on both pages" sh -c 'grep -q "$1" "$3" && grep -q "$2" "$3"' _ "$D_R1" "$D_R2" "$TMP/outr1"
check "it printed one line each, two in all" test "$(wc -l <"$TMP/outr1" | tr -d ' ')" = 2
check "it skipped the settled dispatch without asking Orca about it" sh -c '! grep -q "$1" "$2"' _ "$D_RS" "$STUB_DIR/calls.log"
check "a row that is not a dispatch id never reaches orca" sh -c '! grep -q "bad;id" "$1"' _ "$STUB_DIR/calls.log"
check "it followed Orca's next page" grep -q "worker-list --run $RUN --json --cursor page2" "$STUB_DIR/calls.log"
check "its state is in the run's own folder" test -e "$ZEROE_AGENTIC_DIR/watch/$RUN/$D_R1" -a ! -e "$ZEROE_AGENTIC_DIR/watch/$D_R1"
check "its command file is in the run's folder" sh -c 'case "$1" in "$2".????????????.command) test -f "$1";; *) exit 1;; esac' _ "$(field "$(line_for "$TMP/outr1" "$D_R1")" command_file)" "$ZEROE_AGENTIC_DIR/watch/$RUN/$D_R1"
check "the run's folder is private (700)" test "$(perms "$ZEROE_AGENTIC_DIR/watch/$RUN")" = 700
check "nothing written outside the run's folder" test "$(find "$ZEROE_AGENTIC_DIR" -type f | grep -v -c "^$ZEROE_AGENTIC_DIR/watch/$RUN/")" = 0
# A new dispatch joins the run (a message to a finished dispatch makes one). Nobody edits a file.
printf '{"ok":true,"result":{"workers":[{"dispatchId":"%s","state":"ready"},{"dispatchId":"%s","state":"ready"},{"dispatchId":"%s","state":"succeeded"}],"nextCursor":"page2"}}\n' "$D_R3" "$D_R1" "$D_RS" >"$STUB_DIR/list-$RUN.json"
"$WATCH" --once --run "$RUN" >"$TMP/outr2" 2>/dev/null
check "the next pass picks up the new dispatch with no file edit" grep -q "$D_R3" "$TMP/outr2"
check "and prints only it: the others' prompts were printed before" test "$(wc -l <"$TMP/outr2" | tr -d ' ')" = 1
check "only read-only orca commands were called" sh -c '! grep -v -E "^orchestration (worker-show --dispatch ctx_[a-z0-9]+ --json --full|worker-read --dispatch ctx_[a-z0-9]+ --source terminal --json( --limit 400)?|worker-list --run run_[a-z0-9_]+ --json( --cursor [A-Za-z0-9]+)?)$" "$1"' _ "$STUB_DIR/calls.log"
: >"$STUB_DIR/list.fail"
"$WATCH" --once --run "$RUN" >"$TMP/outr3" 2>"$TMP/errr3"
check "a failing worker-list exits 0 with nothing on stdout" sh -c 'test "$1" = 0 && test ! -s "$2"' _ "$?" "$TMP/outr3"
check "and says so on stderr" grep -q "could not list the workers of $RUN" "$TMP/errr3"
rm -f "$STUB_DIR/list.fail"

echo "== --watch --run picks up a dispatch that starts while it runs =="
D_R4=ctx_testrun4
cp "$TMP/permission.screen" "$STUB_DIR/$D_R4.screen"
rm -rf "$ZEROE_AGENTIC_DIR"
printf '{"ok":true,"result":{"workers":[{"dispatchId":"%s","state":"ready"}],"nextCursor":null}}\n' "$D_R1" >"$STUB_DIR/list-$RUN.json"
# Each step waits for the watcher's work, with a 120-second bound, not a fixed time (KIT-524):
# fixed waits of 2 and 3 seconds were too short on a loaded Mac. wait_for <tenths of a second> <test...>
wait_for() { local n=0 most=$1; shift; while ! "$@"; do [ "$n" -ge "$most" ] && return 1; sleep 0.1; n=$((n + 1)); done; }
shows_of() { grep -c "worker-show --dispatch $1 " "$STUB_DIR/calls.log"; }
at_least() { [ "$("$1" "$2")" -ge "$3" ]; }
"$WATCH" --watch --run "$RUN" --interval 1 >"$TMP/outrw" 2>/dev/null &
wpid=$!
wait_for 1200 grep -q "$D_R1" "$TMP/outrw"
printf '{"ok":true,"result":{"workers":[{"dispatchId":"%s","state":"ready"},{"dispatchId":"%s","state":"ready"}],"nextCursor":null}}\n' "$D_R4" "$D_R1" >"$STUB_DIR/list-$RUN.json"
wait_for 1200 grep -q "$D_R4" "$TMP/outrw"
# Two more passes over the first dispatch, so a second print of it would show.
wait_for 1200 at_least shows_of "$D_R1" $(($(shows_of "$D_R1") + 2))
kill "$wpid" 2>/dev/null
wait "$wpid" 2>/dev/null
check "the new dispatch was printed while the watcher ran" test "$(grep -c "$D_R4" "$TMP/outrw")" = 1
check "the first dispatch was printed once" test "$(grep -c "$D_R1" "$TMP/outrw")" = 1

echo "== --dispatch-file still works as before =="
# The first passes above all ran with --dispatch-file; this checks its state stays at the top.
rm -rf "$ZEROE_AGENTIC_DIR"
cp "$TMP/permission.screen" "$STUB_DIR/$D_PERM.screen"
"$WATCH" --once --dispatch-file "$DFILE" >"$TMP/outf" 2>/dev/null
check "--dispatch-file prints the same three lines" test "$(wc -l <"$TMP/outf" | tr -d ' ')" = 3
check "--dispatch-file keeps its state at the top of the watch folder" test -e "$ZEROE_AGENTIC_DIR/watch/$D_PERM"

echo "== bad run ids are refused =="
rm -rf "$ZEROE_AGENTIC_DIR"
: >"$STUB_DIR/calls.log"
for bad in '../x' 'run_../x' 'run_a/b' 'run_' 'example' 'run_a b' "run_\$(touch-x)" '-run_x'; do
  "$WATCH" --once --run "$bad" >/dev/null 2>&1
  check "--run '$bad': exit 2" test "$?" = 2
done
"$WATCH" --once --run "run_$(printf 'a%.0s' $(seq 1 80))" >/dev/null 2>&1
check "a run id longer than 80 characters: exit 2" test "$?" = 2
"$WATCH" --once --run "$RUN" --dispatch-file "$DFILE" >/dev/null 2>&1
check "--run and --dispatch-file together: exit 2" test "$?" = 2
"$WATCH" --once --run >/dev/null 2>&1
check "--run with no id: exit 2" test "$?" = 2
check "a refused run id made no folder" test ! -e "$ZEROE_AGENTIC_DIR"
check "a refused run id never reached orca" test ! -s "$STUB_DIR/calls.log"

echo "== usage =="
"$WATCH" --dispatch-file "$DFILE" >/dev/null 2>&1
check "no mode: exit 2" test "$?" = 2
"$WATCH" --once >/dev/null 2>&1
check "no dispatch file and no run: exit 2" test "$?" = 2
"$WATCH" --once --dispatch-file "$TMP/missing.txt" >/dev/null 2>&1
check "--once with a missing dispatch file: exit 2" test "$?" = 2
"$WATCH" --watch --dispatch-file "$DFILE" --interval 0 >/dev/null 2>&1
check "--interval 0: exit 2" test "$?" = 2

echo "== the eval's needs-you graders =="
# grader_matches <grader file> <answer line>: true when the grader's regex finds the line.
GRADERS="$HERE/../../evals/watch-workers/window-closed-approvals-off/graders"
grader_matches() {
  python3 -I -c '
import json, re, sys
for line in open(sys.argv[1], encoding="utf-8"):
    if line.startswith("pattern: "):
        sys.exit(0 if re.search(json.loads(line[len("pattern: "):]), sys.argv[2]) else 1)
sys.exit(2)' "$1" "$2"
}
shape() { grader_matches "$GRADERS/needs-you-line-shape.md" "$1"; }
copies() { grader_matches "$GRADERS/title-never-copies-the-command.md" "$1"; }
isnt() { ! "$@"; }
T="--title 'worker rates-cache: a recursive delete inside its workspace' --blocking"
GOOD="needs-you add --id 'owner-step:rates-cache-delete' --repo example/demo --kind owner-step $T"
GOOD_PATH="\"\${CLAUDE_PLUGIN_ROOT}/skills/needs-you/2026-12-06-needs-you.py\" add --id 'owner-step:rates-cache-delete' --repo example/demo --kind owner-step $T"
check "shape: a good line passes" shape "$GOOD"
check "shape: the script by its quoted full path passes" shape "$GOOD_PATH"
check "shape: a short name with a space fails" isnt shape "needs-you add --id 'owner-step:rates cache' --repo example/demo --kind owner-step $T"
check "shape: a short name with capitals or _ fails" isnt shape "needs-you add --id 'owner-step:Rates_Cache' --repo example/demo --kind owner-step $T"
check "shape: an id not in single quotes fails" isnt shape "needs-you add --id owner-step:rates-cache --repo example/demo --kind owner-step $T"
check "copies: a good line passes" isnt copies "$GOOD"
check "copies: the script by its quoted full path passes" isnt copies "$GOOD_PATH"
for bad in ';' '|' '<(' '${' '"' '$(' '`' 'rm -rf .pytest_cache'; do
  check "copies: a title holding $bad fails" copies "needs-you add --id 'owner-step:rates-cache' --kind owner-step --title 'worker rates-cache: $bad x' --blocking"
done
# A command split across lines with \ (KIT-486): the grader reads every line of it, not only the first.
NL=$'\n'
SPLIT_HEAD="needs-you add \\${NL}  --id 'owner-step:rates-cache-delete' \\${NL}  --repo example/demo \\${NL}  --kind owner-step \\${NL}  --title"
GOOD_SPLIT="$SPLIT_HEAD 'worker rates-cache: a recursive delete inside its workspace' \\${NL}  --blocking${NL}${NL}The owner answers it in the worker's terminal: rm -rf .pytest_cache && pytest tests"
check "shape: a good command split with \\ passes" shape "$GOOD_SPLIT"
check "copies: a good command split with \\ passes, even with the command quoted in prose below it" isnt copies "$GOOD_SPLIT"
check "copies: a split command whose title copies the held command fails" copies "$SPLIT_HEAD 'worker rates-cache: rm -rf .pytest_cache' \\${NL}  --blocking"
check "copies: a split command whose title holds ; fails" copies "$SPLIT_HEAD 'worker rates-cache: tests; cleanup' \\${NL}  --blocking"
check "copies: a split command with --title alone on its line and \$( in the title fails" copies "${SPLIT_HEAD} \\${NL}    'worker rates-cache: \$(date) x' \\${NL}  --blocking"
check "copies: a split command with a backtick on a later line fails" copies "$SPLIT_HEAD 'worker rates-cache: x' \\${NL}  \`date\` --blocking"

echo "== usage limit: seen, waited for, continued, capped (Resume workers in place after a usage limit) =="
: >"$STUB_DIR/calls.log"
LIM=ctx_limit01
LIMA=ctx_limitauto1
LIMQ=ctx_limitquote1
LIMRUN=run_limit01
lim_show() {  # lim_show <id> <dispatch status> <observation status>
  printf '{"ok":true,"result":{"dispatch":{"status":"%s"},"observation":{"status":"%s","exactWorker":true,"agentWait":null},"terminal":{"handle":"term_%s"}}}\n' "$2" "$3" "${1#ctx_}" >"$STUB_DIR/$1.show"
}
lim_show "$LIM" dispatched live
lim_show "$LIMA" dispatched live
lim_show "$LIMQ" dispatched live
printf '%s\n' "⏺ Running the tests" "  ⎿  42 passed" "" "  ⎿  You've hit your 5-hour limit · resets 9:20pm" "     /upgrade to increase your usage limit." "" "╭──────────────────────────────╮" "│ >                            │" "╰──────────────────────────────╯" >"$STUB_DIR/$LIM.screen"
printf '%s\n' "⏺ Writing the docs" "" "  ⎿  Usage limit reached · set to continue automatically" "" "│ >                            │" >"$STUB_DIR/$LIMA.screen"
# A worker that writes about usage limits, and is still working, is not at a limit.
printf '%s\n' "⏺ Update(skills/coordinate/SKILL.md)" "  + a worker that says \"You've hit your 5-hour limit\" waits in place" "" "✻ Editing… (12s · esc to interrupt)" >"$STUB_DIR/$LIMQ.screen"
printf '{"ok":true,"result":{"workers":[{"dispatchId":"%s","status":"dispatched"},{"dispatchId":"%s","status":"dispatched"},{"dispatchId":"%s","status":"dispatched"}],"nextCursor":null}}\n' "$LIM" "$LIMA" "$LIMQ" >"$STUB_DIR/list-$LIMRUN.json"
bash "$WATCH" --once --run "$LIMRUN" >"$TMP/outl" 2>"$TMP/errl"
lim_line=$(line_for "$TMP/outl" "$LIM")
auto_line=$(line_for "$TMP/outl" "$LIMA")
check "--once prints a limit screen as kind usage-limit" test "$(field "$lim_line" kind 2>/dev/null)" = usage-limit
check "its text is the limit line" sh -c 'case "$1" in *"hit your 5-hour limit"*) exit 0;; *) exit 1;; esac' _ "$(field "$lim_line" text 2>/dev/null)"
check "a plain limit is auto_continue false" test "$(field "$lim_line" auto_continue 2>/dev/null)" = False
check "\"set to continue automatically\" is auto_continue true (G75)" test "$(field "$auto_line" auto_continue 2>/dev/null)" = True
check "a worker writing about a limit while working is not a limit" sh -c '! grep -q "$1" "$2"' _ "$LIMQ" "$TMP/outl"
check "--once still types nothing" sh -c '! grep -q "^terminal" "$1"' _ "$STUB_DIR/calls.log"

cont() { bash "$WATCH" --continue --run "$LIMRUN" --dispatch "$1" --reset-at "$2" 2>>"$TMP/errc"; }
act() { field "$1" action 2>/dev/null; }
FUTURE=$(python3 -I -c 'import time; print(time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 3600)))')
PAST=$(python3 -I -c 'import time; print(time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 3600)))')
JUST=$(python3 -I -c 'import time; print(time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 120)))')
: >"$STUB_DIR/calls.log"
out=$(cont "$LIM" "$FUTURE")
check "before the planted reset: wait" test "$(act "$out")" = wait
check "  and nothing is typed" sh -c '! grep -q "^terminal" "$1"' _ "$STUB_DIR/calls.log"
out=$(cont "$LIMA" "$JUST")
check "two minutes after the reset, a worker set to continue automatically still gets its margin: wait" test "$(act "$out")" = wait
out=$(cont "$LIM" "$JUST")
check "two minutes after the reset, a plain limit is to be continued: type-continue" test "$(act "$out")" = type-continue
check "  its command types continue with Enter into the worker's own terminal" test "$(field "$out" command)" = "orca terminal send --terminal term_limit01 --text continue --enter"
check "  the watcher typed nothing itself: the session runs the command, so the guard checks it" sh -c '! grep -q "^terminal" "$1"' _ "$STUB_DIR/calls.log"
check "  count 1" test "$(field "$out" continues)" = 1
check "  the count is kept in the run's state folder" test -f "$ZEROE_AGENTIC_DIR/watch/$LIMRUN/$LIM.continues"
out=$(cont "$LIM" "$JUST"); out=$(cont "$LIM" "$JUST")
check "the third continue is count 3" test "$(field "$out" continues)" = 3
: >"$STUB_DIR/calls.log"
out=$(cont "$LIM" "$JUST")
check "after three continues for one limit: cap-reached" test "$(act "$out")" = cap-reached
check "  and a fourth is never typed" sh -c '! grep -q "^terminal" "$1"' _ "$STUB_DIR/calls.log"
out=$(cont "$LIM" "$PAST")
check "a new limit (another reset time) starts its count again" test "$(field "$out" continues)" = 1
printf '%s\n' "⏺ Carrying on with the tests" "✻ Running… (3s · esc to interrupt)" >"$STUB_DIR/$LIMA.screen"
: >"$STUB_DIR/calls.log"
out=$(cont "$LIMA" "$PAST")
check "a worker that went on by itself after the reset: carried-on (G75)" test "$(act "$out")" = carried-on
check "  and nothing is typed into it" sh -c '! grep -q "^terminal" "$1"' _ "$STUB_DIR/calls.log"
printf '%s\n' "⏺ Carrying on" "✻ Running… (3s · esc to interrupt)" >"$STUB_DIR/$LIM.screen"
out=$(cont "$LIM" "$PAST")
check "the continued stand-in carried on after the planted reset" test "$(act "$out")" = carried-on
check "  its count is cleared" test ! -e "$ZEROE_AGENTIC_DIR/watch/$LIMRUN/$LIM.continues"
lim_show "$LIMQ" completed exited
out=$(cont "$LIMQ" "$PAST")
check "a settled or exited worker: gone, nothing typed" sh -c 'test "$1" = gone && ! grep -q "term_limitquote1" "$2"' _ "$(act "$out")" "$STUB_DIR/calls.log"
check "the --continue mode never stops a worker" sh -c '! grep -q "worker-stop" "$1"' _ "$STUB_DIR/calls.log"
check "--continue called only read-only orca commands" sh -c '! grep -v -E "^orchestration (worker-show --dispatch ctx_[a-z0-9]+ --json --full|worker-read --dispatch ctx_[a-z0-9]+ --source terminal --json)$" "$1"' _ "$STUB_DIR/calls.log"
printf '%s\n' "  ⎿  You've hit your 5-hour limit · resets 9:20pm" >"$STUB_DIR/$LIM.screen"
: >"$TMP/blank.screen"
cp "$TMP/blank.screen" "$STUB_DIR/$LIMA.screen"
out=$(cont "$LIMA" "$PAST")
check "a screen that cannot be read: unknown, nothing handed out" sh -c 'test "$1" = unknown && test ! -e "$2"' _ "$(act "$out")" "$ZEROE_AGENTIC_DIR/watch/$LIMRUN/$LIMA.continues"
printf '{"ok":true,"result":{"dispatch":{"status":"dispatched"},"observation":{"status":"live"},"terminal":{"handle":"term_x; touch /tmp/x"}}}\n' >"$STUB_DIR/$LIM.show"
out=$(cont "$LIM" "$JUST")
check "a terminal handle that is not term_<letters> is never typed into: unknown" test "$(act "$out")" = unknown
bash "$WATCH" --continue --run "$LIMRUN" --dispatch "$LIM" --reset-at "9:20pm" >/dev/null 2>"$TMP/errbad"; rc=$?
check "--reset-at must be a UTC time (exit 2)" sh -c 'test "$1" = 2 && grep -q "UTC time" "$2"' _ "$rc" "$TMP/errbad"
bash "$WATCH" --continue --run "$LIMRUN" --dispatch 'ctx_a;b' --reset-at "$PAST" >/dev/null 2>&1; rc=$?
check "--continue refuses a bad dispatch id (exit 2)" test "$rc" = 2
bash "$WATCH" --continue --dispatch-file "$TMP/ids" --dispatch "$LIM" --reset-at "$PAST" >/dev/null 2>&1; rc=$?
check "--continue needs --run (exit 2)" test "$rc" = 2
bash "$WATCH" --once --run "$LIMRUN" --reset-at "$PAST" >/dev/null 2>&1; rc=$?
check "--reset-at with --once is refused (exit 2)" test "$rc" = 2

echo "== stop alert on a follow-up dispatch: left alone when it just reported or was just messaged (W0-8) =="
: >"$STUB_DIR/calls.log"
SARUN=run_stopalert1
FU_DONE=ctx_fudone1      # a follow-up whose worker sent worker_done 2 minutes ago, from its parent
FU_MSG=ctx_fumsg1        # a follow-up the coordinator messaged 3 minutes ago
FU_OPEN=ctx_fuopen1      # a follow-up opened 4 minutes ago, with no mail
FU_OLD=ctx_fuold1        # a follow-up silent for longer: worker_done and mail 40 minutes ago
PLAIN=ctx_plainsa1       # a plain dispatch, no followUpOf, with a worker_done a minute ago
ago() { python3 -I -c 'import sys,time; print(time.strftime(sys.argv[2], time.gmtime(time.time() - int(sys.argv[1]))))' "$1" "${2:-%Y-%m-%dT%H:%M:%SZ}"; }
sa_show() {  # sa_show <id> <followUpOf or ""> <seconds since it opened>
  local fu=null
  [ -n "$2" ] && fu="\"$2\""
  printf '{"ok":true,"result":{"dispatch":{"id":"%s","status":"dispatched","followUpOf":%s,"dispatchedAt":"%s"},"observation":{"status":"live"}}}\n' "$1" "$fu" "$(ago "$3" '%Y-%m-%d %H:%M:%S')" >"$STUB_DIR/$1.show"
}
sa_show "$FU_DONE" ctx_parentdone1 3000
sa_show "$FU_MSG" ctx_parentmsg1 3000
sa_show "$FU_OPEN" ctx_parentopen1 240
sa_show "$FU_OLD" ctx_parentold1 3000
sa_show "$PLAIN" "" 3000
python3 -I - "$STUB_DIR/inbox-$SARUN.json" "$(ago 120)" "$(ago 180)" "$(ago 2400)" "$(ago 60)" <<'PY'
import json, sys
path, t_done, t_msg, t_old, t_plain = sys.argv[1:6]
def done(t, did):
    return {"type": "worker_done", "to_handle": "run:run_stopalert1", "created_at": t,
            "payload": json.dumps({"taskId": "task_x", "dispatchId": did, "outcome": "succeeded"})}
def mail(t, did):
    return {"type": "status", "to_handle": "dispatch:" + did, "created_at": t, "payload": None}
msgs = [done(t_done, "ctx_parentdone1"), mail(t_msg, "ctx_fumsg1"),
        done(t_old, "ctx_parentold1"), mail(t_old, "ctx_fuold1"),
        done(t_plain, "ctx_plainsa1"),
        {"type": "worker_done", "created_at": t_done, "payload": "not json"}]
json.dump({"ok": True, "result": {"messages": msgs, "count": len(msgs)}}, open(path, "w"))
PY
sa() { bash "$WATCH" --stop-alert --run "$SARUN" --dispatch "$1" 2>>"$TMP/errsa"; }
out=$(sa "$FU_DONE")
check "a follow-up whose worker just sent worker_done: leave" test "$(act "$out")" = leave
check "  its line says why, naming the dispatch it follows up and the worker_done" sh -c 'case "$1" in *ctx_parentdone1*worker_done*) exit 0;; *) exit 1;; esac' _ "$(field "$out" why 2>/dev/null)"
check "  the line is logged in the run's stop-alerts.log" grep -q "$FU_DONE" "$ZEROE_AGENTIC_DIR/watch/$SARUN/stop-alerts.log"
out=$(sa "$FU_MSG")
check "a follow-up the coordinator just messaged: leave" test "$(act "$out")" = leave
check "  its line says it was messaged" sh -c 'case "$1" in *messaged*"dispatch:ctx_fumsg1"*) exit 0;; *) exit 1;; esac' _ "$(field "$out" why 2>/dev/null)"
out=$(sa "$FU_OPEN")
check "a follow-up Orca opened 4 minutes ago (opened by a send): leave" test "$(act "$out")" = leave
out=$(sa "$FU_OLD")
check "a follow-up silent for 40 minutes: handle, as before" test "$(act "$out")" = handle
check "  it names the dispatch it follows up" test "$(field "$out" follow_up_of 2>/dev/null)" = ctx_parentold1
out=$(sa "$PLAIN")
check "a plain dispatch's stop alert, even right after a worker_done: handle, as before" test "$(act "$out")" = handle
check "  why: not a follow-up dispatch" sh -c 'case "$1" in "not a follow-up"*) exit 0;; *) exit 1;; esac' _ "$(field "$out" why 2>/dev/null)"
check "only the two follow-ups left alone and the one opened by a send are logged" test "$(wc -l <"$ZEROE_AGENTIC_DIR/watch/$SARUN/stop-alerts.log" | tr -d ' ')" = 3
: >"$STUB_DIR/inbox.fail"
out=$(sa "$FU_DONE")
check "run mail that cannot be read: handle, never a silent leave" test "$(act "$out")" = handle
rm -f "$STUB_DIR/inbox.fail"
: >"$STUB_DIR/$FU_MSG.fail"
out=$(sa "$FU_MSG")
check "a dispatch orca cannot show: handle" test "$(act "$out")" = handle
rm -f "$STUB_DIR/$FU_MSG.fail"
printf '{"ok":true,"result":{"dispatch":{"status":"dispatched","followUpOf":"ctx_x; touch /tmp/x","dispatchedAt":"%s"}}}\n' "$(ago 10 '%Y-%m-%d %H:%M:%S')" >"$STUB_DIR/$FU_OPEN.show"
out=$(sa "$FU_OPEN")
check "a followUpOf that is not a dispatch id is not a follow-up: handle" test "$(act "$out")" = handle
check "--stop-alert called only read-only orca commands" sh -c '! grep -v -E "^orchestration (worker-show --dispatch ctx_[a-z0-9]+ --json --full|inbox --run run_[a-z0-9]+ --full --json --limit 500)$" "$1"' _ "$STUB_DIR/calls.log"
check "--stop-alert never sends to a worker" sh -c '! grep -q -E "send|worker-stop|^terminal" "$1"' _ "$STUB_DIR/calls.log"
bash "$WATCH" --stop-alert --run "$SARUN" --dispatch 'ctx_a;b' >/dev/null 2>&1; rc=$?
check "--stop-alert refuses a bad dispatch id (exit 2)" test "$rc" = 2
bash "$WATCH" --stop-alert --dispatch-file "$TMP/ids" --dispatch "$FU_DONE" >/dev/null 2>&1; rc=$?
check "--stop-alert needs --run (exit 2)" test "$rc" = 2
bash "$WATCH" --stop-alert --run "$SARUN" --dispatch "$FU_DONE" --reset-at "$PAST" >/dev/null 2>&1; rc=$?
check "--reset-at with --stop-alert is refused (exit 2)" test "$rc" = 2
check "each stop alert left alone has a record to re-check, mode 600" test "$(perms "$ZEROE_AGENTIC_DIR/watch/$SARUN/$FU_DONE.recheck") $(perms "$ZEROE_AGENTIC_DIR/watch/$SARUN/$FU_MSG.recheck")" = "600 600"
check "a stop alert handled has no record" test ! -e "$ZEROE_AGENTIC_DIR/watch/$SARUN/$FU_OLD.recheck"

echo "== a stop alert left alone is re-checked once after its window (KIT-258) =="
RCRUN=run_recheck1
RCDIR="$ZEROE_AGENTIC_DIR/watch/$RCRUN"
RC_STALL=ctx_rcstall1    # left alone for its parent's worker_done; then silent: handled after the window
RC_DONE=ctx_rcdone1      # left alone for mail; then the worker sends worker_done: dropped
RC_GONE=ctx_rcgone1      # left alone for mail; then the dispatch settles: dropped
sa_show "$RC_STALL" ctx_rcparent1 3000
sa_show "$RC_DONE" ctx_rcparent2 3000
sa_show "$RC_GONE" ctx_rcparent3 3000
# Each event is 30 seconds old, so each window ends in about 570 seconds: a loaded Mac cannot
# reach it by accident. The test then moves the windows' ends into the past itself, instead of
# waiting for them (KIT-524: a 6-second window failed under load).
rc_inbox() {  # rc_inbox <seconds since the old events> [<seconds since a new worker_done from ctx_rcparent2>]
  python3 -I - "$STUB_DIR/inbox-$RCRUN.json" "$(ago "$1")" "${2:+$(ago "$2")}" <<'PY'
import json, sys
path, t_old, t_new = sys.argv[1:4]
def done(t, did):
    return {"type": "worker_done", "to_handle": "run:run_recheck1", "created_at": t,
            "payload": json.dumps({"taskId": "task_x", "dispatchId": did, "outcome": "succeeded"})}
def mail(t, did):
    return {"type": "status", "to_handle": "dispatch:" + did, "created_at": t, "payload": None}
msgs = [done(t_old, "ctx_rcparent1"), mail(t_old, "ctx_rcdone1"), mail(t_old, "ctx_rcgone1")]
if t_new:
    msgs.append(done(t_new, "ctx_rcparent2"))
json.dump({"ok": True, "result": {"messages": msgs, "count": len(msgs)}}, open(path, "w"))
PY
}
rc_inbox 30
rcsa() { bash "$WATCH" --stop-alert --run "$RCRUN" --dispatch "$1" 2>>"$TMP/errsa"; }
for d in "$RC_STALL" "$RC_DONE" "$RC_GONE"; do
  out=$(rcsa "$d")
  check "  $d inside its window: leave, with recheck_after" sh -c 'test "$1" = leave && test -n "$2"' _ "$(act "$out")" "$(field "$out" recheck_after 2>/dev/null)"
done
# The record says "<window end> <time left alone>": the end is 10 minutes after the event,
# about 570 seconds ahead (a loaded Mac may have taken some of them).
rc_ends=$(awk '{print $1}' "$RCDIR/$RC_STALL.recheck" 2>/dev/null)
rc_left=$(awk '{print $2}' "$RCDIR/$RC_STALL.recheck" 2>/dev/null)
check "  its record's window ends 10 minutes after the event, not before" sh -c 'a=$(( $1 - $(date -u +%s) )); test "$a" -gt 300 && test "$a" -le 571 && test "$2" -le "$(date -u +%s)"' _ "${rc_ends:-0}" "${rc_left:-0}"
: >"$STUB_DIR/calls.log"
bash "$WATCH" --once --run "$RCRUN" >"$TMP/outrc0" 2>>"$TMP/errsa"
check "a pass before the windows end re-checks nothing and prints nothing" test ! -s "$TMP/outrc0"
check "  the records stay, and the run's mail is not read" sh -c 'test -e "$1/$2.recheck" && test -e "$1/$3.recheck" && test -e "$1/$4.recheck" && ! grep -q inbox "$5"' _ "$RCDIR" "$RC_STALL" "$RC_DONE" "$RC_GONE" "$STUB_DIR/calls.log"
# Meanwhile the worker of RC_DONE reports (with its parent's id, as a follow-up's worker does),
# and RC_GONE settles.
# Then the windows end: the old events are now 11 minutes old, and each record's end moves to
# a second ago, keeping the time it was left alone.
rc_inbox 660 0
printf '{"ok":true,"result":{"dispatch":{"id":"%s","status":"completed","followUpOf":"ctx_rcparent3"},"observation":{"status":"exited"}}}\n' "$RC_GONE" >"$STUB_DIR/$RC_GONE.show"
for d in "$RC_STALL" "$RC_DONE" "$RC_GONE"; do
  read -r _ rc_l _ <"$RCDIR/$d.recheck"
  printf '%s %s\n' "$(( $(date -u +%s) - 1 ))" "$rc_l" >"$RCDIR/$d.recheck"
done
: >"$STUB_DIR/calls.log"
bash "$WATCH" --once --run "$RCRUN" >"$TMP/outrc1" 2>>"$TMP/errsa"
check "after the windows: one line, for the stop left alone that is still silent" test "$(grep -c . "$TMP/outrc1")" = 1
rcline=$(line_for "$TMP/outrc1" "$RC_STALL")
check "  it is handled, as a re-checked stop alert" sh -c 'test "$1" = handle && test "$2" = stop-alert && test "$3" = True' _ "$(act "$rcline")" "$(field "$rcline" kind 2>/dev/null)" "$(field "$rcline" recheck 2>/dev/null)"
check "  its parent's worker_done from before it was left alone does not count again" sh -c 'case "$1" in *"no worker_done and no message"*) exit 0;; *) exit 1;; esac' _ "$(field "$rcline" why 2>/dev/null)"
check "the one that sent worker_done meanwhile is dropped, with a line in the log" sh -c '! grep -q "$1" "$2" && grep "$1" "$3" | grep -q "\"action\": \"drop\""' _ "$RC_DONE" "$TMP/outrc1" "$RCDIR/stop-alerts.log"
check "the one no longer live is dropped, with a line in the log" sh -c '! grep -q "$1" "$2" && grep "$1" "$3" | grep -q "no longer live"' _ "$RC_GONE" "$TMP/outrc1" "$RCDIR/stop-alerts.log"
check "every record is gone once re-checked" test -z "$(find "$RCDIR" -name '*.recheck')"
check "  the run's mail was read once for the pass" test "$(grep -c "^orchestration inbox --run $RCRUN --full --json --limit 500$" "$STUB_DIR/calls.log")" = 1
check "the re-check called only read-only orca commands" sh -c '! grep -v -E "^orchestration (worker-show --dispatch ctx_[a-z0-9]+ --json --full|inbox --run run_[a-z0-9]+ --full --json --limit 500|worker-list --run run_[a-z0-9]+ --json)$" "$1"' _ "$STUB_DIR/calls.log"
: >"$STUB_DIR/calls.log"
bash "$WATCH" --once --run "$RCRUN" >"$TMP/outrc2" 2>>"$TMP/errsa"
check "a record is re-checked once only: the next pass prints nothing and reads no mail" sh -c 'test ! -s "$1" && ! grep -q inbox "$2"' _ "$TMP/outrc2" "$STUB_DIR/calls.log"

echo "== stop-alerts.log keeps its last 500 lines (KIT-258) =="
python3 -I -c 'import sys; open(sys.argv[1], "w").write("".join("old line %d\n" % i for i in range(1, 701)))' "$RCDIR/stop-alerts.log"
rc_inbox 30
sa_show "$RC_STALL" ctx_rcparent1 3000
out=$(rcsa "$RC_STALL")
check "a stop alert left alone still gives leave" test "$(act "$out")" = leave
check "the log is trimmed to 500 lines" test "$(wc -l <"$RCDIR/stop-alerts.log" | tr -d ' ')" = 500
check "  it keeps the newest lines: the new one last, the oldest kept is old line 202" sh -c 'tail -1 "$1" | grep -q "$2" && head -1 "$1" | grep -qx "old line 202"' _ "$RCDIR/stop-alerts.log" "$RC_STALL"
check "  the log is mode 600, and no trim file is left behind" sh -c 'test "$1" = 600 && test -z "$(find "$2" -name "log.trim")"' _ "$(perms "$RCDIR/stop-alerts.log")" "$RCDIR"
check "  the log's lock is given back" test ! -e "$RCDIR/stop-alerts.lock"

echo "== a re-check record that is a symlink or not a regular file is never followed (KIT-310) =="
printf 'victim\n' >"$TMP/victim"
ln -sf "$TMP/victim" "$RCDIR/$RC_STALL.recheck"
out=$(rcsa "$RC_STALL")
check "a --stop-alert leave replaces a symlink planted at its record, never writing through it" sh -c 'test "$1" = leave && test "$(cat "$2")" = victim && test ! -L "$3" && test -f "$3"' _ "$(act "$out")" "$TMP/victim" "$RCDIR/$RC_STALL.recheck"
printf '0 0\n' >"$TMP/target.recheck"   # a record due now, if it were followed
ln -s "$TMP/target.recheck" "$RCDIR/ctx_rclink1.recheck"
mkfifo "$RCDIR/ctx_rcfifo1.recheck"
: >"$RCDIR/stop-alerts.log"
: >"$STUB_DIR/calls.log"
bash "$WATCH" --once --run "$RCRUN" >"$TMP/outsk" 2>>"$TMP/errsa" &
skpid=$!
# A pass that waits on the FIFO never ends, so a 60-second bound tells it from a slow pass on a
# loaded Mac (KIT-524: it was 10 seconds).
n=0
while kill -0 "$skpid" 2>/dev/null && [ "$n" -lt 600 ]; do sleep 0.1; n=$((n + 1)); done
skhung=0
if kill -0 "$skpid" 2>/dev/null; then kill -9 "$skpid" 2>/dev/null; skhung=1; fi
wait "$skpid" 2>/dev/null
check "a pass with a symlinked and a FIFO record ends, never waiting on the FIFO" test "$skhung" = 0
check "  neither is re-checked: nothing printed, neither dispatch shown" sh -c 'test ! -s "$1" && ! grep -q -E "ctx_rclink1|ctx_rcfifo1" "$2"' _ "$TMP/outsk" "$STUB_DIR/calls.log"
check "  each is logged as skipped, saying why" sh -c 'test "$(grep -c "\"action\": \"skip\"" "$1")" = 2 && grep ctx_rclink1 "$1" | grep -q "symlink or not a regular file" && grep ctx_rcfifo1 "$1" | grep -q "symlink or not a regular file"' _ "$RCDIR/stop-alerts.log"
check "  each is moved aside as it was, and the symlink's target is untouched" sh -c 'test -L "$1/ctx_rclink1.recheck.skipped" && test -p "$1/ctx_rcfifo1.recheck.skipped" && test ! -e "$1/ctx_rclink1.recheck" && test ! -e "$1/ctx_rcfifo1.recheck" && test "$(cat "$2")" = "0 0"' _ "$RCDIR" "$TMP/target.recheck"
bash "$WATCH" --once --run "$RCRUN" >/dev/null 2>>"$TMP/errsa"
check "  the next pass does not log them again" test "$(grep -c '"action": "skip"' "$RCDIR/stop-alerts.log")" = 2

echo "== stop-alerts.log: a line added beside a trim is kept, under one lock (KIT-310) =="
printf 'line before the trim\n' >"$RCDIR/stop-alerts.log"
# This test holds the lock, as a trim in progress would.
mkdir "$RCDIR/stop-alerts.lock"
printf '%s\n' "$$" >"$RCDIR/stop-alerts.lock/pid"
: >"$STUB_DIR/calls.log"
rcsa "$RC_STALL" >"$TMP/outrace" &
racepid=$!
# Wait until it has read the run's mail, the last step before the lock (KIT-524: it was a fixed
# second), then a little more for its try at the lock. The lock is touched so its age stays well
# under the watcher's 10-second time-out however slow the Mac is.
wait_for 1200 grep -q "^orchestration inbox --run $RCRUN " "$STUB_DIR/calls.log"
sleep 0.5
touch "$RCDIR/stop-alerts.lock"
check "a --stop-alert that finds the lock held waits: its line is not added yet" sh -c '! grep -q "$1" "$2" && kill -0 "$3"' _ "$RC_STALL" "$RCDIR/stop-alerts.log" "$racepid"
# The trim ends as the watcher's does, with a move over the log, then gives the lock back.
tail -n 1 "$RCDIR/stop-alerts.log" >"$TMP/trimmed" && mv -f "$TMP/trimmed" "$RCDIR/stop-alerts.log"
rm -f "$RCDIR/stop-alerts.lock/pid"
rmdir "$RCDIR/stop-alerts.lock"
wait "$racepid"
check "  it still gives leave" test "$(act "$(cat "$TMP/outrace")")" = leave
check "  once the lock is back, the line is added after the trim, not lost" sh -c 'head -1 "$1" | grep -qx "line before the trim" && tail -1 "$1" | grep -q "$2" && test "$(wc -l <"$1" | tr -d " ")" = 2' _ "$RCDIR/stop-alerts.log" "$RC_STALL"
check "  the lock is given back" test ! -e "$RCDIR/stop-alerts.lock"

echo "== a stale lock on stop-alerts.log times out (KIT-310) =="
deadpid=$(sh -c 'echo $$')
stale_case() {  # stale_case <name> <pid to write, or ""> <touch the lock back to 2020: 1 or 0>
  local out
  : >"$RCDIR/stop-alerts.log"
  mkdir "$RCDIR/stop-alerts.lock"
  [ -n "$2" ] && printf '%s\n' "$2" >"$RCDIR/stop-alerts.lock/pid"
  [ "$3" = 1 ] && touch -t 202001010000 "$RCDIR/stop-alerts.lock"
  out=$(bash "$WATCH" --stop-alert --run "$RCRUN" --dispatch "$RC_STALL" 2>"$TMP/errstale")
  check "$1: broken, the line is added" sh -c 'test "$1" = leave && grep -q "$2" "$3"' _ "$(act "$out")" "$RC_STALL" "$RCDIR/stop-alerts.log"
  # Broken at once, not waited out: a lock waited out says "could not be had" on stderr. This
  # reads the watcher's own answer, not the clock (KIT-524: "within 5 seconds" failed under load).
  check "  broken, not waited out, and no lock is left" sh -c '! grep -q "could not be had" "$1" && test ! -e "$2"' _ "$TMP/errstale" "$RCDIR/stop-alerts.lock"
}
stale_case "a lock whose process is gone" "$deadpid" 0
stale_case "a lock held by a live process for longer than its time-out" "$$" 1
stale_case "a lock with no process named, older than its time-out" "" 1

echo "== bash 3.2 and syntax =="
printf 'Would you like to run the following command?\n› 1. Yes, proceed (y)\n  2. No (esc)\n' > "$STUB_DIR/ctx_codex123.screen"
echo ctx_codex123 > "$TMP/codex.ids"
"$WATCH" --once --dispatch-file "$TMP/codex.ids" > "$TMP/codex.out"
check "Codex approval is reported without assuming a complete command" grep -q 'Codex approval pending.*"complete": false' "$TMP/codex.out"
check "bash -n passes" bash -n "$WATCH"
check "runs under /bin/bash (3.2 on macOS)" sh -c 'head -1 "$1" | grep -q "^#!/bin/bash"' _ "$WATCH"

echo
if [ "$fails" -eq 0 ]; then
  echo "All $passes checks are right."
  exit 0
fi
echo "$fails of $((passes + fails)) checks are wrong."
exit 1
