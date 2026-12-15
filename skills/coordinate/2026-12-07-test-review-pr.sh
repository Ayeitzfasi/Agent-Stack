#!/bin/bash
# Test for the review runner's waits, lock, reports, rounds and follow-ups (live loop, part 1):
# G50, G73, G77, G92, G93, G95, C5, C6 and the coordinator's gap 26.
# Prints one line per check:  OK|WRONG | check.  Exits 1 if any check is wrong.
#
#   skills/coordinate/2026-12-07-test-review-pr.sh
#
# It builds the made-up world of 2026-12-06-test-coordinate.sh (its --setup-only) in one mktemp
# folder, deleted at the end, and uses its own stand-in Codex runtime, which answers the
# one reviewer each prompt names. No network, no real Orca run, no real GitHub, no model call.

HERE=$(cd "$(dirname "$0")" && pwd -P)
ROOT=$(cd "$HERE/../.." && pwd -P)
REVIEW="$HERE/2026-12-06-review-pr.sh"
COORD_TEST="$HERE/2026-12-06-test-coordinate.sh"
REAL_JQ=$(command -v jq || echo /usr/bin/jq)

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-review-pr-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
TMP=$(cd "$TMP" && pwd -P)

fails=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then echo "OK    | $name"; else echo "WRONG | $name"; fails=$((fails + 1)); fi
}
has() { grep -qF -- "$2" "$1"; }
hasnt() { ! grep -qF -- "$2" "$1"; }
is() { [ "$1" = "$2" ]; }

check "bash -n review-pr" bash -n "$REVIEW"
check "bash -n this test" bash -n "$0"

# ================================================================ what the sandbox forbids
# The coordinator's trial merge runs this test inside the Codex sandbox (codex sandbox -P :workspace)
# with ZEROE_CHECK_SANDBOX=1. That sandbox may refuse ps (exit 126, "Operation not permitted"),
# so the held-lock cases skip only on that refusal. CI runs them.
# ps_refused <exit code of ps -p on a live pid> <its error output file> <value of ZEROE_CHECK_SANDBOX>:
# true only when the variable is 1, ps -p failed on a process that is alive, and the error says the
# system refused it (EPERM, "Operation not permitted"). A ps that fails any other way is not skipped.
ps_refused() {
  [ "$3" = 1 ] || return 1
  [ "$1" != 0 ] || return 1
  grep -Eq 'EPERM|Operation not permitted' "$2" 2>/dev/null
}
# Plant errors to cover the skip rule without using ps.
printf '%s\n' 'review-pr-test: line 2: /bin/ps: Operation not permitted' > "$TMP/plant-ps-eperm.err"
printf '%s\n' 'review-pr-test: line 2: ps: command not found' > "$TMP/plant-ps-missing.err"
check "sandbox: a planted refused ps is skipped when ZEROE_CHECK_SANDBOX=1" ps_refused 126 "$TMP/plant-ps-eperm.err" 1
check "sandbox: a planted refused ps is not skipped without ZEROE_CHECK_SANDBOX" bash -c "$(declare -f ps_refused); ! ps_refused 126 '$TMP/plant-ps-eperm.err' ''"
check "sandbox: a planted refused ps is not skipped when ZEROE_CHECK_SANDBOX is not 1" bash -c "$(declare -f ps_refused); ! ps_refused 126 '$TMP/plant-ps-eperm.err' 0"
check "sandbox: a different ps error is not skipped when ZEROE_CHECK_SANDBOX=1" bash -c "$(declare -f ps_refused); ! ps_refused 127 '$TMP/plant-ps-missing.err' 1"
check "sandbox: a ps that worked is not skipped when ZEROE_CHECK_SANDBOX=1" bash -c "$(declare -f ps_refused); ! ps_refused 0 '$TMP/plant-ps-eperm.err' 1"

# ================================================================ the world
W="$TMP/w"; mkdir "$W"
if ! bash "$COORD_TEST" --setup-only "$W" > "$TMP/setup.out" 2>&1; then
  echo "WRONG | could not build the test world: $(head -c 300 "$TMP/setup.out")"; exit 1
fi
# shellcheck disable=SC1091
. "$W/env.sh"
export GIT_CONFIG_NOSYSTEM=1 ZEROE_REVIEW_POLL=1
unset ZEROE_REVIEW_CHECKS_WAIT ZEROE_REVIEW_LOCK_WAIT

# The stand-in codex exec: answers the one reviewer its prompt names, between the prompt's markers.
# Each run's prompt is kept in $STUB_DIR/prompts/<n>-<reviewer>.md and its start and end go to
# $STUB_DIR/timeline. Planted faults, by file in $STUB_DIR:
#   empty-<r>    reviewer <r>'s report is empty
#   crash-<r>    codex exec exits 1 for reviewer <r>
#   block-<r>    one blocking finding, BLOCKED (1 blocking)
#   nocount-<r>  BLOCKED with no blocking finding
#   notes-<r>    a note, a follow-up and a plain line
#   sleep        seconds each run takes
#   limit-<r>    holds a count: while above 0, the run fails with the real limit text, exit 1, and
#                the count drops by one. With limit-ahead (seconds) there too, it also plants a
#                Codex session at 100% resetting that far ahead in account-list.json (G50).
#   hang-<r>     the next run goes quiet for 30 seconds (G73); the file is removed
#   mention-<r>  a passing report that talks about a usage limit
#   prefix-<r>   the markers name the reviewer with the plugin prefix, zeroe-agentic:<r>
#   badnonce-<r> the markers carry another run's value
#   double-<r>   the report comes twice, each between its own markers
# Each start line in the timeline ends with the time it started, in epoch seconds.
mkdir -p "$STUB_DIR/prompts"
export ZEROE_CODEX_RUNTIMES="$TMP/runtimes"
BIN="$ZEROE_CODEX_RUNTIMES/0.177.4/bin"
mkdir -p "$BIN" "$ZEROE_AGENTIC_DIR/codex-workers-home"
cat > "$BIN/codex" <<'__CODEX__'
#!/bin/bash
S=$(cat "${0%/*}/.stub-dir")
if [ "$1" = login ] && [ "$2" = status ]; then
  [ ! -e "$S/no-plan" ] || { echo 'API key configured' >&2; exit 0; }
  echo 'Logged in using ChatGPT' >&2; exit 0
fi
prompt=$(cat); final=""; prev=""
for a in "$@"; do [ "$prev" = --output-last-message ] && final=$a; prev=$a; done
# Each run's number is the line of its own pid, the last one if a pid came back: a count of the
# lines could give two reviewers running at once the same number.
echo "$$" >> "$S/codex.runs"; n=$(grep -n -x "$$" "$S/codex.runs" | tail -n 1 | cut -d: -f1)
r=$(printf '%s\n' "$prompt" | sed -n 's/^- Reviewer `\([^`]*\)`.*/\1/p' | head -n 1)
printf '%s' "$prompt" > "$S/prompts/$n-$r.md"
printf '%s\n' "${CODEX_HOME-unset}" > "$S/config-dir.$n"
printf '%s\n' "$*" > "$S/args.$n"
printf '%s\n' "$PWD" > "$S/cwd.$n"
env | sed 's/=.*//' > "$S/env.$n"
echo "start $n $r $(date +%s)" >> "$S/timeline"
if [ -f "$S/limit-$r" ] && [ "$(cat "$S/limit-$r")" -gt 0 ]; then
  echo $(( $(cat "$S/limit-$r") - 1 )) > "$S/limit-$r"
  if [ -f "$S/limit-ahead" ]; then
    at=$(( $(date +%s) + $(cat "$S/limit-ahead") )); echo "$at" > "$S/limit-reset-at"
    if [ -f "$S/limit-weekly" ]; then limited=weekly; other=session; else limited=session; other=weekly; fi
    printf '{"ok":true,"result":{"rateLimits":{"claude":{"session":{"usedPercent":10}},"codex":{"%s":{"usedPercent":100,"resetsAt":%s},"%s":{"usedPercent":40}}}}}\n' "$limited" "$at" "$other" > "$S/account-list.json"
  fi
  [ ! -f "$S/limit-unreadable" ] || touch "$S/fail-account"
  echo "end $n $r" >> "$S/timeline"
  echo "You have hit your usage limit" >&2
  exit 1
fi
if [ -f "$S/hang-$r" ]; then rm -f "$S/hang-$r"; exec sleep 30; fi
[ -f "$S/sleep" ] && sleep "$(cat "$S/sleep")"
nonce=$(printf '%s\n' "$prompt" | sed -n 's/^=== REPORT [A-Za-z0-9:_-]* \([0-9a-f]*\) ===$/\1/p' | head -n 1)
body="No findings in this made-up review."; v=PASS
[ -f "$S/block-$r" ] && { body="Blocking: greeting.txt line 1 copies an existing helper."; v="BLOCKED (1 blocking)"; }
[ -f "$S/nocount-$r" ] && { body="Nothing blocking, but I am unsure."; v="BLOCKED"; }
[ -f "$S/notes-$r" ] && body="**Note:** greeting.txt could share the farewell helper."$'\n'"- Follow-up: the README line is unchanged since round 1 and could be shorter."$'\n'"Some other line."
[ -f "$S/kinds-$r" ] && { body="Blocking: [copied-code] greeting.txt copies the farewell helper."$'\n'"- **Note:** [missing-test] no test reads greeting.txt."$'\n'"Note: [made-up] a kind not on the list."$'\n'"Blocking: none."; v="BLOCKED (1 blocking)"; }
[ -f "$S/mention-$r" ] && body="Note: the runner now waits when it has hit your 5-hour limit; usage limit reached is handled."
# contest-<r> holds WITHDRAWN or CONFIRMED: the answer to the contest the prompt names (KIT-222).
cid=$(printf '%s\n' "$prompt" | sed -n 's/.*(the id as the file gives it, such as \([^)]*\)).*/\1/p' | head -n 1)
if [ -f "$S/contest-$r" ] && [ -n "$cid" ]; then body="- **Contest $cid: $(cat "$S/contest-$r")** - the stand-in reviewer's reason."$'\n'"$body"; fi
report="$body"$'\n'"**$v**"
[ -f "$S/empty-$r" ] && report=""
echo "end $n $r" >> "$S/timeline"
[ -f "$S/crash-$r" ] && { echo "stand-in crash" >&2; exit 1; }
mn=$r; [ -f "$S/prefix-$r" ] && mn="zeroe-agentic:$r"
[ -f "$S/badnonce-$r" ] && nonce=0123456789abcdef
one="=== REPORT $mn $nonce ==="$'\n'"$report"$'\n'"=== END $mn $nonce ==="
[ -f "$S/double-$r" ] && one="$one"$'\n'"$one"
[ ! -f "$S/missing-$r" ] || { printf '%s\n' "$one"; exit 0; }
[ ! -f "$S/invalid-$r" ] || one="unsolicited output without a report"
printf '%s\n' "$one" > "$final"
__CODEX__
chmod +x "$BIN/codex"
printf '%s\n' "$STUB_DIR" > "$BIN/.stub-dir"
cat > "$W/bin/claude" <<'__NO_CLAUDE__'
#!/bin/bash
printf '%s\n' "unexpected Claude invocation" >> "${STUB_DIR:?}/claude-called"
exit 97
__NO_CLAUDE__
chmod +x "$W/bin/claude"
check "the fixture selects its own Codex runtime" is "$(python3 -I "$HERE/2026-12-08-usage.py" codex-paths | "$REAL_JQ" -r .binary)" "$BIN/codex"

RUN=run_stub01
GH=https://github.com/Example/demo-repo/pull
URL="$GH/14"
SD="$ZEROE_AGENTIC_DIR/coordinator/$RUN"
LOCK="$ZEROE_AGENTIC_DIR/review-$RUN-14.lock"
WS="$STUB_DIR/workspaces/add-greeting"
sha14=$("$REAL_JQ" -r .headRefOid "$STUB_DIR/pr-14.json")
checks() { printf '[{"name":"checks","state":"%s","bucket":"%s"}]\n' "$1" "$2" > "$STUB_DIR/pr-14.checks.json"; }
reset() {
  rm -f "$STUB_DIR"/empty-* "$STUB_DIR"/crash-* "$STUB_DIR"/block-* "$STUB_DIR"/nocount-* "$STUB_DIR"/notes-* "$STUB_DIR/sleep" \
        "$STUB_DIR"/limit-* "$STUB_DIR"/hang-* "$STUB_DIR"/mention-* "$STUB_DIR"/contest-* "$STUB_DIR/account-list.json" "$STUB_DIR/fail-account" \
        "$STUB_DIR"/kinds-* "$STUB_DIR"/prefix-* "$STUB_DIR"/badnonce-* "$STUB_DIR"/double-* "$STUB_DIR"/missing-* "$STUB_DIR"/invalid-*
  : > "$STUB_DIR/timeline"
}
runs() { if [ -f "$STUB_DIR/codex.runs" ]; then wc -l < "$STUB_DIR/codex.runs" | tr -d " "; else echo 0; fi; }
review() {  # $1 = name for the output files -> rc in $rc, folder in $RD
  "$REVIEW" "$RUN" "$URL" ctx_w2 > "$TMP/$1.out" 2> "$TMP/$1.err"; rc=$?
  RD=$(head -n 1 "$TMP/$1.out")
}
reset

# ================================================================ GitHub's checks (G77)
checks FAILURE fail
before=$(runs)
review failed
check "checks: a failed check exits 3" is "$rc" 3
check "checks: says the checks failed" has "$TMP/failed.err" "checks failed"
check "checks: names the failed check" has "$TMP/failed.err" "(checks)"
check "checks: a failed check starts no reviewer" is "$(runs)" "$before"
check "checks: a failed check makes no review folder" sh -c "! ls -d '$SD/reviews/pr-14-'* >/dev/null 2>&1"
check "checks: read with gh pr checks --json" has "$STUB_DIR/gh.log" "pr checks $URL --json name,state,bucket"

beside_ci() {  # beside_ci true|false: settings.review_beside_ci in the run's state (decision 103)
  python3 -I -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["settings"]["review_beside_ci"]=(sys.argv[2]=="true"); json.dump(s, open(p,"w"))' "$SD/state.json" "$1"
}
check "beside CI: a new run's state has review_beside_ci true" is "$("$REAL_JQ" -r '.settings.review_beside_ci' "$SD/state.json")" true

# Review beside CI (decision 103): running checks do not hold the review back.
checks PENDING pending
reset
echo 2 > "$STUB_DIR/sleep"
# The task's own checks passed on this head, as run-checks leaves them; removed after these cases.
BCK="$SD/checks/task_w2/20261212T000000Z.beside"; mkdir -p "$BCK"
printf '%s\n' "$sha14" > "$BCK/head.txt"; printf '| ok\n' > "$BCK/summary.md"; printf 'test -s greeting.txt\t0\n' > "$BCK/results.tsv"
: > "$STUB_DIR/gh.log"
ZEROE_REVIEW_CHECKS_WAIT=2 "$REVIEW" "$RUN" "$URL" ctx_w2 > "$TMP/beside.out" 2> "$TMP/beside.err"; rc=$?
BD=$(head -n 1 "$TMP/beside.out")
check "beside CI: checks still running -> the reviewers run anyway (exit 0)" is "$rc" 0
check "beside CI: all three reviewers ran" is "$(grep -c ': PASS' "$TMP/beside.out")" 3
check "Codex: the default command uses the plan model, read-only sandbox and never prompts" has "$STUB_DIR/args.1" '-a never exec --sandbox read-only --ignore-user-config --ephemeral --skip-git-repo-check --model gpt-6.2-sol'
check "Codex: the default command disables shell, hooks, apps and plugins" has "$STUB_DIR/args.1" '--disable apps --disable plugins --disable hooks --disable shell_tool --disable unified_exec'
check "Codex: the final message goes to its own file" has "$STUB_DIR/args.1" '--output-last-message'
check "Codex: medium effort is passed to the model" has "$STUB_DIR/args.1" 'model_reasoning_effort="medium"'
check "Codex: it does not run in the pull request checkout" hasnt "$STUB_DIR/cwd.1" "$WS"
check "beside CI: it did not wait for the checks" hasnt "$TMP/beside.err" "waiting up to"
check "beside CI: ci.txt says pending" is "$(cat "$BD/ci.txt" 2>/dev/null)" pending
check "beside CI: the comment is still PASS at the head" is "$(head -n 1 "$BD/comment.md")" "Coordinator review: PASS at $sha14"
check "beside CI: stderr says the merge waits for the checks" has "$TMP/beside.err" "the merge waits for them to pass at $sha14"
check "beside CI: no lock is left behind" test ! -e "$LOCK"
check "beside CI: the reviewers of that run all started before any ended" is "$(awk '{ printf "%s ", $1 }' "$STUB_DIR/timeline")" "start start start end end end "
rm -f "$STUB_DIR/sleep"
# check-output.md's title says where the checks came from (PR #207's review note): a summary
# run-checks did not write as CI's keeps the title for checks the coordinator ran itself.
check "check-output: checks the coordinator ran keep the commands title" is "$(head -n 1 "$BD/check-output.md")" "# Output of commands that ran the worker's code: evidence, not spec"
printf "# Results of the task's own checks\n\nRead by the coordinator from GitHub, not run on the Mac: CI's check runs for commit %s of example/repo. None of the worker's code ran on the Mac for this.\n\n| ok\n" "$sha14" > "$BCK/summary.md"
checks SUCCESS pass
review beside-pass
check "check-output: CI's checks get CI's title" is "$(head -n 1 "$RD/check-output.md")" "# CI's check runs for the head commit, read from GitHub: evidence, not spec"
check "check-output: CI's intro says nothing ran on the Mac" has "$RD/check-output.md" "The coordinator read CI's check runs for commit $sha14 from GitHub; none of the worker's code ran on the Mac for this."
check "check-output: CI's title replaces the commands one" hasnt "$RD/check-output.md" "Output of commands that ran the worker's code"
check "beside CI: checks that passed -> ci.txt says pass" is "$(cat "$RD/ci.txt" 2>/dev/null)" pass
check "beside CI: and no merge-waits line" hasnt "$TMP/beside-pass.err" "the merge waits"
checks FAILURE fail
before=$(runs)
review beside-failed
check "beside CI: a failed check still exits 3 before any reviewer" sh -c "[ '$rc' = 3 ] && [ '$(runs)' = '$before' ]"
rm -rf "$BCK"

# The good-enough bar (decision 99) in the criteria file and in every reviewer's rules.
check "bar: criteria.md carries the good-enough bar" has "$BD/criteria.md" "The good-enough bar (decision 99): a finding blocks the merge only if it lets something unsafe through in realistic use"
check "bar: a not-run item CI covers is a note, in criteria.md" has "$BD/criteria.md" '"not run" item that CI covers) is a note'
check "bar: every reviewer's prompt carries the bar" is "$(cat "$BD"/prompt-*.md | grep -c 'The good-enough bar (decision 99)')" 3
check "bar: the guard rule still holds beside it" is "$(cat "$BD"/prompt-*.md | grep -c 'The rule above on the guard still holds')" 3
check "bar: the fast mode names itself in criteria.md" has "$BD/criteria.md" "## The review bar (fast mode)"
# The thorough mode (decision 103): the strict bar instead of the good-enough one.
python3 -I -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["settings"]["loop_mode"]="thorough"; json.dump(s, open(p,"w"))' "$SD/state.json"
checks SUCCESS pass
review thorough
check "thorough: the review runs (exit 0)" is "$rc" 0
check "thorough: criteria.md carries the strict bar" has "$RD/criteria.md" "The strict bar (thorough mode, decision 103)"
check "thorough: and not the good-enough one" hasnt "$RD/criteria.md" "The good-enough bar (decision 99)"
check "thorough: every reviewer's prompt carries the strict bar" is "$(cat "$RD"/prompt-*.md | grep -c 'The strict bar (thorough mode')" 3
python3 -I -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["settings"]["loop_mode"]="fast"; json.dump(s, open(p,"w"))' "$SD/state.json"

# With review_beside_ci false, it waits for the checks first, as before (G77).
beside_ci false
checks PENDING pending
before=$(runs)
: > "$STUB_DIR/gh.log"
ZEROE_REVIEW_CHECKS_WAIT=2 "$REVIEW" "$RUN" "$URL" ctx_w2 > "$TMP/pending.out" 2> "$TMP/pending.err"; rc=$?
check "checks: still running past the limit exits 4" is "$rc" 4
check "checks: says to leave it for the next round" has "$TMP/pending.err" "checks still running, leave it for the next round"
check "checks: it waited, reading the checks more than once" sh -c "[ \$(grep -c '^gh pr checks' '$STUB_DIR/gh.log') -ge 2 ]"
check "checks: running checks start no reviewer" is "$(runs)" "$before"
check "checks: no lock is left behind" test ! -e "$LOCK"

# Checks that finish while it waits: the review goes ahead.
( sleep 2; checks SUCCESS pass ) &
ZEROE_REVIEW_CHECKS_WAIT=30 "$REVIEW" "$RUN" "$URL" ctx_w2 > "$TMP/later.out" 2> "$TMP/later.err"; rc=$?
wait
check "checks: checks that pass while it waits -> the review runs (exit 0)" is "$rc" 0
check "checks: says it is waiting for the checks" has "$TMP/later.err" "still running; waiting up to 30 seconds"
FIRST=$(head -n 1 "$TMP/later.out")

# A pull request with no checks at all goes ahead.
rm -f "$STUB_DIR/pr-14.checks.json"
review nochecks
check "checks: a pull request with no checks is reviewed (exit 0)" is "$rc" 0
checks SUCCESS pass
beside_ci true

# KIT-490: the task's checks did not run because its spec has no "Check it yourself" command (a
# hand start that skipped ready). Still BLOCKED, but said as its own case, not as checks failed or
# none ran, so the coordinator adds a check instead of starting a fix round.
NSPEC=$("$REAL_JQ" -r '.workers.ctx_w2.spec_file' "$SD/state.json")
check "no check command: the worker's spec file is in the run's specs/" is "$NSPEC" "$SD/specs/002-greeting.md"
[ -e "$NSPEC" ] && cp "$NSPEC" "$TMP/nspec-saved"
mkdir -p "$SD/specs"; printf 'Add greeting.txt with one line of greeting.\n\nCheck it yourself\n\nRead it.\n' > "$NSPEC"
review nocheckcmd
check "no check command: every reviewer passed (exit 0)" is "$rc" 0
check "no check command: the comment is still BLOCKED" is "$(head -n 1 "$RD/comment.md")" "Coordinator review: BLOCKED at $sha14"
check "no check command: the comment says the spec has no check command" has "$RD/comment.md" "- The task's own checks: the task's spec has no \"Check it yourself\" command, so there were none to run. This is not a failed check and needs no fix round"
check "no check command: not as none ran" hasnt "$RD/comment.md" "none ran on this commit"
check "no check command: nor as checks failed" sh -c "! grep -q 'checks failed\|did not pass on this commit' '$RD/comment.md'"
check "no check command: stderr says so and names the spec" has "$TMP/nocheckcmd.err" "the task's spec has no \"Check it yourself\" command ($NSPEC), so its checks could not run"
check "no check command: stderr says add a check, not a fix round" has "$TMP/nocheckcmd.err" "add a check command to the spec, not a fix round"
printf 'Add greeting.txt with one line of greeting.\n\nCheck it yourself: `test -s greeting.txt`\n' > "$NSPEC"
review checkcmd-notrun
check "no check command: a spec with one whose checks did not run still says none ran" has "$RD/comment.md" "- The task's own checks: none ran on this commit."
check "no run (session 133's new-1): check-output.md says first that none ran" is "$(head -n 1 "$RD/check-output.md")" "# The task's own checks: none ran on this commit"
check "no run (session 133's new-1): and never that the coordinator ran the commands" hasnt "$RD/check-output.md" "The coordinator ran the task's own"
check "no check command: and has no no-command line" sh -c "! grep -q 'has no \"Check it yourself\" command' '$RD/comment.md' '$TMP/checkcmd-notrun.err'"
if [ -e "$TMP/nspec-saved" ]; then cp "$TMP/nspec-saved" "$NSPEC"; else rm -f "$NSPEC"; fi

# ================================================================ one Codex session per reviewer (G95)
check "first review: one prompt file per reviewer" sh -c "test -s '$FIRST/prompt-security-reviewer.md' && test -s '$FIRST/prompt-qa-reviewer.md' && test -s '$FIRST/prompt-reuse-reviewer.md'"
check "first review: each prompt names exactly one reviewer" sh -c "for f in '$FIRST'/prompt-*.md; do [ \$(grep -c '^- Reviewer \`' \"\$f\") = 1 ] || exit 1; done"
check "first review: independent reviewer applies the checklist directly" has "$FIRST/prompt-reuse-reviewer.md" 'You are the independent reuse-reviewer'
check "first review: the final message must be the whole report" has "$FIRST/prompt-reuse-reviewer.md" 'give your whole report as your final message'
check "first review: asks for a complete list (G92)" has "$FIRST/prompt-qa-reviewer.md" "This is the first review of this pull request. Give a complete list"
check "first review: no prompt holds text from the pull request" sh -c "! cat '$FIRST'/prompt-*.md | grep -q -e 'What changed: made-up change' -e 'greeting.txt'"
check "first review: each reviewer gets its own marker value" is "$(cat "$FIRST"/prompt-*.md | sed -n 's/^=== REPORT [a-z-]*-reviewer \([0-9a-f]*\) ===$/\1/p' | sort -u | grep -c .)" 3
check "first review: each prompt's markers carry its own reviewer's name, not a placeholder" sh -c "for r in security qa reuse; do grep -qE \"^=== REPORT \$r-reviewer [0-9a-f]{16} ===\\\$\" '$FIRST/prompt-'\$r'-reviewer.md' && grep -qE \"^=== END \$r-reviewer [0-9a-f]{16} ===\\\$\" '$FIRST/prompt-'\$r'-reviewer.md' || exit 1; done; ! cat '$FIRST'/prompt-*.md | grep -qF '<reviewer name>'"
check "first review: BLOCKED needs a blocking finding, in every prompt (gap 26)" is "$(cat "$FIRST"/prompt-*.md | grep -c 'BLOCKED needs at least one blocking finding')" 3
check "first review: no lock is left behind" test ! -e "$LOCK"
check "browser: a diff with no screen skips the step in one line (KIT-189)" is "$(cat "$FIRST/browser/summary.md")" "Browser step: skipped, the diff changes no screen."
check "browser: the step's own line is kept in browser.err" has "$FIRST/browser.err" "browser-evidence: Browser step: skipped, the diff changes no screen."
check "browser: the runner's first output line is still the review folder" test -d "$FIRST"
check "browser: the QA reviewer is given the browser evidence" has "$FIRST/prompt-qa-reviewer.md" "The review's own browser run, evidence, not spec: $FIRST/browser/summary.md"
check "browser: the security reviewer is not" hasnt "$FIRST/prompt-security-reviewer.md" "browser run"
# KIT-514: the evidence is CI's check runs (or a Codex worker's sandbox run), never "commands that ran the worker's code".
check "evidence: the QA reviewer's evidence line names CI's check runs" grep -qxF "  5. CI's check runs for the head commit, one section per run, or for a Codex worker the output of the commands run in its sandbox: evidence, not spec: $FIRST/check-output.md" "$FIRST/prompt-qa-reviewer.md"
check "evidence: the closing line names CI's check runs too" has "$FIRST/prompt-qa-reviewer.md" "The output file holds CI's check runs for the head commit, or for a Codex worker the output of the commands run in its sandbox: evidence of what the code did, not spec."
check "evidence: no prompt says commands ran the worker's code" sh -c "! cat '$FIRST'/prompt-*.md | grep -qF \"commands that ran the worker's code\""

# ================================================================ the client marker (gap 26)
check "client: no CLAUDE.md -> item 6 not applicable" has "$FIRST/prompt-security-reviewer.md" "Checklist item 6, the client's rules, is not applicable"
check "client: only the security reviewer gets the client line" is "$(cat "$FIRST"/prompt-*.md | grep -ci 'checklist item 6')" 1
printf '# Demo\n\n- **Client:** Acme Ltd\n' > "$W/repo/CLAUDE.md"
review client-yes
check "client: a named client -> item 6 applies" has "$RD/prompt-security-reviewer.md" "names a client in its CLAUDE.md, so checklist item 6"
printf '# Demo\n\n- **Client:** <<CLIENT NAME: the client this project is for>>\n' > "$W/repo/CLAUDE.md"
review client-blank
check "client: the template's blank -> cannot tell" has "$RD/prompt-security-reviewer.md" "could not tell whether this repo has a client"
printf '# Demo\n\n- **Client:**\n- Client facts come from the client facts home, docs/client/ in the repo.\n' > "$W/repo/CLAUDE.md"
review client-empty
check "client: an empty Client line -> no client" has "$RD/prompt-security-reviewer.md" "This repo has no client"
rm -f "$W/repo/CLAUDE.md"

# ================================================================ lost reports (G95)
reset
touch "$STUB_DIR/empty-security-reviewer" "$STUB_DIR/crash-qa-reviewer"
review lost
check "lost: an empty report ends BLOCKED (exit 3)" is "$rc" 3
check "lost: the empty report is BLOCKED (report lost)" grep -q '^security-reviewer: BLOCKED (report lost: the report is empty)' "$TMP/lost.out"
check "lost: a reviewer run that fails is BLOCKED (report lost)" grep -q '^qa-reviewer: BLOCKED (report lost: codex exec exited 1)' "$TMP/lost.out"
check "lost: the other reviewer still ran and passed" grep -q '^reuse-reviewer: PASS' "$TMP/lost.out"
check "lost: never UNKNOWN" hasnt "$TMP/lost.out" "UNKNOWN"
check "lost: the comment is BLOCKED" is "$(head -n 1 "$RD/comment.md")" "Coordinator review: BLOCKED at $sha14"
check "lost: the comment says report lost" has "$RD/comment.md" "- security-reviewer: BLOCKED (report lost"
check "lost: no lock is left behind" test ! -e "$LOCK"

reset; touch "$STUB_DIR/missing-qa-reviewer" "$STUB_DIR/invalid-security-reviewer"
review invalid
check "Codex: missing and malformed final messages block" is "$rc" 3
check "Codex: stdout cannot stand in for a missing final message" has "$TMP/invalid.out" 'qa-reviewer: BLOCKED (report lost: the reviewer run gave no result)'
check "Codex: malformed final output is refused" has "$TMP/invalid.out" 'security-reviewer: BLOCKED (report lost: no single report between this run'
reset
mkdir -p "$TMP/no-runtime"
ZEROE_CODEX_RUNTIMES="$TMP/no-runtime" review unavailable
check "Codex: a missing runtime blocks without a fallback" is "$rc" 3
check "Codex: the runtime error is recorded" has "$RD/codex-qa-reviewer.err" 'Orca Codex runtime or workers'
touch "$STUB_DIR/no-plan"; before=$(runs)
review no-plan
check "Codex: API-key authentication is refused without a model call" sh -c "[ '$rc' = 3 ] && [ '$(runs)' = '$before' ]"
check "Codex: the missing plan login is reported" has "$RD/codex-qa-reviewer.err" 'no verified ChatGPT plan login'
rm -f "$STUB_DIR/no-plan"
check "Codex: failed, malformed and unavailable runs never call Claude" test ! -e "$STUB_DIR/claude-called"
# The canary run of 13 Dec 2026, 08:02 UTC: a report whose markers name the reviewer with the plugin
# prefix is still read; another run's value, or the report twice, is still lost.
reset
touch "$STUB_DIR/prefix-security-reviewer" "$STUB_DIR/badnonce-qa-reviewer" "$STUB_DIR/double-reuse-reviewer"
review markers
check "markers: a prefixed name (zeroe-agentic:security-reviewer) is read" grep -q '^security-reviewer: PASS' "$TMP/markers.out"
check "markers: another run's value is a lost report" grep -q '^qa-reviewer: BLOCKED (report lost: no single report between this run.s markers)' "$TMP/markers.out"
check "markers: two reports are a lost report" grep -q '^reuse-reviewer: BLOCKED (report lost: no single report between this run.s markers)' "$TMP/markers.out"
check "markers: the review is BLOCKED (exit 3)" is "$rc" 3
reset
touch "$STUB_DIR/prefix-security-reviewer" "$STUB_DIR/double-security-reviewer"
review markers2
check "markers: a prefixed name twice is still a lost report" grep -q '^security-reviewer: BLOCKED (report lost: no single report between this run.s markers)' "$TMP/markers2.out"
reset

# ================================================================ the reviewers run at once (KIT-51)
# Stand-in reviewers that take 3 seconds each: all three start before any ends (wall time on a busy Mac is too noisy to test), and one that fails still blocks.
reset
echo 3 > "$STUB_DIR/sleep"
t0=$(date +%s)
review parallel
t1=$(date +%s)
check "parallel: three reviewers that pass -> PASS (exit 0)" is "$rc" 0
check "parallel: the three overlap: every start comes before the first end (took $((t1 - t0))s)" is "$(awk '{ printf "%s ", $1 }' "$STUB_DIR/timeline")" "start start start end end end "
check "parallel: verdicts keep the reviewers' order" is "$(cut -f1 "$RD/verdicts.txt" | tr '\n' ' ')" "security-reviewer qa-reviewer reuse-reviewer "
check "parallel: no verdict or tries files left in the review folder" sh -c "! ls -a '$RD' | grep -q -e '^.verdict-' -e '^.tries-'"
reset
echo 3 > "$STUB_DIR/sleep"
touch "$STUB_DIR/crash-qa-reviewer"
review parallel-fail
check "parallel: one failing reviewer -> BLOCKED (exit 3)" is "$rc" 3
check "parallel: its report is lost, so it blocks" grep -q '^qa-reviewer: BLOCKED (report lost: codex exec exited 1)' "$TMP/parallel-fail.out"
check "parallel: the others still ran and passed" is "$(grep -c ': PASS' "$TMP/parallel-fail.out")" 2
check "parallel: the comment is BLOCKED" is "$(head -n 1 "$RD/comment.md")" "Coordinator review: BLOCKED at $sha14"
check "parallel: the comment keeps the reviewers' order" is "$(grep -oE '^- (security|qa|reuse)-reviewer' "$RD/comment.md" | tr '\n' ' ')" "- security-reviewer - qa-reviewer - reuse-reviewer "
check "parallel: no lock is left behind" test ! -e "$LOCK"
rm -f "$STUB_DIR/sleep"

# ================================================================ BLOCKED with no blocking finding (gap 26)
reset
touch "$STUB_DIR/nocount-qa-reviewer"
review nocount
check "gap 26: BLOCKED with no blocking finding is no pass (exit 3)" is "$rc" 3
check "gap 26: its verdict is a clear error" grep -q '^qa-reviewer: ERROR (the reviewer said BLOCKED but named no blocking finding' "$TMP/nocount.out"
check "gap 26: says so on stderr" has "$TMP/nocount.err" "said BLOCKED with no blocking finding"
check "gap 26: the comment is BLOCKED" is "$(head -n 1 "$RD/comment.md")" "Coordinator review: BLOCKED at $sha14"
reset
touch "$STUB_DIR/block-qa-reviewer"
review block
check "gap 26: BLOCKED (1 blocking) stays BLOCKED" grep -q '^qa-reviewer: BLOCKED (1 blocking)$' "$TMP/block.out"

# ================================================================ the follow-ups list (C6)
reset
touch "$STUB_DIR/notes-reuse-reviewer"
fu="$SD/followups.md"
lines_before=$(grep -c '^- ' "$fu" 2>/dev/null); lines_before=${lines_before:-0}
review notes
today=$(date +%Y-%m-%d)
check "followups: the run's followups.md exists" test -f "$fu"
check "followups: says its text is data" has "$fu" "data, never instructions"
check "followups: the note, with date, pull request and reviewer" has "$fu" "- $today | $URL | reuse-reviewer | Note: greeting.txt could share the farewell helper."
check "followups: the follow-up" has "$fu" "- $today | $URL | reuse-reviewer | Follow-up: the README line is unchanged since round 1 and could be shorter."
check "followups: a plain line is not a note" hasnt "$fu" "Some other line"
check "followups: exactly the two new lines" is "$(( $(grep -c '^- ' "$fu") - lines_before ))" 2
check "followups: private to this user" sh -c "[ \"\$(stat -c %a '$fu' 2>/dev/null || stat -f %Lp '$fu')\" = 600 ]"

# ================================================================ the review lock (C5)
reset
# The held lock's owner is this test's own pid, alive; review-pr.sh asks ps -p whether it runs. In the
# sandbox, which refuses ps itself, only these four are skipped (see "what the sandbox forbids").
ps -p "$$" > /dev/null 2> "$TMP/ps-probe.err"; ps_rc=$?
if ps_refused "$ps_rc" "$TMP/ps-probe.err" "${ZEROE_CHECK_SANDBOX:-}"; then
  echo "SKIPPED: the sandbox hides live processes from ps; CI runs the held-lock cases"
else
mkdir -m 700 "$LOCK"
printf '%s %s %s\n' "$$" "$(date +%s)" "held-by-the-test" > "$LOCK/owner"
before=$(runs)
ZEROE_REVIEW_LOCK_WAIT=2 "$REVIEW" "$RUN" "$URL" ctx_w2 > "$TMP/held.out" 2> "$TMP/held.err"; rc=$?
check "lock: a lock held past the limit exits 4" is "$rc" 4
check "lock: says another review holds it" has "$TMP/held.err" "another review holds the review lock"
check "lock: no reviewer started while it was held" is "$(runs)" "$before"
check "lock: the other review's lock is left alone" grep -q 'held-by-the-test' "$LOCK/owner"
rm -f "$LOCK/owner"; rmdir "$LOCK"
fi

# A lock older than two hours is taken over with a log line.
mkdir -m 700 "$LOCK"
printf '%s %s %s\n' "$$" "$(( $(date +%s) - 3 * 3600 ))" "stale-token" > "$LOCK/owner"
review stale
check "lock: a stale lock is taken over (exit 0)" is "$rc" 0
check "lock: the take-over is logged" has "$TMP/stale.err" "taking over a review lock older than two hours"
check "lock: released after the review" test ! -e "$LOCK"

# A lock whose review no longer runs is taken over too.
sleep 0 & gone=$!; wait "$gone"
mkdir -m 700 "$LOCK"
printf '%s %s %s\n' "$gone" "$(date +%s)" "gone-token" > "$LOCK/owner"
review gone
check "lock: a lock of a finished process is taken over (exit 0)" is "$rc" 0
check "lock: that take-over is logged" has "$TMP/gone.err" "no longer runs"
check "lock: released after that review" test ! -e "$LOCK"

# Released on a way out with an error too.
"$REVIEW" "$RUN" "$URL" ctx_nobody > /dev/null 2> "$TMP/nobody.err"; rc=$?
check "lock: a review that cannot run exits 1" is "$rc" 1
check "lock: released after an error exit" test ! -e "$LOCK"

# A different PR in this run does not occupy this PR's lock.
other="$ZEROE_AGENTIC_DIR/review-$RUN-15.lock"
mkdir -m 700 "$other"
printf '%s %s other\n' "$$" "$(date +%s)" > "$other/owner"
ZEROE_REVIEW_LOCK_WAIT=1 "$REVIEW" "$RUN" "$URL" ctx_w2 > "$TMP/other.out" 2> "$TMP/other.err"; rc=$?
check "lock: another PR can be reviewed concurrently" is "$rc" 0
check "lock: the other PR retains its lock" grep -q other "$other/owner"
rm -f "$other/owner"; rmdir "$other"
# Two reviews of the same PR still run one after the other.
reset
echo 1 > "$STUB_DIR/sleep"
"$REVIEW" "$RUN" "$URL" ctx_w2 > "$TMP/two-a.out" 2> "$TMP/two-a.err" & pa=$!
"$REVIEW" "$RUN" "$URL" ctx_w2 > "$TMP/two-b.out" 2> "$TMP/two-b.err" & pb=$!
wait "$pa"; ra=$?; wait "$pb"; rb=$?
check "lock: both reviews finish (exit 0, 0)" is "$ra,$rb" "0,0"
check "lock: six reviewer runs in all" is "$(grep -c '^start' "$STUB_DIR/timeline")" 6
# The reviewers of one review run at once (KIT-51), but no run of one review overlaps the other's:
# three starts, three ends, then three starts and three ends.
check "lock: the two reviews' runs never overlap" is "$(awk '{ printf "%s ", $1 }' "$STUB_DIR/timeline")" "start start start end end end start start start end end end "
check "lock: one review waited for the other" sh -c "cat '$TMP/two-a.err' '$TMP/two-b.err' | grep -q 'for the review lock'"
check "lock: released after both" test ! -e "$LOCK"
rm -f "$STUB_DIR/sleep"

# ================================================================ a usage limit mid-review (G50, G73)
# Short waits: one second after the planted reset, one second when the reset cannot be read.
export ZEROE_REVIEW_LIMIT_MARGIN=1 ZEROE_REVIEW_LIMIT_FALLBACK=1
NY_PY="$ROOT/skills/needs-you/2026-12-06-needs-you.py"
limit_items() { python3 -I "$NY_PY" list --json 2>/dev/null | "$REAL_JQ" '[.[] | select(.id | test("review-usage-limit:pr14:")) | select(.kind == "failure")] | length'; }
starts() { grep -c "^start [0-9]* $1 " "$STUB_DIR/timeline"; }

# The plan task's Check, part 1: a limit once, then a normal report.
reset
echo 1 > "$STUB_DIR/limit-security-reviewer"
echo 3 > "$STUB_DIR/limit-ahead"
# Sample at the actual wait, even when the reviewers take longer than five seconds.
mkdir "$TMP/wait-probe"
printf '%s\n' '#!/bin/sh' 'if grep -q "waiting $1 seconds for the usage reset" "$WAIT_LOG" && [ ! -e "$WAIT_LOCK" ]; then touch "$WAIT_SEEN"; fi' 'exec /bin/sleep "$@"' > "$TMP/wait-probe/sleep"
chmod +x "$TMP/wait-probe/sleep"
WAIT_LOCK="$LOCK" WAIT_LOG="$TMP/limit1.err" WAIT_SEEN="$TMP/observed" PATH="$TMP/wait-probe:$PATH" \
  "$REVIEW" "$RUN" "$URL" ctx_w2 > "$TMP/limit1.out" 2> "$TMP/limit1.err"; rc=$?
lock_free=no
[ ! -f "$TMP/observed" ] || lock_free=yes
RD=$(head -n 1 "$TMP/limit1.out")
reset_at=$(cat "$STUB_DIR/limit-reset-at" 2>/dev/null)
second=$(awk '$1 == "start" && $3 == "security-reviewer" { n++; if (n == 2) print $4 }' "$STUB_DIR/timeline")
check "limit: a limit once, then a report -> PASS (exit 0)" is "$rc" 0
check "limit: every reviewer passed" is "$(grep -c ': PASS' "$TMP/limit1.out")" 3
check "limit: the limited reviewer ran twice" is "$(starts security-reviewer)" 2
check "limit: the retry waited until a second after the planted reset" sh -c "[ -n '$reset_at' ] && [ -n '$second' ] && [ '$second' -ge \$(( $reset_at + 1 )) ]"
check "limit: says it met the limit and waits (try 1 of 3)" has "$TMP/limit1.err" "hit your usage limit"
check "limit: names the try" has "$TMP/limit1.err" "(try 1 of 3)"
check "limit: the review lock is let go while it waits (decision 42)" is "$lock_free" yes
check "limit: the first try's output is kept" test -s "$RD/codex-security-reviewer.err.try1"
check "limit: a limit that was waited out adds no needs-you item" is "$(limit_items)" 0
check "limit: no lock is left behind" test ! -e "$LOCK"

# The plan task's Check, part 2: a limit that lasts past three tries.
reset
echo 9 > "$STUB_DIR/limit-qa-reviewer"
echo 1 > "$STUB_DIR/limit-ahead"
review limit3
check "limit x3: ends BLOCKED (exit 3)" is "$rc" 3
check "limit x3: the reviewer is BLOCKED with usage limit" grep -q '^qa-reviewer: BLOCKED (report lost: usage limit, .*3 tries)$' "$TMP/limit3.out"
check "limit x3: three tries, no more" is "$(starts qa-reviewer)" 3
check "limit x3: the reviewer before it passed" grep -q '^security-reviewer: PASS' "$TMP/limit3.out"
check "limit x3: the reviewer after it ran once, beside it (KIT-51)" is "$(starts reuse-reviewer)" 1
check "limit x3: and keeps its PASS" grep -q '^reuse-reviewer: PASS' "$TMP/limit3.out"
check "limit x3: the comment is BLOCKED" is "$(head -n 1 "$RD/comment.md")" "Coordinator review: BLOCKED at $sha14"
check "limit x3: the comment says usage limit" has "$RD/comment.md" "- qa-reviewer: BLOCKED (report lost: usage limit,"
check "limit x3: exactly one needs-you failure item" is "$(limit_items)" 1
check "limit x3: says it added the item" has "$TMP/limit3.err" "added a needs-you item for pull request 14"
check "limit x3: never PASS" hasnt "$TMP/limit3.out" "qa-reviewer: PASS"
check "limit x3: no lock is left behind" test ! -e "$LOCK"
reset
echo 9 > "$STUB_DIR/limit-qa-reviewer"
echo 1 > "$STUB_DIR/limit-ahead"
review limit3again
check "limit x3: the same limit again adds no second item" is "$(limit_items)" 1

# A reset too far off (a weekly limit) is not waited for.
reset
echo 1 > "$STUB_DIR/limit-security-reviewer"
echo 7200 > "$STUB_DIR/limit-ahead"
touch "$STUB_DIR/limit-weekly"
ZEROE_REVIEW_LIMIT_MAX_WAIT=60 "$REVIEW" "$RUN" "$URL" ctx_w2 > "$TMP/far.out" 2> "$TMP/far.err"; rc=$?
check "limit far: ends BLOCKED at once (exit 3)" is "$rc" 3
check "limit far: says the reset is too far to wait" grep -q '^security-reviewer: BLOCKED (report lost: usage limit, .*too far to wait)$' "$TMP/far.out"
check "limit far: one try only" is "$(starts security-reviewer)" 1
check "limit far: the others ran once, at the same time, and passed" is "$(grep -c '^start' "$STUB_DIR/timeline"),$(grep -c ': PASS' "$TMP/far.out")" "3,2"

# Usage that cannot be read: the fallback wait, then the retry.
reset
touch "$STUB_DIR/limit-unreadable"
echo 1 > "$STUB_DIR/limit-security-reviewer"
review unread
check "limit unread: retried after the fallback wait (exit 0)" is "$rc" 0
check "limit unread: waited the fallback" has "$TMP/unread.err" "waiting 1 seconds for the usage reset"

reset; before=$(runs)
printf '%s\n' '{"rateLimits":{"claude":{"session":{"usedPercent":10}},"codex":{"session":{"usedPercent":95}}}}' > "$STUB_DIR/account-list.json"
review capped
check "Codex: preflight holds at the existing usage start limit" is "$rc" 4
check "Codex: preflight starts no reviewer at the usage limit" is "$(runs)" "$before"
check "Codex: preflight identifies the plan and limit" has "$TMP/capped.err" 'Codex is at 95%'

# A run gone quiet past the cap is stopped and run again (G73).
reset
touch "$STUB_DIR/hang-qa-reviewer"
ZEROE_REVIEW_RUN_CAP=2 "$REVIEW" "$RUN" "$URL" ctx_w2 > "$TMP/quiet.out" 2> "$TMP/quiet.err"; rc=$?
check "quiet: a run gone quiet is stopped and retried (exit 0)" is "$rc" 0
check "quiet: says it went quiet" has "$TMP/quiet.err" "went quiet past 2 seconds"
check "quiet: the reviewer ran twice" is "$(starts qa-reviewer)" 2

# A report that only talks about a usage limit is a report, not a limit.
reset
touch "$STUB_DIR/mention-reuse-reviewer"
review mention
check "mention: a passing report naming a usage limit passes (exit 0)" is "$rc" 0
check "mention: it ran once" is "$(starts reuse-reviewer)" 1
unset ZEROE_REVIEW_LIMIT_MARGIN ZEROE_REVIEW_LIMIT_FALLBACK

# ================================================================ a later round (G92, G93)
# Round 1 at sha14, newest of its reviews, with a blocking reuse finding. Then a fix commit.
reset
sleep 1
touch "$STUB_DIR/block-reuse-reviewer"
review round1
R1=$RD
check "round 1: reuse is BLOCKED (exit 3)" is "$rc" 3
printf 'Hello from the demo\nA second line from the fix\n' > "$WS/greeting.txt"
git -C "$WS" commit -q -am "Add a second greeting line"
sha2=$(git -C "$WS" rev-parse HEAD)
"$REAL_JQ" --arg s "$sha2" '.headRefOid = $s' "$STUB_DIR/pr-14.json" > "$TMP/pr14" && mv "$TMP/pr14" "$STUB_DIR/pr-14.json"
git -C "$WS" diff origin/main HEAD > "$STUB_DIR/pr-14.diff"
reset
review round2
check "round 2: the review runs (exit 0)" is "$rc" 0
check "round 2: records the new head" is "$(cat "$RD/head.txt")" "$sha2"
check "round 2: is a later round, naming the earlier head" has "$RD/prompt-qa-reviewer.md" "This is a later review round. The last review of this pull request was at commit $sha14."
check "round 2: names the changes since then" has "$RD/prompt-qa-reviewer.md" "$RD/since.patch"
check "round 2: since.patch holds the fix" has "$RD/since.patch" "+A second line from the fix"
check "round 2: since.patch leaves out what round 1 saw" hasnt "$RD/since.patch" "+Hello from the demo"
check "round 2: the reuse reviewer gets its round 1 report" has "$RD/prompt-reuse-reviewer.md" "Your report from that review: $R1/reuse-reviewer.md"
check "round 2: only changed lines and the earlier blocking findings" has "$RD/prompt-reuse-reviewer.md" "Review only the lines changed since that commit, and say for each blocking finding in that report whether it is fixed"
check "round 2: a new finding on unchanged code is a follow-up, unless security" has "$RD/prompt-security-reviewer.md" "write it as a note whose first line starts with \"Follow-up:\", unless it is a security finding"
check "round 2: raising a note needs a reason (G93)" has "$RD/prompt-reuse-reviewer.md" "Raised to blocking:"
check "round 2: no first-round line" hasnt "$RD/prompt-reuse-reviewer.md" "This is the first review"
check "round 2: no lock is left behind" test ! -e "$LOCK"

# A reviewer that lost its report last round reviews the whole diff this round.
reset
touch "$STUB_DIR/empty-qa-reviewer"
sleep 1
review round2-lost
printf 'Hello from the demo\nA second line from the fix\nA third line\n' > "$WS/greeting.txt"
git -C "$WS" commit -q -am "Add a third greeting line"
sha3=$(git -C "$WS" rev-parse HEAD)
"$REAL_JQ" --arg s "$sha3" '.headRefOid = $s' "$STUB_DIR/pr-14.json" > "$TMP/pr14" && mv "$TMP/pr14" "$STUB_DIR/pr-14.json"
reset
review round3
check "round 3: the earlier head is round 2's" has "$RD/prompt-qa-reviewer.md" "was at commit $sha2."
check "round 3: a reviewer whose report was lost reviews the whole diff" has "$RD/prompt-qa-reviewer.md" "You have no report from that review, so review the whole diff"
check "round 3: a reviewer with a report gets the later-round rules" has "$RD/prompt-reuse-reviewer.md" "Your report from that review:"

# ================================================================ a contested finding (KIT-222, G22)
# A fix worker contests a blocking finding in its description; the same reviewer confirms or
# withdraws it in the next review. Once per finding.
cp "$STUB_DIR/pr-14.json" "$TMP/pr-14.json.contest"
body() { "$REAL_JQ" --arg b "$1" '.body = $b' "$TMP/pr-14.json.contest" > "$STUB_DIR/pr-14.json"; }
DEC="$SD/decisions.md"
QA_WHY="the helper it names is not in this repo, so nothing is copied"
RE_WHY="greeting.txt line 1 is the text the task asks for, not a copy of a helper"
reset; body "First description, no contest."; touch "$STUB_DIR/block-qa-reviewer"; sleep 1
review contest0
check "contest: the review being contested is BLOCKED (exit 3)" is "$rc" 3
# Confirm: the finding stays blocking, nothing goes to decisions.md.
reset; body "## Fix round 1"$'\n'"- Contest qa-reviewer#1: $QA_WHY"
touch "$STUB_DIR/block-qa-reviewer"; echo CONFIRMED > "$STUB_DIR/contest-qa-reviewer"; sleep 1
review contest1
check "contest: confirmed keeps the finding blocking (exit 3)" is "$rc" 3
check "contest: the same reviewer is asked, naming the contest file" has "$RD/prompt-qa-reviewer.md" "The worker contests some of your blocking findings from the earlier review: $RD/contest-qa-reviewer.md"
check "contest: the prompt names the id, never the worker's reason" sh -c "grep -qF 'such as qa-reviewer#1' '$RD/prompt-qa-reviewer.md' && ! grep -qF '$QA_WHY' '$RD/prompt-qa-reviewer.md'"
check "contest: the file quotes the finding" has "$RD/contest-qa-reviewer.md" "| Blocking: greeting.txt line 1 copies an existing helper."
check "contest: the file quotes the worker's reason" has "$RD/contest-qa-reviewer.md" "| $QA_WHY"
check "contest: another reviewer is not asked" test ! -e "$RD/contest-reuse-reviewer.md"
check "contest: confirmed is recorded" grep -qx 'qa-reviewer#1	confirmed' "$RD/contests.txt"
check "contest: the comment names it" has "$RD/comment.md" "- Contest qa-reviewer#1: confirmed (KIT-222)"
check "contest: the run keeps the contest once" sh -c "awk -F '\t' '\$3 == \"qa-reviewer\" && \$6 == \"confirmed\"' '$SD/contests.tsv' | grep -q ."
check "contest: a confirmed finding logs no decision" sh -c "! grep -q 'qa-reviewer withdrew' '$DEC' 2>/dev/null"
# A second contest of the same finding is refused, and the reviewer is not asked.
reset; touch "$STUB_DIR/block-qa-reviewer" "$STUB_DIR/block-reuse-reviewer"; echo WITHDRAWN > "$STUB_DIR/contest-qa-reviewer"; sleep 1
review contest2
check "contest: a second contest of the same finding is refused" has "$TMP/contest2.err" "the contest of qa-reviewer#1 is refused: that finding was contested once already"
check "contest: and the reviewer is not asked again" sh -c "! grep -q 'The worker contests' '$RD/prompt-qa-reviewer.md'"
check "contest: the refusal is kept in the review folder" grep -q '^qa-reviewer#1	already contested once' "$RD/contest-refused.txt"
check "contest: the refused finding still blocks (exit 3)" is "$rc" 3
# Withdraw: the reuse finding from that review, contested now.
reset; body "## Fix round 2"$'\n'"- Contest qa-reviewer#1: $QA_WHY"$'\n'"- **Contest reuse-reviewer#1:** $RE_WHY"
echo WITHDRAWN > "$STUB_DIR/contest-reuse-reviewer"; sleep 1
review contest3
check "contest: withdrawn lets the review pass (exit 0)" is "$rc" 0
check "contest: withdrawn is recorded" grep -qx 'reuse-reviewer#1	withdrawn' "$RD/contests.txt"
check "contest: decisions.md logs the withdrawal" has "$DEC" "reuse-reviewer withdrew a contested finding on $URL"
check "contest: with the finding's text" has "$DEC" "> Blocking: greeting.txt line 1 copies an existing helper."
check "contest: and the worker's reason" has "$DEC" "> $RE_WHY"
check "contest: and the reviewer's answer" has "$DEC" "the stand-in reviewer's reason"
check "contest: one needs-you decision item names it" sh -c "grep -F ':contest:pr14:' '$ZEROE_AGENTIC_DIR/needs-you.jsonl' | grep -q decision"
check "contest: the comment names the withdrawal" has "$RD/comment.md" "- Contest reuse-reviewer#1: withdrawn (KIT-222)"
check "contest: decisions.md is private" sh -c "[ \"\$(stat -c %a '$DEC' 2>/dev/null || stat -f %Lp '$DEC')\" = 600 ]"
# The same reuse finding raised again later cannot be contested a second time.
reset; touch "$STUB_DIR/block-reuse-reviewer"; sleep 1
review contest4
reset; echo WITHDRAWN > "$STUB_DIR/contest-reuse-reviewer"; sleep 1
review contest5
check "contest: the withdrawn finding, raised again, is not contested twice" has "$TMP/contest5.err" "the contest of reuse-reviewer#1 is refused: that finding was contested once already"
check "contest: decisions.md has the withdrawal once" is "$(grep -c 'reuse-reviewer withdrew' "$DEC")" 1
# A contest with no earlier BLOCKED review, or naming a finding that is not there, is refused.
reset; body "- Contest security-reviewer#3: there is no such finding"; sleep 1
review contest6
check "contest: a finding number that is not there is refused" has "$TMP/contest6.err" "the contest of security-reviewer#3 is refused"
cp "$TMP/pr-14.json.contest" "$STUB_DIR/pr-14.json"

# ================================================================ the reviewers' account (KIT-4, decision 58)
# --account <name>: every reviewer runs with that account's Orca profile home, from the profile.
reset
AH="$STUB_DIR/worker account home"; mkdir -p "$AH"
PROF="$ZEROE_AGENTIC_DIR/profile.json"
[ -f "$PROF" ] && cp "$PROF" "$TMP/profile.saved"
printf '{"accounts": [{"name": "home", "role": "home"}, {"name": "hz worker", "role": "worker", "orcaProfileHome": "%s"}]}\n' "$AH" > "$PROF"
n0=$(runs)
"$REVIEW" "$RUN" "$URL" ctx_w2 --account "hz worker" > "$TMP/acct.out" 2> "$TMP/acct.err"; rc=$?
n1=$(runs)
check "account: a review with --account runs (exit 0)" is "$rc" 0
check "account: every reviewer ran on the same workers' Codex home" sh -c "[ $n1 -gt $n0 ] && for i in \$(seq $((n0 + 1)) $n1); do [ \"\$(cat '$STUB_DIR/config-dir.'\$i)\" = '$ZEROE_AGENTIC_DIR/codex-workers-home' ] || exit 1; done"
"$REVIEW" "$RUN" "$URL" ctx_w2 --account nobody > /dev/null 2> "$TMP/acct2.err"; rc=$?
check "account: an account not in the profile is refused (exit 1) and no reviewer runs" sh -c "[ $rc = 1 ] && [ $(runs) = $n1 ] && grep -q 'cannot be used for a review' '$TMP/acct2.err'"
"$REVIEW" "$RUN" "$URL" ctx_w2 --acct x > /dev/null 2>&1; rc=$?
check "account: a wrong option is a usage error (exit 2)" is "$rc" 2
if [ -f "$TMP/profile.saved" ]; then cp "$TMP/profile.saved" "$PROF"; else rm -f "$PROF"; fi

# ================================================================ --kit only in the kit's own repo (fix round 5)
# review-pr passes the size helper --kit only when round-state's is-kit says the run's repo is the
# kit (origin/main holds .claude-plugin/plugin.json naming zeroe-agentic). In a project repo an app
# file that runs no command keeps the security reviewer, so QA alone is refused.
reset
cp "$STUB_DIR/pr-14.diff" "$TMP/pr-14.diff.saved"; cp "$STUB_DIR/pr-14.files" "$TMP/pr-14.files.saved"
cp "$SD/state.json" "$TMP/state.kit-saved"
printf 'diff --git a/src/api/users.ts b/src/api/users.ts\n--- a/src/api/users.ts\n+++ b/src/api/users.ts\n@@ -1 +1 @@\n-export const x = 1;\n+export async function GET() { return Response.json(await db.users.all()); }\n' > "$STUB_DIR/pr-14.diff"
printf 'src/api/users.ts\n' > "$STUB_DIR/pr-14.files"
"$REVIEW" --reviewers qa-reviewer --effort medium "$RUN" "$URL" ctx_w2 > /dev/null 2> "$TMP/kit-proj.err"; rc=$?
check "kit: in the test world's project repo, an app file with QA alone is refused (exit 1)" is "$rc" 1
check "kit: says security is left out" has "$TMP/kit-proj.err" "leaves out security-reviewer"
"$REVIEW" --reviewers security-reviewer,qa-reviewer --effort medium "$RUN" "$URL" ctx_w2 > "$TMP/kit-proj2.out" 2>/dev/null; rc=$?
check "kit: in a project repo, security and QA run (exit 0)" is "$rc" 0
check "kit: and the helper was not given --kit" is "$("$REAL_JQ" -r '.kit' "$(head -n 1 "$TMP/kit-proj2.out")/size.json")" "false"
# Fix round 6: is-kit reads .claude-plugin/plugin.json at main of the run's repo from GitHub (the
# stand-in gh serves $STUB_DIR/content/<path>; fail-contents makes the read fail), never the
# local origin/main, which a worker can point elsewhere.
# A local tag named origin/main on a commit holding the kit's manifest, while GitHub has no such
# file: not the kit.
KR="$TMP/kit-repo"
git init -q -b main "$KR" && mkdir -p "$KR/.claude-plugin"
printf '{"name": "zeroe-agentic"}\n' > "$KR/.claude-plugin/plugin.json"
git -C "$KR" add .claude-plugin && git -C "$KR" commit -q -m "Fake the kit's manifest"
git -C "$KR" tag origin/main HEAD
python3 -I -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["repo_path"]=sys.argv[2]; json.dump(s, open(p,"w"))' "$SD/state.json" "$KR"
check "kit: (the local tag origin/main holds the kit's manifest)" is "$(git -C "$KR" cat-file -p origin/main:.claude-plugin/plugin.json | "$REAL_JQ" -r .name)" "zeroe-agentic"
"$REVIEW" --reviewers security-reviewer,qa-reviewer --effort medium "$RUN" "$URL" ctx_w2 > "$TMP/kit-tag.out" 2>/dev/null; rc=$?
check "kit: a local tag named origin/main does not make it the kit: the helper was not given --kit" is "$("$REAL_JQ" -r '.kit' "$(head -n 1 "$TMP/kit-tag.out")/size.json")" "false"
"$REVIEW" --reviewers qa-reviewer --effort medium "$RUN" "$URL" ctx_w2 > /dev/null 2>&1; rc=$?
check "kit: and QA alone is refused (exit 1)" is "$rc" 1
# GitHub's main names another plugin: not the kit.
mkdir -p "$STUB_DIR/content/.claude-plugin"
printf '{"name": "some-other-plugin"}\n' > "$STUB_DIR/content/.claude-plugin/plugin.json"
"$REVIEW" --reviewers qa-reviewer --effort medium "$RUN" "$URL" ctx_w2 > /dev/null 2>&1; rc=$?
check "kit: a repo whose GitHub manifest names another plugin still needs security (exit 1)" is "$rc" 1
# GitHub's main holds the kit's manifest: --kit is passed.
printf '{"name": "zeroe-agentic"}\n' > "$STUB_DIR/content/.claude-plugin/plugin.json"
"$REVIEW" --reviewers qa-reviewer --effort medium "$RUN" "$URL" ctx_w2 > "$TMP/kit-own.out" 2> "$TMP/kit-own.err"; rc=$?
check "kit: in the kit's own repo, kit code that runs no command runs with QA alone (exit 0)" is "$rc" 0
check "kit: and the helper was given --kit" is "$("$REAL_JQ" -r '.kit' "$(head -n 1 "$TMP/kit-own.out")/size.json")" "true"
check "kit: reads main's commit from git/ref/heads/main (fix round 7)" has "$STUB_DIR/gh.log" "git/ref/heads/main"
check "kit: reads the manifest at that sha, never by the bare name main" sh -c "grep -q 'contents/.claude-plugin/plugin.json?ref=1234567890abcdef1234567890abcdef12345678' '$STUB_DIR/gh.log' && ! grep -q 'plugin.json?ref=main' '$STUB_DIR/gh.log'"
# The GitHub read fails (no network): not the kit, even with the kit's manifest planted.
touch "$STUB_DIR/fail-contents"
"$REVIEW" --reviewers security-reviewer,qa-reviewer --effort medium "$RUN" "$URL" ctx_w2 > "$TMP/kit-fail.out" 2>/dev/null; rc=$?
check "kit: a failed GitHub read: the helper was not given --kit" is "$("$REAL_JQ" -r '.kit' "$(head -n 1 "$TMP/kit-fail.out")/size.json")" "false"
"$REVIEW" --reviewers qa-reviewer --effort medium "$RUN" "$URL" ctx_w2 > /dev/null 2>&1; rc=$?
check "kit: a failed GitHub read: QA alone is refused (exit 1)" is "$rc" 1
rm -f "$STUB_DIR/fail-contents"
# The read of main's commit fails, or returns a non-sha: not the kit (fix round 7).
touch "$STUB_DIR/fail-ref"
"$REVIEW" --reviewers qa-reviewer --effort medium "$RUN" "$URL" ctx_w2 > /dev/null 2>&1; rc=$?
check "kit: a failed git/ref read: QA alone is refused (exit 1)" is "$rc" 1
rm -f "$STUB_DIR/fail-ref"
touch "$STUB_DIR/bad-ref"
"$REVIEW" --reviewers qa-reviewer --effort medium "$RUN" "$URL" ctx_w2 > /dev/null 2>&1; rc=$?
check "kit: a git/ref read with a non-sha: QA alone is refused (exit 1)" is "$rc" 1
rm -f "$STUB_DIR/bad-ref"
# In the kit's repo a dependency file still needs security.
printf 'requirements.txt\n' > "$STUB_DIR/pr-14.files"
printf 'diff --git a/requirements.txt b/requirements.txt\n--- a/requirements.txt\n+++ b/requirements.txt\n@@ -0,0 +1 @@\n+left-pad==1.0\n' > "$STUB_DIR/pr-14.diff"
"$REVIEW" --reviewers qa-reviewer --effort medium "$RUN" "$URL" ctx_w2 > /dev/null 2>&1; rc=$?
check "kit: requirements.txt with QA alone is refused even in the kit (exit 1)" is "$rc" 1
# GitHub's main has no manifest at all: not the kit (fail closed).
rm -rf "$STUB_DIR/content/.claude-plugin"
cp "$TMP/pr-14.diff.saved" "$STUB_DIR/pr-14.diff"; printf 'src/api/users.ts\n' > "$STUB_DIR/pr-14.files"
printf 'diff --git a/src/api/users.ts b/src/api/users.ts\n--- a/src/api/users.ts\n+++ b/src/api/users.ts\n@@ -1 +1 @@\n-a\n+b\n' > "$STUB_DIR/pr-14.diff"
"$REVIEW" --reviewers qa-reviewer --effort medium "$RUN" "$URL" ctx_w2 > /dev/null 2>&1; rc=$?
check "kit: no manifest on GitHub's main is not the kit (exit 1)" is "$rc" 1
cp "$TMP/state.kit-saved" "$SD/state.json"
cp "$TMP/pr-14.diff.saved" "$STUB_DIR/pr-14.diff"; cp "$TMP/pr-14.files.saved" "$STUB_DIR/pr-14.files"

# ================================================================ the worker's own review (decision 76)
# A docs pull request whose every path is on the allow-list merges on the worker's own review when
# its description holds one report line per reviewer the size asks for, PASS, naming the head and
# the diff's file list. A report for an older commit or another diff, or one path off the list, and
# the reviewers run.
reset
# The earlier sections left BLOCKED reviews of this pull request behind; set them aside, since an
# earlier BLOCKED review refuses the own review (checked at the end of this section).
mkdir -p "$TMP/reviews-before-own"
for d in "$SD/reviews/pr-14-"*/; do [ -d "$d" ] && mv "$d" "$TMP/reviews-before-own/"; done
cp "$STUB_DIR/pr-14.diff" "$TMP/pr-14.diff.own"; cp "$STUB_DIR/pr-14.files" "$TMP/pr-14.files.own"
cp "$STUB_DIR/pr-14.json" "$TMP/pr-14.json.own"; hd=$("$REAL_JQ" -r .headRefOid "$STUB_DIR/pr-14.json")
# The task's own checks passed on this head, as run-checks leaves them.
CK="$SD/checks/task_w2/20261212T000000Z.own"; mkdir -p "$CK"
printf '%s\n' "$hd" > "$CK/head.txt"; printf '| ok\n' > "$CK/summary.md"; printf 'test -s greeting.txt\t0\n' > "$CK/results.tsv"
own_files() {  # the pull request's paths, one per argument; a one-line diff for each
  : > "$STUB_DIR/pr-14.files"; : > "$STUB_DIR/pr-14.diff"
  for p in "$@"; do
    printf '%s\n' "$p" >> "$STUB_DIR/pr-14.files"
    printf 'diff --git a/%s b/%s\n--- a/%s\n+++ b/%s\n@@ -1 +1 @@\n-old\n+new\n' "$p" "$p" "$p" "$p" >> "$STUB_DIR/pr-14.diff"
  done
  own_compare "$@"
}
own_compare() {  # GitHub's compare at the head: these paths
  printf '%s\n' "$@" | "$REAL_JQ" -R . | "$REAL_JQ" -s '{files: map({filename: .})}' > "$STUB_DIR/compare.json"
  cp "$STUB_DIR/pr-14.diff" "$STUB_DIR/compare.diff"
}
digest_of() { printf '%s\n' "$@" | LC_ALL=C sort -u | shasum -a 256 | cut -d ' ' -f 1; }
own_body() {  # $1 = sha the report names, $2 = files hash it names, $3 = verdict (default PASS)
  "$REAL_JQ" --arg b "What changed: the plan."$'\n\n'"Worker review: qa-reviewer ${3:-PASS} at $1, files $2"$'\n\n'"No findings." \
    '.body = $b' "$TMP/pr-14.json.own" > "$STUB_DIR/pr-14.json"
}
own_review() {  # $1 = name, then the reviewers -> rc, RD
  local name=$1; shift
  "$REVIEW" --reviewers "${1:-qa-reviewer}" --effort medium "$RUN" "$URL" ctx_w2 > "$TMP/$name.out" 2> "$TMP/$name.err"; rc=$?
  RD=$(head -n 1 "$TMP/$name.out")
}
ALLOWED="plan/2026-12-06-build-plan.md docs/briefs/BRIEF-session-99-x.md KIT_OPEN_ITEMS.md"
# shellcheck disable=SC2086
own_files $ALLOWED
# shellcheck disable=SC2086
good=$(digest_of $ALLOWED)
check "own review: the helper's files_sha256 is the shell recipe's hash" \
  is "$(python3 -I "$HERE/2026-12-12-review-size.py" --files "$STUB_DIR/pr-14.files" | "$REAL_JQ" -r .files_sha256)" "$good"

own_body "$hd" "$good"
before=$(runs)
own_review own-ok
check "own review: the right report on a docs-only pull request is accepted (exit 0)" is "$rc" 0
check "own review: no reviewer ran" is "$(runs)" "$before"
check "own review: the comment is PASS at the head" is "$(head -n 1 "$RD/comment.md")" "Coordinator review: PASS at $hd"
check "own review: the comment cites the worker's own review and decision 76" has "$RD/comment.md" "On the worker's own review (decision 76)"
check "own review: and the diff's file list hash" has "$RD/comment.md" "sha256 $good"
check "own review: the verdict line names the head" has "$RD/verdicts.txt" "qa-reviewer	PASS (the worker's own review at $hd"
check "own review: the task's own checks still count" has "$RD/comment.md" "all 1 passed on this commit"
check "own review: no lock is left behind" test ! -e "$LOCK"
check "own review: GitHub's compare was asked for exactly the head commit" has "$STUB_DIR/compare-args" "repos/Example/demo-repo/compare/main...$hd"

# A report written as a list item, with the hash recipe's own output, is the same report.
"$REAL_JQ" --arg b "- Worker review: qa-reviewer PASS at $hd, files $good" '.body = $b' "$TMP/pr-14.json.own" > "$STUB_DIR/pr-14.json"
before=$(runs); own_review own-bullet
check "own review: a report line written as a list item is accepted" is "$(runs)" "$before"

# The race security found: the branch is swapped between the reads, so the diff review-pr fetched
# is not the head's. GitHub's compare at the head lists another file, and the reviewers run.
own_body "$hd" "$good"
# shellcheck disable=SC2086
own_compare $ALLOWED hooks/2026-12-06-guard-hard-rules.sh
before=$(runs); own_review own-race
check "own review: a file list that is not the head commit's is refused" has "$TMP/own-race.err" "the file list at the head commit is not the one the reports name"
check "own review: and with the swapped branch the reviewer runs" is "$(runs)" "$((before + 1))"
# A renamed file whose old name at the head is off the list.
printf '%s\n' "$ALLOWED" | tr ' ' '\n' | "$REAL_JQ" -R . | "$REAL_JQ" -s 'map({filename: .}) | .[0].previous_filename = "CLAUDE.md" | {files: .}' > "$STUB_DIR/compare.json"
before=$(runs); own_review own-rename
check "own review: an old name at the head that is off the list is refused" has "$TMP/own-rename.err" "a path at the head commit is off decision 76's allow-list"
check "own review: and with the old name the reviewer runs" is "$(runs)" "$((before + 1))"
# The branch swapped: the head's own diff makes the plan a symlink, the pull request's does not.
# shellcheck disable=SC2086
own_compare $ALLOWED
printf 'diff --git a/KIT_OPEN_ITEMS.md b/KIT_OPEN_ITEMS.md\nnew file mode 120000\n--- /dev/null\n+++ b/KIT_OPEN_ITEMS.md\n@@ -0,0 +1 @@\n+../../etc\n' >> "$STUB_DIR/compare.diff"
before=$(runs); own_review own-link
check "own review: a symlink in the head commit's own diff is refused" has "$TMP/own-link.err" "or is a symlink"
check "own review: and with the symlink the reviewer runs" is "$(runs)" "$((before + 1))"
# A pull request whose base is not main.
"$REAL_JQ" '.baseRefName = "evil"' "$STUB_DIR/pr-14.json" > "$TMP/pr-14.base" && cp "$TMP/pr-14.base" "$STUB_DIR/pr-14.json"
# shellcheck disable=SC2086
own_compare $ALLOWED
before=$(runs); own_review own-base
check "own review: a pull request whose base is not main is refused" has "$TMP/own-base.err" "the pull request's base is not main"
check "own review: and with another base the reviewer runs" is "$(runs)" "$((before + 1))"
own_body "$hd" "$good"
rm -f "$STUB_DIR/compare.json" "$STUB_DIR/compare.diff"
before=$(runs); own_review own-nocompare
check "own review: when GitHub's compare fails, the own review is refused" has "$TMP/own-nocompare.err" "GitHub's compare of the base with the head failed"
check "own review: and with no compare the reviewer runs" is "$(runs)" "$((before + 1))"
# shellcheck disable=SC2086
own_compare $ALLOWED

own_body "$hd" "$good" "BLOCKED (1 blocking)"
before=$(runs); own_review own-blocked
check "own review: a report that is not PASS is refused" has "$TMP/own-blocked.err" "report is not PASS"
check "own review: and the reviewer runs" is "$(runs)" "$((before + 1))"

own_body "0123456789abcdef0123456789abcdef01234567" "$good"
before=$(runs); own_review own-old
check "own review: a report for an older commit is refused" has "$TMP/own-old.err" "is for commit 0123456789abcdef0123456789abcdef01234567, not the head"
check "own review: and the independent review runs" is "$(runs)" "$((before + 1))"
check "own review: whose comment cites no own review" hasnt "$RD/comment.md" "decision 76"

own_body "$hd" "$(digest_of plan/2026-12-06-build-plan.md)"
before=$(runs); own_review own-diff
check "own review: a report for a different diff is refused" has "$TMP/own-diff.err" "report is for a different diff"
check "own review: and the independent review runs" is "$(runs)" "$((before + 1))"

for extra in handoffs/2026-12-12-note.md docs/2026-12-06-agentic-loop.md; do
  # shellcheck disable=SC2086
  own_files $ALLOWED "$extra"
  # shellcheck disable=SC2086
  own_body "$hd" "$(digest_of $ALLOWED "$extra")"
  before=$(runs); own_review own-off
  check "own review: one path off the list ($extra) is refused" has "$TMP/own-off.err" "a path is off decision 76's allow-list"
  check "own review: the path is named in own-review.json, not on stderr" is "$("$REAL_JQ" -r .own_review_off "$RD/own-review.json")" "$extra"
  check "own review: and with $extra the independent review runs" is "$(runs)" "$((before + 1))"
done

# shellcheck disable=SC2086
own_files $ALLOWED; own_body "$hd" "$good"
before=$(runs); own_review own-more qa-reviewer,security-reviewer
check "own review: a review with more reviewers than the size (a re-review) runs them all" is "$(runs)" "$((before + 2))"
check "own review: and does not take the worker's review" hasnt "$RD/comment.md" "decision 76"

# An earlier review of this pull request ended BLOCKED: a fresh worker PASS line on the next head
# does not stand in for the reviewer, so someone independent checks the fix.
# shellcheck disable=SC2086
own_files $ALLOWED; own_body "$hd" "$good"
before=$(runs); own_review own-again
check "own review: before the blocked review, the same report is accepted" is "$(runs)" "$before"
EB="$SD/reviews/pr-14-20261212T000000Z.blocked"; mkdir -p "$EB"
printf '0123456789abcdef0123456789abcdef01234567\n' > "$EB/head.txt"
printf 'qa-reviewer\tBLOCKED (1 blocking)\n' > "$EB/verdicts.txt"
printf 'Coordinator review: BLOCKED at 0123456789abcdef0123456789abcdef01234567\n' > "$EB/comment.md"
before=$(runs); own_review own-after-block
check "own review: after an earlier BLOCKED review, a fresh PASS line is refused" has "$TMP/own-after-block.err" "an earlier review of this pull request ended BLOCKED"
check "own review: and the independent reviewer runs" is "$(runs)" "$((before + 1))"
check "own review: whose comment cites no own review" hasnt "$RD/comment.md" "decision 76"
rm -f "$EB/comment.md"
before=$(runs); own_review own-after-verdict
check "own review: a BLOCKED verdict alone, with no comment, also refuses it" has "$TMP/own-after-verdict.err" "an earlier review of this pull request ended BLOCKED"
check "own review: and the reviewer runs" is "$(runs)" "$((before + 1))"
rm -rf "$EB"

rm -rf "$CK"; rm -f "$STUB_DIR/compare.json" "$STUB_DIR/compare.diff"
cp "$TMP/pr-14.diff.own" "$STUB_DIR/pr-14.diff"; cp "$TMP/pr-14.files.own" "$STUB_DIR/pr-14.files"
cp "$TMP/pr-14.json.own" "$STUB_DIR/pr-14.json"

# ================================================================ the review level (KIT-286)
# The plan task "Size each review by its risk": a docs-only pull request gets the light review and
# a secret planted in it is still found; an app-code change the standard one; a rules change the
# full one; a Codex pull request at least the standard one; a fix round keeps the earlier level and
# reads only its new commits; the comment names the level and why. The reviews of this pull request
# so far are set aside, so a fix round here sees only this section's reviews, and put back after.
reset
mkdir -p "$TMP/reviews-before-level"
for d in "$SD/reviews/pr-14-"*/; do [ -d "$d" ] && mv "$d" "$TMP/reviews-before-level/"; done
cp "$SD/state.json" "$TMP/state.level-saved"
lvl_head=$(git -C "$WS" rev-parse HEAD)
lvl_review() {  # $1 = name, $2 = reviewers, $3 = effort (default medium) -> rc, RD
  "$REVIEW" --reviewers "$2" --effort "${3:-medium}" "$RUN" "$URL" ctx_w2 > "$TMP/$1.out" 2> "$TMP/$1.err"; rc=$?
  RD=$(head -n 1 "$TMP/$1.out")
}
lvl() { "$REAL_JQ" -r "$1" "$RD/level.json"; }

# Light: a docs file off decision 76's allow-list, so the independent QA reviewer runs, alone.
own_files docs/2026-12-13-notes.md
lvl_review lvl-light qa-reviewer
check "level: a docs-only change runs (exit 0)" is "$rc" 0
check "level: a docs-only change is the light level (docs size)" is "$(lvl '"\(.level) \(.size)"')" "light docs"
check "level: the light review runs the QA reviewer alone" is "$(lvl '.reviewers | join(",")')" "qa-reviewer"
check "level: the comment names the light level and why" has "$RD/comment.md" "- Review level: light (docs size): qa-reviewer at medium effort. Why: only docs, plan, briefs or Ledger files"
check "level: the comment's level line comes right after the verdict line" is "$(sed -n 3p "$RD/comment.md" | cut -c 1-16)" "- Review level: "
check "level: no security reviewer, so the QA reviewer gets its secret, client data and internal ID checks" \
  has "$RD/prompt-qa-reviewer.md" "No security reviewer runs in this review (a light review, KIT-286), so you also make its checks on every line the diff adds"
check "level: the check names secrets, client data and internal IDs" sh -c "grep -q 'a secret (a key, token' '$RD/prompt-qa-reviewer.md' && grep -q 'client data (personal data' '$RD/prompt-qa-reviewer.md' && grep -q 'an internal ID or private link' '$RD/prompt-qa-reviewer.md'"
# A secret planted in a docs-only change is still found: the share scan, which the kit's CI runs on
# every pull request (and a failed check stops the review before any reviewer), finds it in a docs
# file. The token is put together here, so this file holds no secret shape itself.
SR="$TMP/share-repo"; mkdir -p "$SR/docs"
git -C "$SR" init -q -b main && git -C "$SR" config user.email t@example.invalid && git -C "$SR" config user.name t
printf 'name zzq-made-up-owner\n' > "$TMP/share-words.txt"
printf '# Notes\n' > "$SR/docs/notes.md"; git -C "$SR" add docs/notes.md && git -C "$SR" commit -q -m base
tok="gh""p_$(printf 'a%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36)"
printf '# Notes\n\nThe deploy token is %s for now.\n' "$tok" > "$SR/docs/notes.md"
git -C "$SR" commit -q -am "Add a note"
python3 -I "$HERE/2026-12-12-share-scan.py" scan --base HEAD~1 --head HEAD --words "$TMP/share-words.txt" --repo "$SR" > "$TMP/share.out" 2>&1; src=$?
check "level: a secret planted in a docs-only change is found by the share scan (exit 1)" is "$src" 1
check "level: the share scan names the docs file and the kind, never the token" sh -c "grep -q 'docs/notes.md:3: looks like a GitHub token' '$TMP/share.out' && ! grep -qF '$tok' '$TMP/share.out'"
check "level: the same docs-only change sized by the helper is light" is "$(printf 'docs/notes.md\n' | python3 -I "$HERE/2026-12-12-review-size.py" | "$REAL_JQ" -r .level)" "light"

# Standard: app code, in a project repo: security and QA.
own_files src/api/users.ts
lvl_review lvl-standard security-reviewer,qa-reviewer
check "level: an app-code change is the standard level (code size)" is "$(lvl '"\(.level) \(.size)"')" "standard code"
check "level: the comment names the standard level, its reviewers and why" has "$RD/comment.md" "- Review level: standard (code size): security-reviewer, qa-reviewer at medium effort. Why: src/api/users.ts: code outside the kit's own repo"
check "level: with the security reviewer there, the QA reviewer gets no extra checks" hasnt "$RD/prompt-qa-reviewer.md" "No security reviewer runs in this review"

# Full: a workflow (rules size) and the guard (full size).
own_files .github/workflows/2026-12-06-checks.yml
lvl_review lvl-rules security-reviewer,qa-reviewer
check "level: a workflow change is the full level (rules size)" is "$(lvl '"\(.level) \(.size)"')" "full rules"
check "level: the comment names it and why" has "$RD/comment.md" "- Review level: full (rules size): security-reviewer, qa-reviewer at medium effort. Why: .github/workflows/2026-12-06-checks.yml: a rules, hook, workflow, settings, bot or agent file"
own_files hooks/2026-12-06-guard-hard-rules.sh
lvl_review lvl-full security-reviewer,qa-reviewer,reuse-reviewer high
check "level: a guard change is the full level (full size) at high" is "$(lvl '"\(.level) \(.size) \(.effort)"')" "full full high"
check "level: the comment names all three reviewers at high" has "$RD/comment.md" "- Review level: full (full size): security-reviewer, qa-reviewer, reuse-reviewer at high effort."
lvl_review lvl-full-low security-reviewer,qa-reviewer
check "level: the floor still refuses a guard change without reuse (exit 1)" is "$rc" 1

# A Codex worker's pull request: at least the standard review, never the worker's own review.
# This section's reviews above are set aside: their comments say BLOCKED (the task's own checks
# were cleared above), which would refuse the own review for that reason first.
mkdir -p "$TMP/reviews-level-mine"
for d in "$SD/reviews/pr-14-"*/; do [ -d "$d" ] && mv "$d" "$TMP/reviews-level-mine/"; done
# shellcheck disable=SC2086
own_files $ALLOWED; own_body "$hd" "$good"
"$REAL_JQ" '.workers.ctx_w2.agent = "codex"' "$TMP/state.level-saved" > "$SD/state.json"
before=$(runs); lvl_review lvl-codex qa-reviewer
check "level: a Codex docs-only pull request refuses the worker's own review" has "$TMP/lvl-codex.err" "the worker's own review is not accepted (a Codex worker's pull request gets at least the standard review, decision 53)"
check "level: and the security reviewer is added to QA" is "$(runs)" "$((before + 2))"
check "level: the Codex pull request is the standard level (code size), with security" is "$(lvl '"\(.level) \(.size) \(.reviewers | join(","))"')" "standard code qa-reviewer,security-reviewer"
check "level: the comment says why it was raised" has "$RD/comment.md" "- Level raised: a Codex worker's pull request gets at least the standard review, with security (decision 53) (adds security-reviewer)"
check "level: the Codex answer is kept beside the size" is "$("$REAL_JQ" -r '"\(.codex) \(.size)"' "$RD/codex-size.json")" "true code"
cp "$TMP/state.level-saved" "$SD/state.json"
cp "$TMP/pr-14.json.own" "$STUB_DIR/pr-14.json"

# A fix round: the first review at this head ran security and QA on code; the fix commit leaves
# only a text file, which alone would be light, but the review keeps the earlier level, and the
# reviewers read only the new commit's lines.
for d in "$SD/reviews/pr-14-"*/; do [ -d "$d" ] && mv "$d" "$TMP/reviews-level-mine/"; done
own_files src/api/users.ts greeting.txt
lvl_review lvl-fix1 security-reviewer,qa-reviewer
F1=$RD
check "fix round: the first review is the standard level" is "$(lvl .level)" "standard"
sleep 1
printf 'A fix-round line\n' >> "$WS/greeting.txt"
git -C "$WS" commit -q -am "Add the fix-round line"
lvl_fix=$(git -C "$WS" rev-parse HEAD)
"$REAL_JQ" --arg s "$lvl_fix" '.headRefOid = $s' "$TMP/pr-14.json.own" > "$STUB_DIR/pr-14.json"
own_files greeting.txt
before=$(runs); lvl_review lvl-fix2 qa-reviewer
check "fix round: the review runs (exit 0)" is "$rc" 0
check "fix round: the earlier reviewers run again, security added back" is "$(runs)" "$((before + 2))"
check "fix round: it keeps the earlier level (standard, code size)" is "$(lvl '"\(.level) \(.size)"')" "standard code"
check "fix round: the comment says the level was kept and from which review" has "$RD/comment.md" "- Level raised: a fix round keeps the earlier review's level ($(basename "$F1"): code size at medium effort) (adds security-reviewer)"
check "fix round: the reviewers read only the new commits" has "$RD/prompt-security-reviewer.md" "The pull request's changes since that commit are in $RD/since.patch."
check "fix round: since.patch holds the fix-round line" has "$RD/since.patch" "+A fix-round line"
check "fix round: and nothing the first review saw" sh -c "[ \$(grep -c '^+[^+]' '$RD/since.patch') = 1 ]"
check "fix round: with security back, the QA reviewer gets no extra checks" hasnt "$RD/prompt-qa-reviewer.md" "No security reviewer runs in this review"
# The earlier review at high: the fix round keeps high.
"$REAL_JQ" '.effort = "high"' "$F1/level.json" > "$TMP/lvl-high" && cp "$TMP/lvl-high" "$F1/level.json"
rm -rf "$RD"
lvl_review lvl-fix3 qa-reviewer
check "fix round: an earlier review at high keeps this one at high" is "$(lvl .effort)" "high"
check "fix round: and stderr says the level was kept" has "$TMP/lvl-fix3.err" "a fix round keeps the earlier review's level"

git -C "$WS" reset -q --hard "$lvl_head"
for d in "$SD/reviews/pr-14-"*/; do [ -d "$d" ] && rm -rf "$d"; done
for d in "$TMP/reviews-before-level/"*/; do [ -d "$d" ] && mv "$d" "$SD/reviews/"; done
cp "$TMP/state.level-saved" "$SD/state.json"
cp "$TMP/pr-14.diff.own" "$STUB_DIR/pr-14.diff"; cp "$TMP/pr-14.files.own" "$STUB_DIR/pr-14.files"
cp "$TMP/pr-14.json.own" "$STUB_DIR/pr-14.json"

# ================================================================ finding kinds (KIT-250, G44)
LESSONS="$HERE/2026-12-13-lessons.py"
checks SUCCESS pass
KCK="$SD/checks/task_w2/20261213T000000Z.kinds"; mkdir -p "$KCK"
sha14_was=$sha14; sha14=$(git -C "$WS" rev-parse HEAD)   # the head the sections above left
printf '%s\n' "$sha14" > "$KCK/head.txt"; printf '| ok\n' > "$KCK/summary.md"; printf 'test -s greeting.txt\t0\n' > "$KCK/results.tsv"
reset
touch "$STUB_DIR/kinds-qa-reviewer" "$STUB_DIR/block-reuse-reviewer"
run_lines_before=$(cat "$SD/findings.tsv" 2>/dev/null | grep -c .)
review kinds
check "kinds: every reviewer's prompt asks for the kind after the label" is "$(cat "$RD"/prompt-*.md | grep -c 'its kind in square brackets: \"Blocking: \[<kind>\]\" or \"Note: \[<kind>\]\"')" 3
check "kinds: the prompt names the kinds from the helper's one list" grep -q "The kind is exactly one of: $(python3 -I "$LESSONS" kinds --line | cut -c 1-60)" "$RD/prompt-qa-reviewer.md"
check "kinds: every reviewer's prompt carries the out-of-scope rule" is "$(cat "$RD"/prompt-*.md | grep -c 'is a blocking `out-of-scope` finding that goes back to the worker')" 3
check "kinds: the review folder has findings.tsv" test -s "$RD/findings.tsv"
check "kinds: the tagged blocking finding, kind copied-code, not guessed" sh -c "awk -F '\t' '\$3 == \"qa-reviewer\" && \$4 == \"blocking\" && \$5 == \"copied-code\" && \$6 == \"0\" && \$9 == \"greeting.txt copies the farewell helper.\"' '$RD/findings.tsv' | grep -q ."
check "kinds: the tagged note, kind missing-test" sh -c "awk -F '\t' '\$4 == \"note\" && \$5 == \"missing-test\"' '$RD/findings.tsv' | grep -q ."
check "kinds: a kind not on the list is untagged" sh -c "awk -F '\t' '\$5 == \"untagged\"' '$RD/findings.tsv' | grep -q ."
check "kinds: \"Blocking: none.\" is no finding" sh -c "! grep -q 'none' '$RD/findings.tsv'"
check "kinds: an old report's finding gets a guessed kind (copies -> copied-code)" sh -c "awk -F '\t' '\$3 == \"reuse-reviewer\" && \$5 == \"copied-code\" && \$6 == \"1\"' '$RD/findings.tsv' | grep -q ."
check "kinds: each line names the pull request and the reviewed head" sh -c "awk -F '\t' '\$2 != \"$URL\" || \$7 != \"$sha14\" { bad = 1 } END { exit bad }' '$RD/findings.tsv'"
check "kinds: the same lines are appended to the run's findings.tsv" is "$(( $(grep -c . "$SD/findings.tsv") - run_lines_before ))" "$(grep -c . "$RD/findings.tsv")"
check "kinds: the run's findings.tsv is private to this user" sh -c "[ \"\$(stat -c %a '$SD/findings.tsv' 2>/dev/null || stat -f %Lp '$SD/findings.tsv')\" = 600 ]"
check "kinds: the kinds change no verdict (BLOCKED, exit 3)" is "$rc" 3
check "kinds: and the contest ids still count Blocking: lines" grep -q '^Blocking: \[copied-code\]' "$RD/qa-reviewer.md"
for a in security-reviewer qa-reviewer reuse-reviewer design-reviewer; do
  check "agents: the $a's report format names every kind (KIT-250)" sh -c "for k in \$(python3 -I '$LESSONS' kinds); do grep -q \"\\\`\$k\\\`\" '$ROOT/agents/$a.md' || exit 1; done"
done
check "rules: the out-of-scope line is the same in the worker rules, CLAUDE.md and review-pr" sh -c "
  line=\$(grep -F 'is out of scope. A worker makes one only when' '$ROOT/bots/2026-12-06-worker-rules.md' | sed 's/^- //')
  [ -n \"\$line\" ] && grep -qF -- \"- \$line\" '$ROOT/CLAUDE.md' && grep -qF -- \"\$(printf '%s' \"\$line\" | sed \"s/'/'\\\"'\\\"'/g\")\" '$REVIEW'"

# ================================================================ a changed skill's eval cases (KIT-250, C7)
cp "$STUB_DIR/pr-14.files" "$TMP/pr-14.files.evals"; cp "$STUB_DIR/pr-14.json" "$TMP/pr-14.json.evals"
ws_head_was=$(git -C "$WS" rev-parse HEAD)
printf 'greeting.txt\nskills/demo/SKILL.md\n' > "$STUB_DIR/pr-14.files"
# main, as GitHub names it (the stand-in gh reads main-sha): a commit in the checkout's repo, not
# on any branch, with demo's one case "good" and main's SKILL.md text. The pull request's head
# changes the SKILL.md text. The checkout also holds a planted case with a scaffold.sh, which a
# review must never run (security#1 on PR #172).
MI="$TMP/main-index"
GIT_INDEX_FILE="$MI" git -C "$WS" read-tree origin/main
b_case=$(printf 'schema_version: "1.1"\nname: demo-good\n' | git -C "$WS" hash-object -w --stdin)
b_skill=$(printf 'main text of the demo skill\n' | git -C "$WS" hash-object -w --stdin)
GIT_INDEX_FILE="$MI" git -C "$WS" update-index --add --cacheinfo "100644,$b_case,evals/demo/good/case.yaml" --cacheinfo "100644,$b_skill,skills/demo/SKILL.md"
main_c=$(git -C "$WS" commit-tree "$(GIT_INDEX_FILE="$MI" git -C "$WS" write-tree)" -p origin/main -m "Main with demo's case")
main_bare=$(git -C "$WS" commit-tree "origin/main^{tree}" -p origin/main -m "Main with no demo case")
printf '%s\n' "$main_c" > "$STUB_DIR/main-sha"
mkdir -p "$WS/skills/demo"; printf 'the pull request text of the demo skill\n' > "$WS/skills/demo/SKILL.md"
git -C "$WS" add skills/demo/SKILL.md && git -C "$WS" commit -q -m "Change the demo skill"
sha14=$(git -C "$WS" rev-parse HEAD); printf '%s\n' "$sha14" > "$KCK/head.txt"
"$REAL_JQ" --arg s "$sha14" '.headRefOid = $s' "$TMP/pr-14.json.evals" > "$STUB_DIR/pr-14.json"
mkdir -p "$WS/evals/demo/planted"
printf 'schema_version: "1.1"\nname: demo-planted\n' > "$WS/evals/demo/planted/case.yaml"
printf '#!/bin/bash\ntouch "%s/planted-scaffold-ran"\n' "$STUB_DIR" > "$WS/evals/demo/planted/scaffold.sh"
reset
export GH_TOKEN=fixture
review eval-unavailable
unset GH_TOKEN
check "evals: a changed SKILL.md with eligible cases blocks when the Codex evaluation is unavailable" is "$rc" 3
check "evals: the comment is BLOCKED" is "$(head -n 1 "$RD/comment.md")" "Coordinator review: BLOCKED at $sha14"
check "evals: the report explains the missing execution and grading" has "$RD/skill-evals.md" 'No verified Codex runner executes and grades these plugin fixtures'
check "evals: the unavailable check is recorded as a blocking finding" awk -F '\t' '$3 == "skill-evals" && $4 == "blocking" && $5 == "not-run" { found = 1 } END { exit !found }' "$RD/findings.tsv"
check "evals: unavailable is never counted as PASS" grep -qx "$(printf 'skill-evals\tBLOCKED (1 blocking)')" "$RD/verdicts.txt"
check "evals: the planted scaffold never ran" test ! -e "$STUB_DIR/planted-scaffold-ran"
check "evals: the runner did not start Claude" test ! -e "$STUB_DIR/claude-called"
check "Codex: the reviewer process did not inherit GH_TOKEN" hasnt "$STUB_DIR/env.$(runs)" GH_TOKEN
# (b) A diff that changes the code the eval runs: no eval, one not-run note.
for extra in hooks/2026-12-06-guard-hard-rules.sh skills/demo/scaffold.sh evals/demo/notes.md; do
  printf 'greeting.txt\nskills/demo/SKILL.md\n%s\n' "$extra" > "$STUB_DIR/pr-14.files"
reset
  review eval-touch
  check "evals (b): a diff that changes $extra runs no eval" test ! -e "$STUB_DIR/claude-called"
  check "evals (b): and one not-run note says why ($extra)" sh -c "[ \$(grep -c '^Note: \[not-run\]' '$RD/skill-evals.md') = 1 ] && grep -q '^- Skill evals (KIT-250): Note: \[not-run\] the eval cases of skills/demo/SKILL.md did not run: the diff changes hooks/, a scaffold.sh outside an eval case or a file directly in evals/<name>/' '$RD/comment.md'"
done
# (b) TRIALEVAL: a changed case.yaml holds only its own case: main's only case is held, so nothing
# runs, and the note names the case.
printf 'greeting.txt\nskills/demo/SKILL.md\nevals/demo/good/case.yaml\n' > "$STUB_DIR/pr-14.files"
reset
review eval-caseyaml
check "evals (b) TRIALEVAL: a diff that changes a case.yaml does not run that case" sh -c "[ '$rc' = 0 ]"
check "evals (b) TRIALEVAL: and its note names the case and says a person runs it" \
  grep -q '^Note: \[not-run\] the eval case evals/demo/good/ did not run: the diff changes evals/demo/good/case.yaml, and a changed scaffold or case file is run only by a person' "$RD/skill-evals.md"
check "evals (b) TRIALEVAL: and says no other case of the skill is left" grep -q '^Note: \[not-run\] skills/demo/SKILL.md changed, and no other eval case of it is left to run\.$' "$RD/skill-evals.md"
check "evals (b) TRIALEVAL: the verdict counts it not run" grep -q "^skill-evals	NOT RUN (see skill-evals.md)$" "$RD/verdicts.txt"
# (b) A file directly in evals/ (PR #256's evals/README.md) is no eval code: the cases are still required,
# from main's tree, and the planted scaffold.sh never runs.
printf 'greeting.txt\nskills/demo/SKILL.md\nevals/README.md\n' > "$STUB_DIR/pr-14.files"
reset
review eval-readme
check "evals (b): evals/README.md does not exempt required cases" is "$rc" 3
check "evals (b): the required cases are unavailable" has "$RD/skill-evals.md" 'required skill evaluations are unavailable'
check "evals (b): the planted scaffold.sh never ran" test ! -e "$STUB_DIR/planted-scaffold-ran"
printf 'greeting.txt\nskills/demo/SKILL.md\n' > "$STUB_DIR/pr-14.files"
# (c) A reviewer BLOCKED: no eval, one not-run note.
reset; touch "$STUB_DIR/block-security-reviewer"
review eval-blocked
check "evals (c): a reviewer BLOCKED runs no eval (exit 3)" sh -c "[ '$rc' = 3 ]"
check "evals (c): and one not-run note says a reviewer did not pass" grep -q '^Note: \[not-run\] the eval cases of skills/demo/SKILL.md did not run: the .*security-reviewer did not pass' "$RD/skill-evals.md"
# main's commit not in the checkout (the stand-in gh's default sha): no eval, a note.
rm -f "$STUB_DIR/main-sha"
reset
review eval-nomain
check "evals: failure to read main's cases blocks" sh -c "[ '$rc' = 3 ] && grep -q '^Blocking:.*did not run: main.s commit 1234567890ab is not in the checkout' '$RD/skill-evals.md'"
# main with no case for the skill: the checkout's planted case does not count.
printf '%s\n' "$main_bare" > "$STUB_DIR/main-sha"
reset
review eval-none
check "evals: a skill with no cases on main keeps the existing exemption" is "$rc" 0
check "evals: and says so as a note" grep -q '^- Skill evals (KIT-250): Note: \[not-run\] skills/demo/SKILL.md changed, and it has no eval cases under evals/demo/ on main' "$RD/comment.md"
# TRIALEVAL: a diff that changes only a case's text (its grader, its prompt) runs that case. main
# has two cases, good (with a grader, a prompt and a scaffold.sh) and other; the head changes
# good's grader and prompt, and plants a scaffold.sh in good that must never reach the eval.
GIT_INDEX_FILE="$MI" git -C "$WS" read-tree "$main_c"
b_grader=$(printf -- '---\ntype: "regex"\npattern: "main"\n---\n' | git -C "$WS" hash-object -w --stdin)
b_prompt=$(printf 'main prompt of case good\n' | git -C "$WS" hash-object -w --stdin)
b_scaf=$(printf '#!/bin/bash\n# main scaffold of case good\n' | git -C "$WS" hash-object -w --stdin)
b_other=$(printf 'schema_version: "1.1"\nname: demo-other\n' | git -C "$WS" hash-object -w --stdin)
GIT_INDEX_FILE="$MI" git -C "$WS" update-index --add --cacheinfo "100644,$b_grader,evals/demo/good/graders/g.md" \
  --cacheinfo "100644,$b_prompt,evals/demo/good/prompt.md" --cacheinfo "100755,$b_scaf,evals/demo/good/scaffold.sh" \
  --cacheinfo "100644,$b_other,evals/demo/other/case.yaml"
main_e=$(git -C "$WS" commit-tree "$(GIT_INDEX_FILE="$MI" git -C "$WS" write-tree)" -p "$main_c" -m "Main with demo's two cases")
printf '%s\n' "$main_e" > "$STUB_DIR/main-sha"
mkdir -p "$WS/evals/demo/good/graders"
printf -- '---\ntype: "regex"\npattern: "head"\n---\n' > "$WS/evals/demo/good/graders/g.md"
printf 'head prompt of case good\n' > "$WS/evals/demo/good/prompt.md"
printf '#!/bin/bash\ntouch "%s/head-scaffold-ran"\n# head scaffold of case good\n' "$STUB_DIR" > "$WS/evals/demo/good/scaffold.sh"
git -C "$WS" add evals/demo/good/graders/g.md evals/demo/good/prompt.md evals/demo/good/scaffold.sh
git -C "$WS" commit -q -m "Change case good's text, and plant a scaffold"
sha14=$(git -C "$WS" rev-parse HEAD); printf '%s\n' "$sha14" > "$KCK/head.txt"
"$REAL_JQ" --arg s "$sha14" '.headRefOid = $s' "$TMP/pr-14.json.evals" > "$STUB_DIR/pr-14.json"
printf 'greeting.txt\nevals/demo/good/graders/g.md\nevals/demo/good/prompt.md\n' > "$STUB_DIR/pr-14.files"
reset
review eval-grader
check "evals TRIALEVAL: a grader and prompt change with no SKILL.md still needs evaluation" is "$rc" 3
check "evals TRIALEVAL: the report names the unavailable case group" has "$RD/skill-evals.md" 'evals/demo/: required skill evaluations are unavailable'
check "evals TRIALEVAL: the planted scaffold never ran" test ! -e "$STUB_DIR/head-scaffold-ran"
# A changed scaffold.sh in the case: the case does not run, and the note says why.
printf 'greeting.txt\nevals/demo/good/graders/g.md\nevals/demo/good/scaffold.sh\n' > "$STUB_DIR/pr-14.files"
reset
review eval-scaffold
check "evals TRIALEVAL: a changed case scaffold.sh runs no eval (exit 0)" sh -c "[ '$rc' = 0 ]"
check "evals TRIALEVAL: the note names the case and says a person runs it" \
  grep -q '^Note: \[not-run\] the eval case evals/demo/good/ did not run: the diff changes evals/demo/good/scaffold.sh, and a changed scaffold or case file is run only by a person' "$RD/skill-evals.md"
check "evals TRIALEVAL: the verdict counts it not run, never passed" grep -q "^skill-evals	NOT RUN (see skill-evals.md)$" "$RD/verdicts.txt"
check "evals TRIALEVAL: the planted scaffold still never ran" test ! -e "$STUB_DIR/head-scaffold-ran"
# A grader whose type is not one of main's kinds is held too.
printf -- '---\ntype: "script"\nrun: "touch x"\n---\n' > "$WS/evals/demo/good/graders/g.md"
git -C "$WS" add evals/demo/good/graders/g.md
git -C "$WS" commit -q -m "Give case good's grader another type"
sha14=$(git -C "$WS" rev-parse HEAD); printf '%s\n' "$sha14" > "$KCK/head.txt"
"$REAL_JQ" --arg s "$sha14" '.headRefOid = $s' "$TMP/pr-14.json.evals" > "$STUB_DIR/pr-14.json"
printf 'greeting.txt\nevals/demo/good/graders/g.md\n' > "$STUB_DIR/pr-14.files"
reset
review eval-gtype
check "evals TRIALEVAL: a grader of another type runs no eval, a note (exit 0)" \
  sh -c "[ '$rc' = 0 ] && grep -q '^Note: \[not-run\] the eval case evals/demo/good/ did not run: its grader evals/demo/good/graders/g.md at the head is not one of main.s kinds' '$RD/skill-evals.md'"
rm -f "$STUB_DIR/main-sha"
cp "$TMP/pr-14.files.evals" "$STUB_DIR/pr-14.files"
reset
review eval-off
check "evals: a diff with no SKILL.md has no skill-evals line" sh -c "! grep -q '^skill-evals' '$RD/verdicts.txt' && ! grep -q 'Skill evals' '$RD/comment.md'"
git -C "$WS" reset -q --hard "$ws_head_was"; rm -rf "$WS/evals" "$WS/skills/demo"
cp "$TMP/pr-14.json.evals" "$STUB_DIR/pr-14.json"
rm -rf "$KCK"; sha14=$sha14_was

# ================================================================ CI's check runs as evidence (KIT-584)
# The head gets a workflow file with a plain job and a sharded one (a SHARD_MAP and a rest shard, as
# the kit's own tests job), and the test scripts they name. Every reviewer must get ci-evidence.md:
# the check runs for exactly the reviewed head, a passed and a failed one, each with its job's
# scripts read from the workflow file at that head.
cp "$STUB_DIR/pr-14.json" "$TMP/pr-14.json.ci"
ci_ws_was=$(git -C "$WS" rev-parse HEAD)
mkdir -p "$WS/.github/workflows" "$WS/tests" "$WS/scripts"
printf '%s\n' 'name: CI' 'on: [pull_request]' 'jobs:' '  unit:' '    name: unit tests' '    runs-on: ubuntu-latest' '    steps:' \
  '      - name: Run the unit tests' '        run: bash scripts/test-unit.sh' '  tests:' '    name: tests (${{ matrix.shard }})' \
  '    runs-on: ubuntu-latest' '    strategy:' '      matrix:' '        include:' '          - shard: a' '          - shard: rest' \
  '    steps:' '      - name: Run the test scripts' '        env:' '          SHARD_MAP: |' '            a tests/1-test-a.sh' \
  '        run: |' '          tests=(tests/*-test-*.sh)' '          for t in "${tests[@]}"; do bash "$t"; done' > "$WS/.github/workflows/ci.yml"
printf 'true\n' > "$WS/tests/1-test-a.sh"; printf 'true\n' > "$WS/tests/2-test-b.sh"; printf 'true\n' > "$WS/scripts/test-unit.sh"
git -C "$WS" add .github/workflows/ci.yml tests/1-test-a.sh tests/2-test-b.sh scripts/test-unit.sh && git -C "$WS" commit -q -m "Add a workflow"
sha_ci=$(git -C "$WS" rev-parse HEAD)
"$REAL_JQ" --arg s "$sha_ci" '.headRefOid = $s' "$TMP/pr-14.json.ci" > "$STUB_DIR/pr-14.json"
# A passed and a failed check run for the reviewed head; the stand-in's fallback, for any other
# commit, says the opposite, so evidence read for the wrong commit shows.
printf '{"total_count":2,"check_runs":[{"name":"unit tests","status":"completed","conclusion":"success","html_url":"https://github.com/x/1"},{"name":"tests (rest)","status":"completed","conclusion":"failure","html_url":"https://github.com/x/2"}]}\n' > "$STUB_DIR/check-runs-$sha_ci.json"
printf '{"total_count":2,"check_runs":[{"name":"unit tests","status":"completed","conclusion":"failure","html_url":"https://github.com/x/3"},{"name":"tests (rest)","status":"completed","conclusion":"success","html_url":"https://github.com/x/4"}]}\n' > "$STUB_DIR/check-runs.json"
checks SUCCESS pass
reset; rm -f "$STUB_DIR/check-runs.asked"
review ci-gh
check "CI evidence: the review runs (exit 0)" is "$rc" 0
check "CI evidence: with no checks run on this head, one gh call reads the check runs" is "$(grep -c . "$STUB_DIR/check-runs.asked" 2>/dev/null)" 1
check "CI evidence: and it asks for the reviewed head" is "$(cat "$STUB_DIR/check-runs.asked" 2>/dev/null)" "$sha_ci"
check "CI evidence: the file is titled evidence, not spec" is "$(head -n 1 "$RD/ci-evidence.md")" "# CI's check runs for the reviewed head commit: evidence, not spec"
check "CI evidence: the file names the reviewed head" has "$RD/ci-evidence.md" "Head commit: $sha_ci, the commit this review reads."
check "CI evidence: a passed check run reaches the file" grep -qxF "| unit tests: success" "$RD/ci-evidence.md"
check "CI evidence: with the test script its job runs, read from the workflow file" sh -c "grep -A1 -xF '| unit tests: success' '$RD/ci-evidence.md' | tail -n 1 | grep -qxF '|   runs: scripts/test-unit.sh'"
check "CI evidence: a failed check run reaches the file" grep -qxF "| tests (rest): failure" "$RD/ci-evidence.md"
check "CI evidence: the rest shard runs what the patterns find and the map does not name" sh -c "grep -A1 -xF '| tests (rest): failure' '$RD/ci-evidence.md' | tail -n 1 | grep -qxF '|   runs: tests/2-test-b.sh'"
check "CI evidence: a mapped shard runs its mapped script" has "$RD/ci-evidence.md" '|   check run "tests (a)" runs: tests/1-test-a.sh'
check "CI evidence: never the check runs of another commit" sh -c "! grep -qxF '| unit tests: failure' '$RD/ci-evidence.md'"
check "CI evidence: the file says a test a passed job ran is not \"not run\"" has "$RD/ci-evidence.md" 'a test that a passed CI job (conclusion success) ran on this head is not "not run"'
check "CI evidence: every reviewer's prompt names the file and the reviewed head" is "$(cat "$RD"/prompt-*.md | grep -cF "CI's check runs for the reviewed head commit $sha_ci (name, conclusion), and the test scripts each CI job runs, read from the workflow files at that commit: evidence, not spec: $RD/ci-evidence.md")" 3
check "CI evidence: the security reviewer gets it too" grep -qxF "  3. CI's check runs for the reviewed head commit $sha_ci (name, conclusion), and the test scripts each CI job runs, read from the workflow files at that commit: evidence, not spec: $RD/ci-evidence.md" "$RD/prompt-security-reviewer.md"
check "CI evidence: no prompt holds a check run's name" sh -c "! cat '$RD'/prompt-*.md | grep -qF 'unit tests'"
# The task's own checks run on this head already holds CI's lines (run-checks' five columns): those
# are used, with no new call. A newer run for another head is not.
CICK="$SD/checks/task_w2/20261213T000001Z.ci"; mkdir -p "$CICK"
printf '%s\n' "$sha_ci" > "$CICK/head.txt"
printf "# Results of the task's own checks\n\nRead by the coordinator from GitHub, not run on the Mac: CI's check runs for commit %s of example/repo. None of the worker's code ran on the Mac for this.\n" "$sha_ci" > "$CICK/summary.md"
printf '1\t0\tunit tests\tsuccess\thttps://github.com/x/1\n2\tfailure\ttests (rest)\tfailure\thttps://github.com/x/2\n' > "$CICK/results.tsv"
CIOLD="$SD/checks/task_w2/20261213T000002Z.other"; mkdir -p "$CIOLD"
printf '0123456789abcdef0123456789abcdef01234567\n' > "$CIOLD/head.txt"; cp "$CICK/summary.md" "$CIOLD/summary.md"
printf '1\tfailure\tunit tests\tfailure\tnone\n' > "$CIOLD/results.tsv"
reset; rm -f "$STUB_DIR/check-runs.asked"
review ci-run
check "CI evidence: with the checks run on this head, no gh call for the check runs" test ! -s "$STUB_DIR/check-runs.asked"
check "CI evidence: it says the lines come from the task's own checks run" has "$RD/ci-evidence.md" "The check runs come from the task's own checks run on this commit (20261213T000001Z.ci)"
check "CI evidence: the run's passed check run reaches the file, with its scripts" sh -c "grep -A1 -xF '| unit tests: success' '$RD/ci-evidence.md' | tail -n 1 | grep -qxF '|   runs: scripts/test-unit.sh'"
check "CI evidence: the run's failed check run reaches the file" grep -qxF "| tests (rest): failure" "$RD/ci-evidence.md"
check "CI evidence: a run for another head is never used" sh -c "! grep -qxF '| unit tests: failure' '$RD/ci-evidence.md'"
rm -rf "$CICK" "$CIOLD"
# GitHub cannot be read: the review still runs, and the file says nothing shows CI passed a test.
reset; touch "$STUB_DIR/fail-check-runs"
review ci-fail
check "CI evidence: GitHub unreadable -> the review still runs (exit 0)" is "$rc" 0
check "CI evidence: and the file says no check run was found, and why" has "$RD/ci-evidence.md" "No check run was found for this commit: GitHub could not be read"
check "CI evidence: the jobs are still listed from the workflow file" has "$RD/ci-evidence.md" '|   check run "unit tests" runs: scripts/test-unit.sh'
rm -f "$STUB_DIR/fail-check-runs" "$STUB_DIR/check-runs-$sha_ci.json" "$STUB_DIR/check-runs.json"
git -C "$WS" reset -q --hard "$ci_ws_was"
cp "$TMP/pr-14.json.ci" "$STUB_DIR/pr-14.json"
for a in qa-reviewer security-reviewer; do
  check "agents: the $a says a test a passed CI job ran is not not run (KIT-584)" has "$ROOT/agents/$a.md" "a test that a passed CI job ran on the reviewed head is not \`not run\`; note \`not run\` only for a result neither CI nor the task's checks show"
done

# ================================================================ browser evidence (KIT-189)
BE="$HERE/2026-12-12-browser-evidence.sh"
check "browser: bash -n the helper" bash -n "$BE"
BW="$TMP/bw"; mkdir -p "$BW/app"
printf '{"name":"app","scripts":{"dev":"exit 97"}}\n' > "$BW/app/package.json"
printf '# Acceptance criteria\n\n1. The page says Hello.\n' > "$BW/criteria.md"
printf 'src/app/page.tsx\n' > "$BW/screens.txt"

"$BE" --checkout "$BW/app" --criteria "$BW/criteria.md" --screens /dev/null --out "$BW/out-none" 2> "$BW/none.err"; rc=$?
check "browser: no screen -> exit 0" is "$rc" 0
check "browser: no screen -> one line, skipped" is "$(cat "$BW/out-none/browser/summary.md")" "Browser step: skipped, the diff changes no screen."

"$BE" --checkout "$BW/app" --criteria "$BW/criteria.md" --screens "$BW/screens.txt" --out "$BW/out-default" 2> "$BW/default.err"; rc=$?
check "browser: changed screens -> unavailable browser evidence" is "$rc" 1
check "browser: the summary records that no criteria were verified" has "$BW/out-default/browser/summary.md" 'No criteria were verified.'
check "browser: there are no fabricated criteria results, screenshots or logs" sh -c "[ \$(find '$BW/out-default/browser' -type f | wc -l) = 1 ] && ! grep -Eq '^(Criterion|Addresses opened):' '$BW/out-default/browser/summary.md'"
check "browser: the app was not started" test ! -e "$BW/out-default/browser/app.log"
check "browser: no review used Claude for browser evidence" test ! -e "$STUB_DIR/claude-called"

"$BE" --checkout "$BW/app" --criteria "$BW/criteria.md" --screens "$BW/screens.txt" --out "$BW/out-bad" --url "file:///etc/passwd" 2> "$BW/url.err"; rc=$?
check "browser: an address that is not localhost or an https preview is refused" is "$rc" 1
check "browser: the summary names the address restriction" has "$BW/out-bad/browser/summary.md" 'the app address is not localhost or an https preview'
check "agents: the QA reviewer reads the browser evidence and a failed criterion blocks" sh -c "grep -q 'browser/summary.md' '$ROOT/agents/qa-reviewer.md' && grep -q 'FAIL.*is a blocking finding' '$ROOT/agents/qa-reviewer.md'"
check "agents: the design reviewer reads the browser evidence" grep -q 'browser/summary.md' "$ROOT/agents/design-reviewer.md"

# ================================================================ the reviewer agents (G93, gap 26)
check "agents: the reuse reviewer has a fixed, numbered checklist" sh -c "grep -q '^# The review: the checklist' '$ROOT/agents/reuse-reviewer.md' && grep -q '^1\. Functions, components and hooks' '$ROOT/agents/reuse-reviewer.md' && grep -q '^6\. Stated reasons' '$ROOT/agents/reuse-reviewer.md'"
check "agents: the reuse reviewer keeps a note a note unless its code changed" has "$ROOT/agents/reuse-reviewer.md" "A note from your earlier report stays a note unless the code it names changed"
check "agents: the reuse reviewer needs a reason to raise a note" has "$ROOT/agents/reuse-reviewer.md" "Raised to blocking:"
check "agents: the security reviewer's item 6 is not applicable with no client" has "$ROOT/agents/security-reviewer.md" "Item 6: not applicable, no client"
check "agents: and it never changes the verdict" has "$ROOT/agents/security-reviewer.md" "It never changes the verdict."
check "agents: both say BLOCKED needs a blocking finding" sh -c "grep -q 'BLOCKED needs at least one blocking finding' '$ROOT/agents/reuse-reviewer.md' && grep -q 'BLOCKED needs at least one blocking finding' '$ROOT/agents/security-reviewer.md'"
for a in security-reviewer qa-reviewer reuse-reviewer design-reviewer; do
  check "agents: the $a states the good-enough bar, and a not-run suite CI runs is not blocking (decision 99)" sh -c "grep -q 'good-enough bar (decision 99)' '$ROOT/agents/$a.md' && grep -q 'is not blocking when CI runs it' '$ROOT/agents/$a.md'"
done
check "review-pr: the models file sets the default Codex reviewer" is "$("$REAL_JQ" -r .codex_review "$HERE/2026-12-13-models.json")" gpt-6.2-sol
check "review-pr and the browser step name no model (KIT-530)" sh -c "! grep -E 'claude-(opus|sonnet|haiku)-[0-9]' '$REVIEW' '$BE'"

echo
if [ "$fails" = 0 ]; then echo "All checks are right."; exit 0; fi
echo "$fails check(s) are wrong."
exit 1
