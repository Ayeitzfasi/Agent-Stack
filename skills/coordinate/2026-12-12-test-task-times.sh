#!/bin/bash
# Test for 2026-12-12-task-times.py (KIT-193): time per task from made-up gh JSON.
# Prints one line per check:  OK|WRONG | check.  Exits 1 if any check is wrong.
#
#   skills/coordinate/2026-12-12-test-task-times.sh
#
# A stand-in gh, first on PATH in a mktemp folder deleted at the end, answers from fixed JSON.
# No network and no real GitHub.

HERE=$(cd "$(dirname "$0")" && pwd -P)
TIMES="$HERE/2026-12-12-task-times.py"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-task-times-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT

fails=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then echo "OK    | $name"; else echo "WRONG | $name"; fails=$((fails + 1)); fi
}
is() { [ "$1" = "$2" ]; }
has() { grep -qF -- "$2" "$1"; }

mkdir -p "$TMP/bin" "$TMP/data"
# PR 7: opened 19:00, reviewed BLOCKED at 19:10, then PASS at 19:30; CI 19:01 to 19:09; merged 19:40.
printf '%s\n' '{"number":7,"title":"Made-up seven","createdAt":"2026-12-12T19:00:00Z","mergedAt":"2026-12-12T19:40:00Z",
 "commits":[{"oid":"a"},{"oid":"b"}],
 "comments":[{"body":"A person said hi","createdAt":"2026-12-12T19:02:00Z"},
             {"body":"Coordinator review: BLOCKED at 1111111111111111111111111111111111111111","createdAt":"2026-12-12T19:10:00Z"},
             {"body":"Coordinator review: PASS at 2222222222222222222222222222222222222222","createdAt":"2026-12-12T19:30:00Z"}],
 "statusCheckRollup":[{"name":"tests","startedAt":"2026-12-12T19:01:00Z","completedAt":"2026-12-12T19:07:00Z"},
                      {"name":"scan","startedAt":"2026-12-12T19:02:00Z","completedAt":"2026-12-12T19:09:00Z"},
                      {"context":"a status","state":"SUCCESS"}]}' > "$TMP/data/7.json"
# PR 8: no review comment and no checks; merged after 60 minutes.
printf '%s\n' '{"number":8,"title":"Made-up eight","createdAt":"2026-12-12T18:00:00Z","mergedAt":"2026-12-12T19:00:00Z",
 "commits":[{"oid":"c"}],"comments":[],"statusCheckRollup":[]}' > "$TMP/data/8.json"
# PR 9: listed but not merged (a closed one); left out.
printf '%s\n' '{"number":9,"title":"Closed","createdAt":"2026-12-12T18:00:00Z","mergedAt":null,"commits":[],"comments":[],"statusCheckRollup":[]}' > "$TMP/data/9.json"
printf '%s\n' '[{"number":7},{"number":8},{"number":9}]' > "$TMP/data/list.json"

printf '%s\n' '#!/bin/bash' \
  'echo "$*" >> "$STUB_DATA/gh.log"' \
  'if [ "$1 $2" = "pr list" ]; then cat "$STUB_DATA/list.json"; exit 0; fi' \
  'if [ "$1 $2" = "pr view" ] && [ -f "$STUB_DATA/$3.json" ]; then cat "$STUB_DATA/$3.json"; exit 0; fi' \
  'echo "no such pull request" >&2; exit 1' > "$TMP/bin/gh"
chmod +x "$TMP/bin/gh"
export PATH="$TMP/bin:$PATH" STUB_DATA="$TMP/data"
check "the stand-in gh is the one on PATH" is "$(command -v gh)" "$TMP/bin/gh"

python3 -I "$TIMES" --repo Example/demo --json > "$TMP/out.json" 2> "$TMP/err"; rc=$?
check "json: exit 0" is "$rc" 0
j() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2], {"d": d}))' "$TMP/out.json" "$1"; }
check "json: two merged pull requests, the closed one left out" is "$(j 'len(d["prs"])')" 2
check "json: PR 7 open to first review is 10 minutes" is "$(j 'd["prs"][0]["open_to_review_min"]')" 10.0
check "json: PR 7 CI is 8 minutes (first start to last end)" is "$(j 'd["prs"][0]["ci_min"]')" 8.0
check "json: PR 7 open to merge is 40 minutes" is "$(j 'd["prs"][0]["open_to_merge_min"]')" 40.0
check "json: PR 7 had one fix round (one BLOCKED review)" is "$(j 'd["prs"][0]["fix_rounds"]')" 1
check "json: PR 7 has two commits" is "$(j 'd["prs"][0]["commits"]')" 2
check "json: PR 8 with no review and no checks gives None" is "$(j '(d["prs"][1]["open_to_review_min"], d["prs"][1]["ci_min"])')" "(None, None)"
check "json: median open to merge of 40 and 60 is 50" is "$(j 'd["median"]["open_to_merge_min"]')" 50.0
check "reads with gh pr list --state merged" has "$TMP/data/gh.log" "pr list --repo Example/demo --state merged"
check "reads createdAt, mergedAt, commits, comments and check runs" has "$TMP/data/gh.log" "--json number,title,createdAt,mergedAt,commits,comments,statusCheckRollup"

python3 -I "$TIMES" --repo Example/demo --pr 7 > "$TMP/table.out" 2>&1; rc=$?
check "table: --pr 7 exits 0" is "$rc" 0
check "table: one row for PR 7" sh -c "grep -c '^#7 ' '$TMP/table.out' | grep -qx 1"
check "table: the row has 10, 8 and 40 minutes and one fix round" sh -c "grep '^#7 ' '$TMP/table.out' | grep -Eq '^#7 +10 +8 +40 +1 +2 +Made-up seven'"
check "table: a median line" has "$TMP/table.out" "(minutes; 1 merged pull request(s))"

python3 -I "$TIMES" --repo "not a repo" > /dev/null 2>&1; rc=$?
check "a repo that is not OWNER/NAME is refused (exit 2)" is "$rc" 2
python3 -I "$TIMES" --repo Example/demo --pr 99 > /dev/null 2> "$TMP/err99"; rc=$?
check "gh failing exits 1" is "$rc" 1
check "and says gh failed" has "$TMP/err99" "gh pr view failed"

echo
if [ "$fails" = 0 ]; then echo "All checks are right."; exit 0; fi
echo "$fails check(s) are wrong."
exit 1
