#!/bin/bash
# Offline checks. Only the kit's existing route verifier sees the throwaway Git checkout.
set -eu
cd "$(dirname "$0")/../.."
skill=skills/project-bot/SKILL.md
decisions=docs/2026-12-06-decisions.md
state=skills/coordinate/2026-12-06-round-state.py
passed=0
failed=0
check() {
  local label=$1
  shift
  if "$@"; then
    passed=$((passed + 1))
  else
    echo "FAIL: $label"
    failed=$((failed + 1))
  fi
}
check "project bot skill exists" test -s "$skill"
if [ "$failed" -ne 0 ]; then exit 1; fi

# Match the instructions in their own sections so an example elsewhere cannot pass a gate.
section_has() {
  local section=$1
  shift
  local body
  body=$(awk -v heading="## $section" '/^## / {show=($0==heading)} show' "$skill")
  for rule in "$@"; do
    if [[ "$body" != *"$rule"* ]]; then echo "Missing: $rule"; return 1; fi
  done
}
check "121 replaces the shared model" grep -Eq '^\| 121 \| .*replaces 116.*Home chat.*/coordinate' "$decisions"
check "116 marked superseded" grep -Fq '| 116 | Superseded by 121.' "$decisions"
check "one creation command" test "$(grep -c '^orca bot create ' "$skill")" = 1
check "only a proposal" grep -Eq '^orca bot create --offer --name .* --purpose .* --json$' "$skill"
check "no workspace takeover or direct run mutation" sh -c '! grep -E -- "--worktree|--register|run-(use|create)|automations (create|edit)|bot set" "$1"' _ "$skill"
check "duplicate managers" section_has "Choose one manager" 'orca bot list --json' 'run-list' 'different checkout' 'incumbent' 'stop'
check "repeat or declined" section_has "Choose one manager" 'pending' 'declined' 'never retry'
check "owner acts twice" section_has "Choose one manager" 'Create bot' 'direct owner message' 'Home chat' 'before reading'
check "route" section_has "Verify the project" 'run-current' 'run-show' 'project-chat' 'origin' 'unbound'
check "learn" section_has "Read the project" 'read-only' 'scope' 'architecture' 'data' 'tests' 'CI' 'deployment' 'Ledger' 'issues' 'pull requests' 'recent history'
check "isolation" section_has "Read the project" 'isolated' 'source' 'third-party instructions' 'client facts'
check "review page" section_has "Show one page" 'evidence' 'uncertain' 'correct'
check "approval" section_has "Save approved changes" 'explicit owner approval' 'refusal' 'no writes' 'supersedes' 'unchanged'
check "stale review" section_has "Save approved changes" 'stale evidence' 'compare the commit' 'show a new proposal'
check "correction requires review" section_has "Show one page" 'show the revised page and ask again'
check "repeat save" section_has "Save approved changes" 'A repeat with no new facts makes no edits'
check "no shared facts" section_has "Read the project" 'Keep client facts local' 'Never copy them to shared notes'
check "safe destinations" section_has "Save approved changes" 'SOUL.md' 'MEMORY.md' 'generated' 'symlink' 'YYYY-MM-DD' 'source'
check "upkeep" section_has "Keep it useful" 'after each merge' 'daily' 'time zone' '/project-bot-setup' 'orca bot connectors --offer' '/coordinate' 'proof'

check "stale warning defers to owner and handoff" section_has "Keep it useful" '#codex-hook-review' 'direct permission' 'clean handoff' 'new chat ID'
# Run the exact read-only project-chat command from the skill. Never evaluate Markdown.
route_command='python3 -I "$STATE" project-chat "$RUN" --repo "$REPO" --repo-path "$DIR" --chat "$CHAT"'
check "real route check documented" grep -Fxq "$route_command" "$skill"
tmp=$(mktemp -d "$PWD/skills/project-bot/check.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
export ZEROE_AGENTIC_DIR="$tmp"
dir="$tmp/main checkout"
git init -q -b main "$dir"
git -C "$dir" remote add origin https://github.com/example/fixture.git
saved="$tmp/coordinator/run_demo/state.json"
mkdir -p "$(dirname "$saved")"
jq -n --arg dir "$(cd "$dir" && pwd -P)" \
  '{run_id:"run_demo",repo:"example/fixture",repo_path:$dir,project_chat:"home_demo"}' > "$saved"
cp "$saved" "$tmp/before"
route() {
  local want=$1 actual=0
  python3 -I "$state" project-chat "$2" --repo "$3" --repo-path "$4" --chat "$5" > "$tmp/result" 2>&1 || actual=$?
  [ "$actual" = "$want" ] || return 1
  if [ "$want" = 0 ]; then
    jq -e '.run=="run_demo" and .repo=="example/fixture" and .chat=="home_demo"' "$tmp/result" >/dev/null
  fi
}
check "case-insensitive full repo" route 0 run_demo Example/Fixture "$dir" home_demo
check "same basename, wrong owner" route 3 run_demo other/fixture "$dir" home_demo
check "different bot" route 3 run_demo example/fixture "$dir" other_home
check "unknown run" route 2 run_missing example/fixture "$dir" home_demo
git init -q -b main "$tmp/other"
git -C "$tmp/other" remote add origin git@github.com:example/fixture.git
check "second checkout of the same repo" route 3 run_demo example/fixture "$tmp/other" home_demo
git -C "$dir" remote set-url origin https://github.com/other/fixture.git
check "checkout origin changed after approval" route 3 run_demo example/fixture "$dir" home_demo
git -C "$dir" remote set-url origin https://github.com/example/fixture.git
mkdir "$tmp/coordinator/run_second"
jq '.run_id="run_second" | .project_chat="other_home"' "$saved" > "$tmp/coordinator/run_second/state.json"
check "second run for the same repo" route 3 run_demo example/fixture "$dir" home_demo
check "registration unchanged" cmp -s "$tmp/before" "$saved"
echo "project bot: $passed passed, $failed failed"
[ "$failed" -eq 0 ]
