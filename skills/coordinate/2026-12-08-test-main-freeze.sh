#!/bin/bash
# Test for the merge freeze on a red main (G20): the state helper's main-status, freeze, unfreeze
# and fix-main, the frozen pull request status, and the precheck's reasons for them.
# Prints one line per check:  OK|WRONG | check.  Exits 1 if any check is wrong.
#
#   skills/coordinate/2026-12-08-test-main-freeze.sh
#
# Everything happens in one mktemp folder, deleted at the end: a made-up run state under a
# temporary ZEROE_AGENTIC_DIR, a small local git repo with an "origin/main", and stand-in gh and
# orca commands first on PATH that answer from canned files. No network, no real GitHub, no real
# Orca run. Runs on macOS and on ubuntu-latest.

HERE=$(cd "$(dirname "$0")" && pwd -P)
STATE_PY="$HERE/2026-12-06-round-state.py"
PRECHECK="$HERE/2026-12-06-precheck.sh"
RUN=run_freeze01
REPO=Example/demo-repo
PR=https://github.com/Example/demo-repo/pull/7
RUNURL=https://github.com/Example/demo-repo/actions/runs/4242
SHA_RED=1111111111111111111111111111111111111111
SHA_GREEN=2222222222222222222222222222222222222222

export GIT_AUTHOR_NAME=Example GIT_AUTHOR_EMAIL=example@example.invalid
export GIT_COMMITTER_NAME=Example GIT_COMMITTER_EMAIL=example@example.invalid
export GIT_CONFIG_NOSYSTEM=1

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-freeze-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
TMP=$(cd "$TMP" && pwd -P)
export ZEROE_AGENTIC_DIR="$TMP/state"
export STUB_DIR="$TMP/stub"
# An empty stand-in plugin root, so the precheck finds no watcher and no needs-you.
mkdir -p "$TMP/no-plugin" "$TMP/bin" "$STUB_DIR"
export CLAUDE_PLUGIN_ROOT="$TMP/no-plugin"

fails=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then echo "OK    | $name"; else echo "WRONG | $name"; fails=$((fails + 1)); fi
}
has() { grep -qF -- "$2" "$1"; }
hasnt() { ! grep -qF -- "$2" "$1"; }
is() { [ "$1" = "$2" ]; }
rs() { python3 -I "$STATE_PY" "$@"; }
precheck() { bash "$PRECHECK" "$RUN" > "$TMP/pre.out" 2> "$TMP/pre.err"; echo $?; }
runs() { printf '%s\n' "$1" > "$STUB_DIR/run-list.json"; }   # the canned answer of gh run list
run_json() {  # status conclusion sha
  printf '[{"databaseId":4242,"status":"%s","conclusion":"%s","headSha":"%s","url":"%s","workflowName":"Checks"}]' \
    "$1" "$2" "$3" "$RUNURL"
}

# ---------------------------------------------------------------- the stand-in commands
cat > "$TMP/bin/gh" <<'__GH__'
#!/bin/bash
# Stand-in gh: run list and run view from $STUB_DIR, pr view from pr.json; every call logged.
S="${STUB_DIR:?}"
printf 'gh %s\n' "$*" >> "$S/gh.log"
case "$1 $2" in
  "api --hostname")
    case "$4" in
      repos/Example/demo-repo/git/ref/heads/main) cat "$S/main-ref.json" ;;
      repos/Example/demo-repo/git/matching-refs/heads/prod) echo '[]' ;;
      *) exit 1 ;;
    esac ;;
  "run list")
    [ -f "$S/fail-run-list" ] && { echo "HTTP 502: Bad Gateway" >&2; exit 1; }
    cat "$S/run-list.json" ;;
  "run view")
    [ -f "$S/fail-run-view" ] && { echo "HTTP 404: Not Found" >&2; exit 1; }
    cat "$S/run-view.log" ;;
  "pr view")
    [ -f "$S/pr.json" ] || { echo "no pull requests found" >&2; exit 1; }
    cat "$S/pr.json" ;;
  "pr checks") echo "no checks reported on the branch" >&2; exit 1 ;;
  *) echo "stand-in gh: not handled: $*" >&2; exit 1 ;;
esac
__GH__
cat > "$TMP/bin/orca" <<'__ORCA__'
#!/bin/bash
# Stand-in orca: an empty mailbox.
case "$1 $2" in
  "orchestration inbox") echo '{"ok":true,"result":{"messages":[],"count":0}}' ;;
  *) echo "stand-in orca: not handled: $*" >&2; exit 1 ;;
esac
__ORCA__
# Stand-in memory_pressure (KIT-147): plenty of free memory, so ready's memory floor never holds.
printf '#!/bin/sh\necho "System-wide memory free percentage: 60%%"\n' > "$TMP/bin/memory_pressure"
chmod +x "$TMP/bin/gh" "$TMP/bin/orca" "$TMP/bin/memory_pressure"
export PATH="$TMP/bin:$PATH"

# A small repo whose origin/main holds the two test scripts the failed log names.
R="$TMP/repo"
mkdir -p "$R/skills/demo" "$R/hooks"
git -C "$TMP" init -q repo
printf 'echo demo\n' > "$R/skills/demo/2026-12-06-test-demo.sh"
printf 'echo guard\n' > "$R/hooks/2026-12-06-test-guard.sh"
git -C "$R" add -A && git -C "$R" commit -q -m "Add two test scripts"
git -C "$R" update-ref refs/remotes/origin/main HEAD

# ---------------------------------------------------------------- set up
for f in "$PRECHECK" "$0"; do check "bash -n $(basename "$f")" bash -n "$f"; done
check "python parses the state helper" python3 -I -c "import ast,sys; ast.parse(open(sys.argv[1]).read())" "$STATE_PY"
check "init makes the run" rs init "$RUN" --repo "$REPO" --repo-path "$R" --max-workers 1
SD="$ZEROE_AGENTIC_DIR/coordinator/$RUN"
check "init sets no freeze" bash -c "! python3 -I '$STATE_PY' get '$RUN' settings.freeze_merges"

# ---------------------------------------------------------------- no run, a run in progress, another conclusion
runs '[]'
rs main-status "$RUN" > "$TMP/ms.out" 2>&1; rc=$?
check "no run on main: main-status exits 0" is "$rc" 0
check "no run on main: unknown" has "$TMP/ms.out" '"main": "unknown"'
check "main-status prints one JSON line" is "$(wc -l < "$TMP/ms.out" | tr -d ' ')" 1
check "main-status asks for push runs on main, newest only" has "$STUB_DIR/gh.log" "run list -R $REPO --branch main --event push --limit 1 --json databaseId,status,conclusion,headSha,url,workflowName"
check "no checks_workflow setting: no --workflow filter" hasnt "$STUB_DIR/gh.log" "--workflow"
before=$(cat "$SD/state.json")
check "no run on main: precheck quiet (exit 1)" is "$(precheck)" 1
check "no run on main: state unchanged" is "$(cat "$SD/state.json")" "$before"

runs "$(run_json in_progress "" "$SHA_RED")"
rs main-status "$RUN" > "$TMP/ms.out" 2>&1
check "a run in progress: unknown" has "$TMP/ms.out" '"main": "unknown"'
check "a run in progress: says it is still running" has "$TMP/ms.out" "still running"
check "a run in progress: precheck quiet (exit 1)" is "$(precheck)" 1
check "a run in progress: state unchanged" is "$(cat "$SD/state.json")" "$before"

runs "$(run_json completed skipped "$SHA_RED")"
rs main-status "$RUN" > "$TMP/ms.out" 2>&1
check "a skipped run: unknown" has "$TMP/ms.out" '"main": "unknown"'
check "a skipped run: says which conclusion" has "$TMP/ms.out" "concluded 'skipped'"
check "a skipped run: precheck quiet (exit 1)" is "$(precheck)" 1

# A run that timed out or was cancelled is red: a hung test script ends the job at its time limit
# with no "TEST FAILED:" line, and that must still freeze merges.
for c in timed_out cancelled; do
  runs "$(run_json completed "$c" "$SHA_RED")"
  rs main-status "$RUN" > "$TMP/ms.out" 2>&1; rc=$?
  check "a $c run: main-status exits 0" is "$rc" 0
  check "a $c run: red" has "$TMP/ms.out" '"main": "red"'
  check "a $c run: gives the run id" has "$TMP/ms.out" '"run_id": 4242'
  check "a $c run: precheck wakes a round (exit 0)" is "$(precheck)" 0
  check "a $c run: precheck says main is red" has "$TMP/pre.out" "main is red ($RUNURL at 1111111)"
  check "a $c run: the precheck changes no state" is "$(cat "$SD/state.json")" "$before"
done

# ---------------------------------------------------------------- gh fails, or answers oddly
touch "$STUB_DIR/fail-run-list"
rs main-status "$RUN" > "$TMP/ms.out" 2>&1; rc=$?
check "gh fails: main-status exits 1" is "$rc" 1
check "gh fails: main-status says why" has "$TMP/ms.out" "HTTP 502"
check "gh fails: precheck gives no reason (exit 1)" is "$(precheck)" 1
check "gh fails: precheck says so on stderr" has "$TMP/pre.err" "Could not read main's checks"
check "gh fails: precheck prints nothing on stdout" is "$(cat "$TMP/pre.out")" ""
rm -f "$STUB_DIR/fail-run-list"
runs '[{"databaseId":4242,"status":"completed","conclusion":"failure","headSha":"abc","url":"https://evil.example/x","workflowName":"Checks"}]'
rs main-status "$RUN" > "$TMP/ms.out" 2>&1; rc=$?
check "a run with a foreign URL or short sha: refused (exit 1)" is "$rc" 1
check "a run with a foreign URL or short sha: precheck gives no reason" is "$(precheck)" 1

# ---------------------------------------------------------------- red, not frozen
runs "$(run_json completed failure "$SHA_RED")"
rs main-status "$RUN" > "$TMP/ms.out" 2>&1; rc=$?
check "red: main-status exits 0" is "$rc" 0
check "red: says red" has "$TMP/ms.out" '"main": "red"'
check "red: gives the run URL" has "$TMP/ms.out" "\"url\": \"$RUNURL\""
check "red: gives the head sha" has "$TMP/ms.out" "\"sha\": \"$SHA_RED\""
check "red: gives the run id" has "$TMP/ms.out" '"run_id": 4242'
check "red, not frozen: precheck wakes a round (exit 0)" is "$(precheck)" 0
check "red, not frozen: precheck says main is red" has "$TMP/pre.out" "main is red ($RUNURL at 1111111)"
check "the precheck changes no state" is "$(cat "$SD/state.json")" "$before"

rs freeze "$RUN" --by main-red --url "https://evil.example/x" --sha "$SHA_RED" >/dev/null 2>&1; rc=$?
check "freeze refuses a URL that is not this repo's run (exit 2)" is "$rc" 2
rs freeze "$RUN" --by main-red --url "$RUNURL" --sha abc >/dev/null 2>&1; rc=$?
check "freeze refuses a short sha (exit 2)" is "$rc" 2
rs freeze "$RUN" --by "Main Red" --url "$RUNURL" --sha "$SHA_RED" >/dev/null 2>&1; rc=$?
check "freeze refuses a --by that is not a short name (exit 2)" is "$rc" 2
check "the refused freezes changed nothing" is "$(cat "$SD/state.json")" "$before"
rs freeze "$RUN" --by main-red --url "$RUNURL" --sha "$SHA_RED" > "$TMP/fr.out" 2>&1; rc=$?
check "freeze --by main-red: exit 0" is "$rc" 0
check "freeze sets freeze_merges.by" is "$(rs get "$RUN" settings.freeze_merges.by)" main-red
check "freeze records the URL" is "$(rs get "$RUN" settings.freeze_merges.url)" "$RUNURL"
check "freeze records the sha" is "$(rs get "$RUN" settings.freeze_merges.sha)" "$SHA_RED"
check "freeze records since" bash -c "python3 -I '$STATE_PY' get '$RUN' settings.freeze_merges.since | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}T'"
rs freeze "$RUN" --by main-red --url "$RUNURL" --sha "$SHA_RED" > "$TMP/fr.out" 2>&1; rc=$?
check "freeze again by the same: exit 0, already frozen" is "$rc" 0
check "freeze again by the same: says so" has "$TMP/fr.out" "already frozen"
# KIT-147: freezes stack. A release freezing while main-red holds is added, and each lifts only its own.
rs freeze "$RUN" --by release --url "$RUNURL" --sha "$SHA_RED" > "$TMP/fr.out" 2>&1; rc=$?
check "freeze by another while frozen: stacked (exit 0)" is "$rc" 0
check "freeze by another while frozen: the main-red freeze stays first" is "$(rs get "$RUN" settings.freeze_merges.by)" main-red
check "freeze by another while frozen: release is held too" is "$(rs get "$RUN" settings.freeze_merges.also | python3 -I -c 'import json,sys; print(",".join(h["by"] for h in json.load(sys.stdin)))')" release
check "freeze by another while frozen: says both hold" has "$TMP/fr.out" "frozen by release too"
rs unfreeze "$RUN" --by release > "$TMP/uf.out" 2>&1; rc=$?
check "stacked: unfreeze --by release lifts only its own (exit 0)" is "$rc" 0
check "stacked: main-red still holds" is "$(rs get "$RUN" settings.freeze_merges.by)" main-red
check "stacked: no release left" bash -c "! python3 -I '$STATE_PY' get '$RUN' settings.freeze_merges.also"
check "stacked: says main-red still holds" has "$TMP/uf.out" "Merges stay frozen by main-red"

# ---------------------------------------------------------------- red and frozen
check "red and frozen: precheck quiet (exit 1)" is "$(precheck)" 1
check "red and frozen: no main reason" hasnt "$TMP/pre.out" "main is"

# ---------------------------------------------------------------- fix-main writes the queue file
printf 'checks\tRun every test script\t2026-12-08T10:00:00Z TEST FAILED: skills/demo/2026-12-06-test-demo.sh\n' > "$STUB_DIR/run-view.log"
printf 'checks\tRun every test script\t2026-12-08T10:00:01Z TEST FAILED: ./hooks/2026-12-06-test-guard.sh\n' >> "$STUB_DIR/run-view.log"
printf 'checks\tRun every test script\t2026-12-08T10:00:02Z TEST FAILED: skills/demo/2026-12-06-test-demo.sh\n' >> "$STUB_DIR/run-view.log"
printf 'checks\tRun every test script\t2026-12-08T10:00:03Z TEST FAILED: ../outside/test-x.sh\n' >> "$STUB_DIR/run-view.log"
printf 'checks\tRun every test script\t2026-12-08T10:00:04Z TEST FAILED: /etc/test-x.sh\n' >> "$STUB_DIR/run-view.log"
printf 'checks\tRun every test script\t2026-12-08T10:00:05Z TEST FAILED: skills/demo/notes.txt\n' >> "$STUB_DIR/run-view.log"
printf 'checks\tRun every test script\t2026-12-08T10:00:06Z TEST FAILED: hooks/2026-12-06-guard-hard-rules.sh\n' >> "$STUB_DIR/run-view.log"
Q="$SD/queue/000-fix-main.md"
rs fix-main "$RUN" --gh-run 4242 --url "$RUNURL" --sha "$SHA_RED" > "$TMP/fm.out" 2> "$TMP/fm.err"; rc=$?
check "fix-main: exit 0" is "$rc" 0
check "fix-main: says written" has "$TMP/fm.out" '"written": true'
check "fix-main: reads the failed log of that run" has "$STUB_DIR/gh.log" "run view 4242 -R $REPO --log-failed"
check "fix-main: the queue file is there" test -f "$Q"
check "fix-main: the queue file is private (600)" is "$(python3 -I -c 'import os,sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$Q")" 0o600
check "fix-main: title names the failed commit, with no URL" has "$Q" "title: Fix main: the checks failed at ${SHA_RED:0:7}"
check "fix-main: the title holds no '/'" sh -c "! grep '^title:' '$Q' | grep -q /"
check "fix-main: the body names the failed run" has "$Q" "($RUNURL, at ${SHA_RED:0:7})"
check "fix-main: files are the named scripts, once each, in order" has "$Q" "files: skills/demo/2026-12-06-test-demo.sh, hooks/2026-12-06-test-guard.sh"
check "fix-main: leaves out a path with .." hasnt "$Q" "outside"
check "fix-main: leaves out an absolute path" hasnt "$Q" "/etc/"
check "fix-main: leaves out a file that is not a test script" hasnt "$Q" "notes.txt"
check "fix-main: leaves out a script whose name is not a test's (the guard hook)" hasnt "$Q" "guard-hard-rules"
check "fix-main: leaves no temporary file in queue/" is "$(ls -A "$SD/queue" | grep -c '^\.')" 0
check "fix-main: says on stderr what it left out" has "$TMP/fm.err" "Left out a TEST FAILED path"
check "fix-main: tells the worker to read the log" has "$Q" "gh run view 4242 -R $REPO --log-failed"
check "fix-main: the check block runs each script" has "$Q" "bash skills/demo/2026-12-06-test-demo.sh"
check "fix-main: the check block runs the second script" has "$Q" "bash hooks/2026-12-06-test-guard.sh"
check "fix-main: Check it yourself section" has "$Q" "Check it yourself:"
check "fix-main: Finish section copied from the template" has "$Q" "5. Send \`worker_done\` with the pull request URL."
check "fix-main: Finish is the last section" is "$(tail -n 1 "$Q")" "If you stop for any reason before step 5, say why with orchestration \`ask\`."
check "fix-main: Files you may change lists the scripts" has "$Q" "- hooks/2026-12-06-test-guard.sh"
cp "$Q" "$TMP/q-first.md"
rs fix-main "$RUN" --gh-run 4242 --url "$RUNURL" --sha "$SHA_RED" > "$TMP/fm.out" 2>&1; rc=$?
check "fix-main again: exit 0" is "$rc" 0
check "fix-main again: already queued" has "$TMP/fm.out" "already queued"
check "fix-main again: the file is unchanged" cmp -s "$Q" "$TMP/q-first.md"

# ready starts it, and a frozen pull request's done worker does not hold the one slot.
rs record-worker "$RUN" --agent claude --dispatch ctx_a --task task_a --branch demo-a --worktree "$TMP/ws-a" --pr "$PR" >/dev/null 2>&1
rs set-worker "$RUN" ctx_a status=done >/dev/null 2>&1
rs set-pr "$RUN" "$PR" status=frozen > "$TMP/sp.out" 2>&1; rc=$?
check "set-pr accepts status=frozen" is "$rc" 0
check "the pull request is frozen" is "$(rs get "$RUN" "prs" | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["'"$PR"'"]["status"])')" frozen
rs ready "$RUN" --live 0 > "$TMP/ready.out" 2>&1
check "ready starts fix main: the frozen pull request's done worker holds no slot" python3 -I -c '
import json, os, sys
start = json.load(open(sys.argv[1]))["start"]
sys.exit(0 if [os.path.basename(t["queue_file"]) for t in start] == ["000-fix-main.md"] else 1)' "$TMP/ready.out"
check "ready reads the fix main files from origin/main" hasnt "$TMP/ready.out" "not in origin/main"

# freeze-check: the frozen pull request is held; the "fix main" pull request is let through.
PRFIX=https://github.com/Example/demo-repo/pull/8
rs freeze-check "$RUN" "$PR" > "$TMP/fc.out" 2>&1; rc=$?
check "freeze-check, main-red freeze: an ordinary pull request is held (exit 3)" is "$rc" 3
check "freeze-check says who froze merges" has "$TMP/fc.out" "frozen by main-red"
rs record-worker "$RUN" --agent claude --dispatch ctx_fix --task task_fix --branch fix-main --worktree "$TMP/ws-fix" --queue-file "$Q" --pr "$PRFIX" >/dev/null 2>&1
check "the fix main task starts: its queue file moves to started/" test -f "$SD/queue/started/000-fix-main.md"
rs freeze-check "$RUN" "$PRFIX" > "$TMP/fc.out" 2>&1; rc=$?
check "freeze-check, main-red freeze: the fix main pull request may merge (exit 0)" is "$rc" 0
rs record-worker "$RUN" --agent claude --dispatch ctx_fix2 --task task_fix2 --branch fix-main --worktree "$TMP/ws-fix" --pr "$PRFIX" --parent ctx_fix >/dev/null 2>&1
rs freeze-check "$RUN" "$PRFIX" >/dev/null 2>&1; rc=$?
check "freeze-check: a fix round of the fix main pull request may merge too (exit 0)" is "$rc" 0
rs freeze-check "$RUN" "https://github.com/Other/repo/pull/8" >/dev/null 2>&1; rc=$?
check "freeze-check refuses another repo's pull request (exit 2)" is "$rc" 2

printf 'checks\tRun every test script\t2026-12-08T10:00:00Z Error: something else broke\n' > "$STUB_DIR/run-view.log"
rs fix-main "$RUN" --gh-run 4242 --url "$RUNURL" --sha "$SHA_RED" > "$TMP/fm.out" 2>&1; rc=$?
check "fix-main, no TEST FAILED line: exit 3" is "$rc" 3
check "fix-main, no TEST FAILED line: no queue file" test ! -e "$Q"
check "fix-main, no TEST FAILED line: says why" has "$TMP/fm.out" "names no failing test script"
touch "$STUB_DIR/fail-run-view"
rs fix-main "$RUN" --gh-run 4242 --url "$RUNURL" --sha "$SHA_RED" > "$TMP/fm.out" 2>&1; rc=$?
check "fix-main, gh run view fails: exit 1" is "$rc" 1
check "fix-main, gh run view fails: no queue file" test ! -e "$Q"
rm -f "$STUB_DIR/fail-run-view"
rs fix-main "$RUN" --gh-run "4242; true" --url "$RUNURL" --sha "$SHA_RED" >/dev/null 2>&1; rc=$?
check "fix-main refuses a run id that is not a number (exit 2)" is "$rc" 2

# ---------------------------------------------------------------- a frozen pull request
rs parked "$RUN" > "$TMP/parked.out" 2>&1
check "parked lists a frozen pull request" has "$TMP/parked.out" "$PR"
check "parked gives its status as frozen" has "$TMP/parked.out" '"status": "frozen"'
check "parked gives its dispatch" has "$TMP/parked.out" '"dispatch": "ctx_a"'
: > "$STUB_DIR/gh.log"
check "frozen pull request while frozen: precheck quiet (exit 1)" is "$(precheck)" 1
check "frozen pull request while frozen: gh pr view not even asked" hasnt "$STUB_DIR/gh.log" "pr view"

# ---------------------------------------------------------------- green and frozen by main-red
runs "$(run_json completed success "$SHA_GREEN")"
rs main-status "$RUN" > "$TMP/ms.out" 2>&1
check "green: says green" has "$TMP/ms.out" '"main": "green"'
check "green, frozen by main-red: precheck wakes a round (exit 0)" is "$(precheck)" 0
check "green, frozen by main-red: precheck says lift it" has "$TMP/pre.out" "main is green again"
rs unfreeze "$RUN" --by release > "$TMP/uf.out" 2>&1; rc=$?
check "unfreeze by another than main-red: refused (exit 3)" is "$rc" 3
check "unfreeze by another: says who froze it" has "$TMP/uf.out" "frozen by main-red"
check "unfreeze by another: the freeze stays" is "$(rs get "$RUN" settings.freeze_merges.by)" main-red
rs unfreeze "$RUN" --by main-red > "$TMP/uf.out" 2>&1; rc=$?
check "unfreeze --by main-red: exit 0" is "$rc" 0
check "unfreeze --by main-red: freeze_merges is gone" bash -c "! python3 -I '$STATE_PY' get '$RUN' settings.freeze_merges"
rs unfreeze "$RUN" --by main-red > "$TMP/uf.out" 2>&1; rc=$?
check "unfreeze with no freeze: exit 0, nothing to lift" is "$rc" 0
check "green, no freeze, a frozen pull request: precheck wakes a round to merge it" is "$(precheck)" 0
check "the precheck names the frozen pull request" has "$TMP/pre.out" "$PR waits frozen"
check "green, no freeze: no main reason" hasnt "$TMP/pre.out" "main is"

# ---------------------------------------------------------------- green and frozen by another
rs set-pr "$RUN" "$PR" status=merged >/dev/null 2>&1
rs freeze "$RUN" --by release --url "$RUNURL" --sha "$SHA_GREEN" >/dev/null 2>&1
check "a freeze by release is set" is "$(rs get "$RUN" settings.freeze_merges.by)" release
rs freeze-check "$RUN" "$PRFIX" >/dev/null 2>&1; rc=$?
check "freeze-check, release freeze: even the fix main pull request is held (exit 3)" is "$rc" 3
check "green with a new merge: wake to compare releases even while further merges are frozen" is "$(precheck)" 0
check "the release comparison is the wake reason" has "$TMP/pre.out" "release comparison pending"
printf '{"object":{"sha":"%s"}}\n' "$SHA_GREEN" > "$STUB_DIR/main-ref.json"
check "a missing prod settles the pending comparison" rs release-pr "$RUN"
check "green, frozen by release: precheck quiet (exit 1)" is "$(precheck)" 1
rs unfreeze "$RUN" --by main-red > "$TMP/uf.out" 2>&1; rc=$?
check "green, frozen by release: unfreeze --by main-red refused (exit 3)" is "$rc" 3
check "green, frozen by release: unfreeze says so" has "$TMP/uf.out" "frozen by release, not main-red"
check "green, frozen by release: the freeze stays" is "$(rs get "$RUN" settings.freeze_merges.by)" release
runs "$(run_json completed failure "$SHA_RED")"
check "red, frozen by release only: precheck wakes a round for main-red (KIT-147, freezes stack)" is "$(precheck)" 0
check "red, frozen by release only: says main-red is missing" has "$TMP/pre.out" "not frozen by main-red"
rs unfreeze "$RUN" --by release >/dev/null 2>&1

# ---------------------------------------------------------------- the workflow filter
python3 -I - "$SD/state.json" <<'__PY__'
import json, sys
p = sys.argv[1]
st = json.load(open(p))
st["settings"]["checks_workflow"] = "Checks"
json.dump(st, open(p, "w"), indent=2)
__PY__
: > "$STUB_DIR/gh.log"
rs main-status "$RUN" > "$TMP/ms.out" 2>&1
check "checks_workflow set: gh lists only that workflow" has "$STUB_DIR/gh.log" "--workflow Checks"
python3 -I - "$SD/state.json" <<'__PY__'
import json, sys
p = sys.argv[1]
st = json.load(open(p))
st["settings"]["checks_workflow"] = "Checks; true"
json.dump(st, open(p, "w"), indent=2)
__PY__
rs main-status "$RUN" > "$TMP/ms.out" 2>&1; rc=$?
check "checks_workflow that is not a plain name: refused (exit 1)" is "$rc" 1

echo
if [ "$fails" -eq 0 ]; then echo "All checks passed."; else echo "$fails check(s) WRONG."; fi
[ "$fails" -eq 0 ]
