#!/bin/bash
# Test for the handoff skill's mode "coordinator restart" (KIT-225, the wave 0 pass's W0-1, W0-5,
# W0-6, W0-7, W0-9 and W0-15). It reads the skill's text and the files that repeat its fallback,
# and checks that usage.py still has the one builder step 2 names. It runs nothing else.
# Prints one line per check:  OK|WRONG | check
# Exits 1 if any check is wrong. Run it from anywhere:
#   bash skills/handoff/2026-12-12-test-handoff.sh

HERE=$(cd "$(dirname "$0")" && pwd -P)
ROOT=$(cd "$HERE/../.." && pwd -P)
SKILL="$HERE/SKILL.md"
RESTORE="$ROOT/skills/restore-sessions/SKILL.md"
LOOP="$ROOT/docs/2026-12-06-agentic-loop.md"
USAGE="$ROOT/skills/coordinate/2026-12-08-usage.py"
START="$ROOT/CLAUDE.md"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-handoff-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT

fails=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then echo "OK    | $name"; else echo "WRONG | $name"; fails=$((fails + 1)); fi
}
has() { grep -qF -- "$2" "$1"; }      # has <file> <fixed text>
lacks() { ! grep -qF -- "$2" "$1"; }  # lacks <file> <fixed text>

for f in "$SKILL" "$RESTORE" "$LOOP" "$USAGE" "$START"; do
  [ -f "$f" ] || { echo "WRONG | missing file: $f"; exit 1; }
done

# The restart section alone: from "# Mode: coordinator restart" to the next top-level heading.
R="$TMP/restart.md"
awk '/^# Mode: coordinator restart/{f=1; print; next} f && /^# /{exit} f' "$SKILL" > "$R"
check "the restart section is found and not empty" test -s "$R"
# Decision 115: the new tab starts already bound. Read the note before handling messages.
S3="$TMP/step3.md"
awk '/^\*\*3\. The fresh session/{f=1} /^\*\*4\. /{exit} f' "$R" > "$S3"
check "the fresh session's first step is reading the note" has "$S3" '1. Read the note its first prompt named'
check "verify the binding after the note" has "$S3" '2. Verify `orca orchestration run-current --json`'
check "resume mail under the round lock" has "$S3" 'under the round lock, using the saved cursor'
check "a successor never drains mail before taking the lock" lacks "$S3" 'orca orchestration check'
check "compare the note with current state" has "$S3" '3. Compare the note against the sources'
# Step 4 alone (the outgoing coordinator closes itself).
S4="$TMP/step4.md"
awk '/^\*\*4\. The outgoing coordinator closes itself\*\*/{f=1} f' "$R" > "$S4"
check "step 4 (the outgoing coordinator closes itself) is found" test -s "$S4"

# The new tab binds before the provider starts, without a separate identity check.
check "bind before Claude starts" has "$R" 'orca orchestration run-use --id <run id> && CLAUDE_CONFIG_DIR='
check "Codex uses the bound command builder" has "$R" 'start-terminal --coordinator --agent codex --bind <run id> --note "<note path>"'
check "the session starts only after binding" has "$R" 'starts the session only after the bind succeeds'
check "no terminal inspection" lacks "$R" 'orca terminal show'
check "no environment handle comparison" lacks "$R" 'ORCA_TERMINAL_HANDLE'
check "no handover log proof" lacks "$S3" 'handover:'
check "successor reports the completed handover" has "$S3" 'orca orchestration reply --id <handover message id>'
check "the outgoing tab cannot reply after binding" has "$R" 'Never reply to the handover request from the old tab'
check "only the orchestrator asks on the item" has "$R" 'never also in chat'
check "the loop uses the item for one notification" has "$LOOP" 'orca bot item set <n> --expected-version <v> --status needs-you --ask'
check "no owner confirmation to close" has "$S4" 'No owner confirmation or reply is needed'
check "W0-5: the note's index records the successor's handle too" has "$R" "the successor's tab: its handle, added after the start"
check "the new session does not bind a second time" lacks "$S3" 'run-use'
check "close only the outgoing tab" has "$S4" 'orca terminal close --terminal <its own handle>'
check "Orca supplies this session's handle" has "$S4" 'Use only the handle Orca provides for this session'
check "never guess the handle by title" has "$S4" 'never one found by title in `orca terminal list`'
check "a missing handle leaves the tab open" has "$S4" 'If unavailable, leave the tab open.'

# The consumer_fenced wording: a condition the outgoing session can check.
check "fenced: the old tab reads its own run" has "$R" 'Check `orca orchestration run-current --json` in the outgoing tab.'
check "fenced: no step waits for check to answer consumer_fenced" lacks "$R" 'check` answers `consumer_fenced`'
check "fenced: the loop doc does not wait for check to answer consumer_fenced" lacks "$LOOP" 'check` answers `consumer_fenced'
check "the loop doc requires run-current showing no run" has "$LOOP" 'closes only its own tab once `orca orchestration run-current --json` shows no run'
check "fenced: root CLAUDE.md does not wait for check to answer consumer_fenced" lacks "$ROOT/CLAUDE.md" 'check` answers `consumer_fenced'
check "the root rules require run-current showing no run" has "$ROOT/CLAUDE.md" 'closes its own tab once `orca orchestration run-current --json` shows no run'
check "fenced: step 4's test is run-current showing no run" has "$S4" '`orca orchestration run-current --json` shows no run'
for f in "$R" "$LOOP" "$ROOT/CLAUDE.md"; do
  check "no takeover receipt in ${f##*/}" lacks "$f" 'takeover:'
done
check "still the coordinator means never close itself" has "$S4" 'If `run-current` still shows the run, it never closes itself.'

# W0-1's restart line: the run's state names this repo.
check "W0-1: the successor checks the run's repo" has "$R" '2026-12-06-round-state.py get <run id> repo'
check "W0-1: and reports a mismatch" has "$R" 'report the mismatch'

# W0-6: watchers and Monitors by their full command.
check "W0-6: the note's index names the watcher by its full path" has "$R" '`<plugin root>/skills/watch-workers/2026-12-06-watch-workers.sh --watch --run <run id>`'
check "W0-6: every watch-workers command (with arguments) is written by its full path" sh -c "! grep -o '\`[^\`]*watch-workers\.sh [^\`]*\`' '$R' | grep -vqF '<plugin root>/skills/watch-workers/2026-12-06-watch-workers.sh'"

# W0-7: a session on an older kit uses the fallback once.
check "W0-7: a guard can refuse the bound start" has "$R" "guard refuses the command"
check "W0-7: such a session uses the fallback for that one restart" has "$R" 'it uses the fallback above for that one restart'
check "W0-7: the same after a later guard change to the handover rules" has "$R" 'The same holds once after any later guard change to the handover rules'
check "startup reads the queue" has "$START" 'KIT_OPEN_ITEMS.md'
check "startup reads build status" has "$START" 'docs/KIT_BUILD_STATUS.md'
check "a missing handoff is allowed" has "$SKILL" "If neither exists, follow project startup rules"
check "the successor reads the note" has "$S3" 'Read the note its first prompt named'

# W0-9: every fallback bind says where to type it.
for f in "$SKILL" "$RESTORE" "$LOOP"; do
  n=$(grep -cF -- '! orca orchestration run-use' "$f")
  w=$(grep -F -- '! orca orchestration run-use' "$f" | grep -cF "Claude's own input line")
  check "W0-9: every line giving the typed bind says where to type it: ${f#"$ROOT"/} ($w of $n)" sh -c "[ $n -gt 0 ] && [ $n = $w ]"
done
check "W0-9: the restart says the line starts with !" has "$R" 'as one line starting with `!`'

# W0-15: one builder for the coordinator's start command.
check "W0-15: step 2 builds its command with usage.py start-terminal --coordinator --bind" has "$R" '2026-12-08-usage.py start-terminal --account '"'"'<account>'"'"' --workspace <main checkout> --title coordinator --coordinator --bind <run id> --note <note path>'
check "W0-15: the printed line is run copied out in full" has "$R" 'copied out in full as the whole command'
check "W0-15: usage.py has --bind and --note" sh -c "grep -qF '\"--bind\"' '$USAGE' && grep -qF '\"--note\"' '$USAGE'"
check "W0-15: usage.py's coordinator start runs no orca (prints the line)" has "$USAGE" 'def coordinator_start_line('

echo
if [ "$fails" -eq 0 ]; then echo "All checks passed."; else echo "$fails check(s) WRONG."; exit 1; fi
