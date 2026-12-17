#!/bin/sh
# Tests the SessionStart hook 2026-12-06-core-rules.sh (KIT-195): the core rules are always there,
# and the /zeroe-start line shows until the marker under ~/.zeroe-agentic/ exists.
# Runs with a temp HOME it makes and removes.
HERE=$(cd "$(dirname "$0")" && pwd)
HOOK="$HERE/2026-12-06-core-rules.sh"
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; }
check() { if eval "$2"; then ok; else bad "$1"; fi; }
ctx() { /usr/bin/jq -r '.hookSpecificOutput.additionalContext' "$T/o.json"; }

# Marker absent: the rules and the line.
mkdir -p "$T/hm"
env -u ZEROE_AGENTIC_DIR HOME="$T/hm" bash "$HOOK" < /dev/null > "$T/o.json"; rc=$?
check "no marker: exit 0" '[ "$rc" = 0 ]'
check "no marker: valid SessionStart JSON" '[ "$(/usr/bin/jq -r .hookSpecificOutput.hookEventName "$T/o.json")" = SessionStart ]'
check "no marker: the core rules are there" 'ctx | grep -q "^5. If you don.t know, ask. Never guess. "'
check "no marker: the /zeroe-start line is there" 'ctx | grep -q "suggest the person types /zeroe-start"'
check "no marker: it is one line after the rules" '[ "$(ctx | wc -l | tr -d " ")" = 11 ]'
check "no marker: the hook wrote nothing in HOME" '[ -z "$(ls -A "$T/hm")" ]'

# Marker present: the rules only.
mkdir -p "$T/hm/.zeroe-agentic"
: > "$T/hm/.zeroe-agentic/zeroe-start-done"
env -u ZEROE_AGENTIC_DIR HOME="$T/hm" bash "$HOOK" < /dev/null > "$T/o.json"; rc=$?
check "marker: exit 0" '[ "$rc" = 0 ]'
check "marker: the core rules are there" 'ctx | grep -q "^1. Pull requests are the normal route into main"'
check "marker: the /zeroe-start line is gone" '! ctx | grep -q "zeroe-start"'
check "marker: the text ends with the safety and permissions rule" 'ctx | tail -n 1 | grep -q "^Keep installed hooks, plugins and managed settings active\."'

# KIT-521: the rules for using a kit skill first and for deciding and logging in the loop.
# The output still parses as the hook's JSON, with nothing else in it.
check "KIT-521: the output parses as JSON" '/usr/bin/jq -e . "$T/o.json" > /dev/null'
check "KIT-521: the JSON has only the hook's keys" '[ "$(/usr/bin/jq -c "[keys, (.hookSpecificOutput | keys)]" "$T/o.json")" = "[[\"hookSpecificOutput\"],[\"additionalContext\",\"hookEventName\"]]" ]'
check "KIT-521: the event is SessionStart" '[ "$(/usr/bin/jq -r .hookSpecificOutput.hookEventName "$T/o.json")" = SessionStart ]'
# Rules 1 to 4 stay word for word.
# jscpd:ignore-start: a literal fixture of the hook's rules 1 to 4, checked word for word.
cat > "$T/want.txt" <<'TEXT'
Zeroe core rules (zeroe-agentic plugin):
1. Pull requests are the normal route into main because CI runs there. Direct pushes to main are allowed. Never push to prod.
2. Workers stop at their open pull request. The coordinator runs merge-check.sh before each merge and uses a merge commit with --match-head-commit <full sha> when at least one GitHub check succeeds on that head and every other check succeeds or is skipped. The owner handles anything the merge check routes to them. The building agent runs its own reviews before the pull request, and the owner or coordinator can request more. No review authorizes a merge.
3. Workers and coordinators may open or refresh one release pull request from main into prod. Only a person merges it. Agents never merge it, enable auto-merge, push to prod or deploy. Never change a real database.
4. Never store a secret in a repo: no passwords, keys or tokens.
TEXT
# jscpd:ignore-end
ctx | head -n 5 > "$T/got.txt"
check "KIT-521: the title and rules 1 to 4 are word for word" 'cmp -s "$T/want.txt" "$T/got.txt"'
check "eight rules, numbered 1 to 8 in order" '[ "$(ctx | grep -o "^[0-9]*\." | tr -d "\n")" = "1.2.3.4.5.6.7.8." ]'
# Rule 5 still asks and never guesses, and points to the loop rule.
check "KIT-521: rule 5 still says ask and never guess" 'ctx | grep -q "^5. If you don.t know, ask. Never guess. In the loop, rule 7 says which questions you decide instead.$"'
# Rule 6: a kit skill first; if none fits, carry on in the chat and say so.
check "KIT-521: rule 6 checks the kit skills first" 'ctx | grep -q "^6. Check the zeroe-agentic skills first. If one fits the request, run it. If none does, carry on in the chat and say no kit skill covers it.$"'
# Rule 7: decide and log in the loop; the person's steps are never decided.
r7() { ctx | grep "^7. "; }
check "KIT-521: rule 7 is for the loop, under decision 32" 'r7 | grep -q "^7. In the loop (an Orca worker or the coordinator), autonomy is on (decision 32). "'
check "KIT-521: rule 7 decides, logs and keeps building" 'r7 | grep -q "Decide product and build questions yourself and keep building. Log the question, the options, the choice, the reason and how to undo it. The coordinator lists every decision in the owner.s next summary."'
check "KIT-521: rule 7 names the Ledger OQ entry" 'r7 | grep -q "OQ entry in the open items, marked \"decided by the project manager\""'
for step in "merging a workflow change the merge check sends to a person" "releasing to production" "spending money" "customer data" "sign-ins" "machine permissions"; do
  check "KIT-521: rule 7 never decides: $step" 'r7 | grep -q "Never decide what stays with a person:.*$step"'
done
check "KIT-521: rule 7 asks for the person's steps" 'r7 | grep -q "Ask for those.$"'
check "decision 115 keeps installed protections active" 'ctx | grep -Fq "Keep installed hooks, plugins and managed settings active."'
check "decision 115 reserves sudo and outside writes" 'ctx | grep -Fq "Never use sudo, force-push or rewrite shared history." && ctx | grep -Fq "Get the owner'\''s approval for changes outside the repository or the run'\''s state folder."'

# Check each safeguard on rule 8 itself. Rules 2 and 3 share some of its wording.
ctx | grep '^8\. ' > "$T/rule8.txt"
while IFS= read -r point; do
  check "rule 8: $point" 'grep -Fq -- "$point" "$T/rule8.txt"'
done <<'TEXT'
In a repo with no coordinator run, a hands-on session merges its own finished pull requests into main without asking again.
Merge a pull request you did not open only if the owner asks.
If the owner says to wait or not to merge, wait.
Before merging, check the current head. At least one GitHub check must succeed on it and every other check must succeed or be skipped.
Use a merge commit with --match-head-commit <full sha>.
The loop alone uses merge-check.sh. Do not run it here or treat "no run records this repo" as a refusal.
Only a person merges changes to .github/workflows/ or to deploy or release scripts.
If a push to main goes live, leave all merges in that repo to a person. Merging into main there is a release.
You may open or refresh the one release pull request from main into prod.
Only a person merges it. Never enable auto-merge, push to prod or deploy.
Client repos stay read-only. This rule grants no write access.
If the repo has a coordinator run, rule 2 applies and only the coordinator merges.
TEXT

# ZEROE_AGENTIC_DIR moves the marker's folder, as for every kit script.
mkdir -p "$T/other"
ZEROE_AGENTIC_DIR="$T/other" HOME="$T/hm" bash "$HOOK" < /dev/null > "$T/o.json"
check "ZEROE_AGENTIC_DIR without the marker: the line shows" 'ctx | grep -q "/zeroe-start"'
: > "$T/other/zeroe-start-done"
ZEROE_AGENTIC_DIR="$T/other" HOME="$T/hm" bash "$HOOK" < /dev/null > "$T/o.json"
check "ZEROE_AGENTIC_DIR with the marker: the line is gone" '! ctx | grep -q "/zeroe-start"'

echo "core rules hook: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
