#!/usr/bin/env bash
# Tests the template's release-notes helper (templates/project/scripts/2026-12-12-release-notes.py,
# plan task "Template: release, rollback, incidents, monitoring and bugs") on a made-up repo with
# two tags and three merged pull requests, using a stand-in gh that answers from made-up JSON.
# The repo, its tags and the stand-in live only in a temporary folder this test makes and
# removes. Needs bash, git and python3; no network.
#
# Run from anywhere: bash templates/2026-12-12-test-release-notes.sh
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
helper="$here/project/scripts/2026-12-12-release-notes.py"

fails=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }
has() { if printf '%s' "$2" | grep -qF -- "$3"; then pass "$1"; else fail "$1: no '$3'"; printf '%s\n' "$2" | sed 's/^/    | /'; fi; }
hasnt() { if printf '%s' "$2" | grep -qF -- "$3"; then fail "$1: has '$3'"; else pass "$1"; fi; }

tmp="$(mktemp -d "${TMPDIR:-/tmp}/test-release-notes.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

[ -f "$helper" ] && pass "helper exists" || { fail "helper missing: $helper"; exit 1; }
# Parse only: py_compile would leave a __pycache__ folder in the template.
if python3 -I -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' "$helper"; then pass "helper parses"; else fail "helper parses"; fi

echo "== The helper only reads"
# Patterns for what the helper must never run, kept in a file so this test's own command line
# names none of them.
pat="$tmp/never.txt"
printf '%s\n' '"push"' '"tag"' "'push'" "'tag'" 'deploy"' 'wrangler' '"merge"' 'update-ref' > "$pat"
if grep -n -f "$pat" "$helper"; then fail "the helper names a write command (above)"; else pass "the helper names no push, tag, merge or deploy command"; fi

echo "== A made-up repo: two tags, three merged pull requests"
repo="$tmp/repo"; bin="$tmp/bin"; fx="$tmp/fixtures"
mkdir -p "$repo" "$bin" "$fx"
n=0
commit() {  # commit <subject>: an empty commit, each a day after the last, so tag dates differ
  n=$((n + 1))
  GIT_AUTHOR_DATE="2026-01-0${n}T10:00:00Z" GIT_COMMITTER_DATE="2026-01-0${n}T10:00:00Z" \
    git -C "$repo" commit -q --allow-empty -m "$1"
}
git -C "$repo" init -q
git -C "$repo" config user.email test@example.com
git -C "$repo" config user.name Test
git -C "$repo" config commit.gpgsign false
commit "Start the project"
git -C "$repo" update-ref refs/tags/v1.0.0 HEAD
commit "Merge pull request #1 from made-up/first-feature"
git -C "$repo" update-ref refs/tags/v1.1.0 HEAD
commit "A commit with no pull request"
commit "Add the booking page (#2)"
commit "Merge pull request #3 from made-up/main"

printf '%s\n' '{"number":1,"title":"Add sign-in","url":"https://github.com/made-up/app/pull/1","author":{"login":"worker-a"},"baseRefName":"main","mergedAt":"2026-01-02T09:00:00Z","mergedBy":{"login":"coordinator-a"},"reviews":[],"comments":[],"statusCheckRollup":[{"name":"checks","conclusion":"SUCCESS"}]}' > "$fx/1.json"
printf '%s\n' '{"number":2,"title":"Add the booking page | step one","url":"https://github.com/made-up/app/pull/2","author":{"login":"worker-b"},"baseRefName":"main","headRefOid":"1111222233334444555566667777888899990000","mergedAt":"2026-01-04T09:00:00Z","mergedBy":{"login":"coordinator-a"},"reviews":[{"author":{"login":"reviewer-x"},"state":"APPROVED"}],"comments":[{"author":{"login":"coordinator-a"},"body":"Coordinator review: BLOCKED at aaaa"},{"author":{"login":"coordinator-a"},"url":"https://github.com/made-up/app/pull/2#issuecomment-7","body":"<!-- zeroe-evidence head=aaaabbbbccccddddeeeeffff0000111122223333 run=run_old -->\n## Evidence trail"},{"author":{"login":"coordinator-a"},"body":"Coordinator review: PASS at 1111222233334444555566667777888899990000\nAll clear."},{"author":{"login":"coordinator-a"},"url":"https://github.com/made-up/app/pull/2#issuecomment-9","body":"<!-- zeroe-evidence head=1111222233334444555566667777888899990000 run=run_abc -->\n## Evidence trail\n\nsecret report text that stays on the pull request"}],"statusCheckRollup":[{"name":"checks","conclusion":"SUCCESS"},{"context":"share scan","state":"SUCCESS"},{"name":"smoke","conclusion":"FAILURE"}]}' > "$fx/2.json"
printf '%s\n' '{"number":3,"title":"Release 1.2.0","url":"https://github.com/made-up/app/pull/3","author":{"login":"coordinator-a"},"baseRefName":"prod","mergedAt":"2026-01-05T09:00:00Z","mergedBy":{"login":"releaser-r"},"reviews":[],"comments":[],"statusCheckRollup":[{"name":"checks","conclusion":"SUCCESS"}]}' > "$fx/3.json"

# The stand-in gh: logs its arguments, answers "pr view <n> ..." from fixtures/<n>.json, and
# fails for a number with no fixture.
printf '%s\n' '#!/usr/bin/env bash' \
  'echo "$*" >> "$FX/calls.log"' \
  '[ "$1 $2" = "pr view" ] || { echo "unexpected gh call" >&2; exit 3; }' \
  '[ -f "$FX/$3.json" ] || { echo "no pull request $3" >&2; exit 1; }' \
  'cat "$FX/$3.json"' > "$bin/gh"
chmod +x "$bin/gh"

refs_before="$(git -C "$repo" show-ref)"
run() { (cd "$repo" && FX="$fx" PATH="$bin:$PATH" python3 -I "$helper" "$@" 2>&1); }

echo "== Default range: since the newest tag"
out="$(run --version v1.2.0)"; rc=$?
[ "$rc" -eq 0 ] && pass "exit 0" || fail "exit $rc"
has "heading names the version" "$out" "# Release v1.2.0"
has "notes start at v1.1.0" "$out" "Changes since v1.1.0 (1 pull requests):"
has "notes list #2's title, pipe escaped" "$out" '- Add the booking page \| step one (#2)'
hasnt "notes leave out #1, before the tag" "$out" "Add sign-in"
hasnt "notes leave out the release pull request" "$out" "- Release 1.2.0 (#3)"
has "no person-checks file is said" "$out" "No person-checks file at docs/person-checks.md."
has "evidence: who released, from the release pull request" "$out" "- Released by: releaser-r"
has "evidence: no --restore shows the rehearsal as not recorded" "$out" "- Restore rehearsal: not recorded"
has "evidence: the release pull request" "$out" "[#3 Release 1.2.0](https://github.com/made-up/app/pull/3), merged 2026-01-05T09:00:00Z by releaser-r; checks: 1 passed"
has "evidence: #2's author and merger" "$out" "| worker-b | 2026-01-04T09:00:00Z by coordinator-a |"
has "evidence: #2's approving review" "$out" "reviewer-x approved"
has "evidence: the newest coordinator review, first line" "$out" "coordinator-a: Coordinator review: PASS at 1111222233334444555566667777888899990000 |"
hasnt "evidence: not the older BLOCKED review" "$out" "BLOCKED at aaaa"
has "evidence: checks counted, the failed one named" "$out" "2 passed; failed: smoke failure"
has "evidence comments: the merged head's comment is listed with its link and run" "$out" "- #2: [evidence for 111122223333](https://github.com/made-up/app/pull/2#issuecomment-9), the merged head; run run_abc; posted by coordinator-a"
has "evidence comments: an older head's comment is listed and marked" "$out" "- #2: [evidence for aaaabbbbcccc](https://github.com/made-up/app/pull/2#issuecomment-7), not the merged head; run run_old"
hasnt "evidence comments: the report text is not copied into the note" "$out" "secret report text"
hasnt "evidence comments: the release pull request is not listed" "$out" "- #3: "

echo "== An explicit range, notes only"
out="$(run --from v1.0.0 --to v1.1.0 --part notes)"
has "notes since v1.0.0" "$out" "Changes since v1.0.0 (1 pull requests):"
has "notes list #1" "$out" "- Add sign-in (#1)"
hasnt "#2 is outside the range" "$out" "booking page"
hasnt "no evidence part" "$out" "## Evidence note"

echo "== --released-by wins, evidence only"
out="$(run --released-by "the owner" --part evidence)"
has "released by as given" "$out" "- Released by: the owner"
hasnt "no notes part" "$out" "## Release notes"

echo "== --restore records the restore rehearsal"
out="$(run --restore "2026-01-05 passed | rows match" --part evidence)"
has "the rehearsal's date and result, pipe escaped" "$out" '- Restore rehearsal: 2026-01-05 passed \| rows match'
hasnt "not marked as missing" "$out" "not recorded"
out="$(run --restore "2026-01-05 passed" --part notes)"
hasnt "the notes part has no rehearsal line" "$out" "Restore rehearsal"

echo "== Open person checks"
mkdir -p "$repo/docs"
printf '%s\n' '# Person checks' '' '| Check | Owner | Due | Blocks release | Done |' '|---|---|---|---|---|' \
  '| <<WHAT TO CHECK>> | <<OWNER>> | <<YYYY-MM-DD>> | <<yes or no>> | |' \
  '| Try it on a real phone | owner-o | 2026-01-10 | yes | |' \
  '| Read the contract | owner-o | 2026-01-08 | no | 2026-01-07, fine |' \
  '| Check the copy | owner-p | 2026-01-11 | no | |' > "$repo/docs/person-checks.md"
out="$(run --part notes)"
has "an open blocking check" "$out" "- Try it on a real phone (owner owner-o, due 2026-01-10). **Blocks release.**"
has "an open check that does not block" "$out" "- Check the copy (owner owner-p, due 2026-01-11)."
hasnt "a done check is left out" "$out" "Read the contract"
hasnt "the template's example row is left out" "$out" "WHAT TO CHECK"

echo "== gh cannot read a pull request"
mv "$fx/2.json" "$fx/2.json.off"
out="$(run --part evidence)"; rc=$?
[ "$rc" -eq 0 ] && pass "still exit 0" || fail "exit $rc"
has "the row says it could not be read" "$out" "| #2 Add the booking page (#2) | could not read: no pull request 2 |"
mv "$fx/2.json.off" "$fx/2.json"

echo "== Bad input is refused"
out="$(run --from no-such-tag)"; rc=$?
[ "$rc" -eq 2 ] && pass "unknown --from: exit 2" || fail "unknown --from: exit $rc"
has "unknown --from: says why" "$out" "REFUSED: --from no-such-tag is not a commit."
out="$(run --to --all)"; rc=$?
[ "$rc" -eq 2 ] && pass "a ref starting with '-': exit 2" || fail "a ref starting with '-': exit $rc"
out="$(run --repo 'not a repo')"; rc=$?
[ "$rc" -eq 2 ] && pass "bad --repo: exit 2" || fail "bad --repo: exit $rc"

echo "== Nothing was written"
if [ "$(git -C "$repo" show-ref)" = "$refs_before" ]; then pass "tags and branches unchanged"; else fail "refs changed"; fi
if grep -v '^pr view ' "$fx/calls.log"; then fail "gh was called for something other than pr view (above)"; else pass "gh was asked only 'pr view'"; fi

echo
if [ "$fails" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$fails check(s) failed."
exit 1
