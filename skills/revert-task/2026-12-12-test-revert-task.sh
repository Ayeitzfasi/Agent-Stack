#!/bin/sh
# Tests skills/revert-task/2026-12-12-revert-task.py (KIT-221) on a throwaway git repo.
# Everything happens in one mktemp folder, deleted at the end. No network and no GitHub:
# each pull request lookup is a local JSON file passed with --pr-json, standing in for
# gh pr view. Checks: a merged task is reverted, the revert is the exact reverse of the
# merge, the files after it match the commit before the merge, a Ledger brief and close-out
# are kept with a Reverted line, and an unmerged, prod, squash, off-main, already-reverted or
# conflicting pull request is refused.
cd "$(dirname "$0")" || exit 1
RT="$(pwd)/2026-12-12-revert-task.py"
pass=0
fail=0
ok() { pass=$((pass + 1)); echo "OK: $1"; }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; }
check() { d="$1"; shift; if "$@" > /dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-revert-test.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Example GIT_AUTHOR_EMAIL=example@example.invalid
export GIT_COMMITTER_NAME=Example GIT_COMMITTER_EMAIL=example@example.invalid

R="$TMP/repo"
mkdir -p "$R" && cd "$R" || exit 1
git init -q -b main .
printf 'one\ntwo\nthree\n' > a.txt
printf 'bee\n' > b.txt
git add a.txt b.txt && git commit -q -m "Start"

# Pull request 52: a Ledger session that changes a.txt and adds c.txt, a brief and a close-out.
git switch -q -c session-07-kit1-add-c
printf 'ONE\ntwo\nthree\n' > a.txt
printf 'sea\n' > c.txt
mkdir -p docs/briefs
printf '# BRIEF - Session 07\n' > docs/briefs/BRIEF-session-07-add-c.md
printf '# SESSION 07 close-out\n' > docs/briefs/SESSION-07-close-out.md
git add a.txt c.txt docs/briefs && git commit -q -m "Add c"
git switch -q main
git merge -q --no-ff -m "Merge session 07: KIT-1, add c (#52)" session-07-kit1-add-c
M52=$(git rev-parse HEAD)
P52=$(git rev-parse HEAD^1)

# Pull request 53: a plain task that changes b.txt only.
git switch -q -c task-b
printf 'bee\nbuzz\n' > b.txt
git add b.txt && git commit -q -m "Change b"
git switch -q main
git merge -q --no-ff -m "Merge task b (#53)" task-b
M53=$(git rev-parse HEAD)
P53=$(git rev-parse HEAD^1)

pr() { # number state base merge title -> $TMP/pr<number>.json
  printf '{"number": %s, "title": "%s", "state": "%s", "baseRefName": "%s", "mergeCommit": %s, "url": "https://example.invalid/pull/%s"}\n' \
    "$1" "$5" "$2" "$3" "$4" "$1" > "$TMP/pr$1.json"
}
pr 52 MERGED main "{\"oid\": \"$M52\"}" "Session 07: KIT-1, add c"
pr 53 MERGED main "{\"oid\": \"$M53\"}" "Change b"
pr 60 OPEN main null "Not merged yet"
pr 61 MERGED prod "{\"oid\": \"$M53\"}" "Release"

# check
out=$(python3 -I "$RT" check 52 --base main --pr-json "$TMP/pr52.json")
check "check: finds the merge commit of #52" sh -c 'printf "%s\n" "$1" | grep -qx "merge: $2"' _ "$out" "$M52"
check "check: names the branch revert-52-<slug>" sh -c 'printf "%s\n" "$1" | grep -qx "branch: revert-52-session-07-kit-1-add-c"' _ "$out"
check "check: titles the pull request Revert: <title>" sh -c 'printf "%s\n" "$1" | grep -qx "pr_title: Revert: Session 07: KIT-1, add c"' _ "$out"
check "check: finds Ledger session 07" sh -c 'printf "%s\n" "$1" | grep -qx "session: 07"' _ "$out"
check "check: takes a pull request URL" sh -c 'python3 -I "$1" check https://example.invalid/o/r/pull/52 --base main --pr-json "$2" | grep -qx "pr: 52"' _ "$RT" "$TMP/pr52.json"

refused() { # description expected-text args...
  d="$1"; want="$2"; shift 2
  err=$(python3 -I "$RT" "$@" 2>&1 >/dev/null); code=$?
  if [ "$code" -eq 2 ] && printf '%s\n' "$err" | grep -q "$want"; then ok "$d"; else bad "$d (exit $code: $err)"; fi
}
refused "refuses an unmerged pull request" "is not merged" check 60 --base main --pr-json "$TMP/pr60.json"
refused "refuses a release into prod and names the rollback runbook" "rollback runbook" check 61 --base main --pr-json "$TMP/pr61.json"
refused "refuses data for another pull request" "not #54" check 54 --base main --pr-json "$TMP/pr53.json"
SQ=$(git rev-parse HEAD^2)
pr 62 MERGED main "{\"oid\": \"$SQ\"}" "Squashed"
refused "refuses a commit that is not a merge commit" "not a merge commit" check 62 --base main --pr-json "$TMP/pr62.json"
git switch -q -c side "$P52"
git merge -q --no-ff -m "Merge elsewhere" task-b
OFF=$(git rev-parse HEAD)
git switch -q main
pr 63 MERGED main "{\"oid\": \"$OFF\"}" "Off main"
refused "refuses a merge commit that is not on main" "is not on main" check 63 --base main --pr-json "$TMP/pr63.json"
pr 64 MERGED main "{\"oid\": \"0123456789012345678901234567890123456789\"}" "Missing"
refused "refuses a merge commit this clone does not have" "git fetch origin main" check 64 --base main --pr-json "$TMP/pr64.json"
printf 'dirty\n' >> b.txt
refused "refuses to revert on a dirty working tree" "uncommitted changes" revert 53 --base main --pr-json "$TMP/pr53.json"
git checkout -q -- b.txt

# Revert pull request 53, the newest merge: the files go back to the commit before it.
out=$(python3 -I "$RT" revert 53 --base main --pr-json "$TMP/pr53.json")
check "revert #53: exits 0 on the branch revert-53-change-b" test "$(git branch --show-current)" = revert-53-change-b
check "revert #53: one commit on top of main" test "$(git rev-parse HEAD^)" = "$M53"
check "revert #53: commit is titled Revert: Change b" test "$(git log -1 --format=%s)" = "Revert: Change b"
check "revert #53: the files match the commit before the merge" test "$(git rev-parse 'HEAD^{tree}')" = "$(git rev-parse "$P53^{tree}")"
git diff "$P53" "$M53" > "$TMP/merge.diff"
git diff HEAD HEAD^ > "$TMP/unrevert.diff"
check "revert #53: its diff is the exact reverse of the merge's" cmp -s "$TMP/merge.diff" "$TMP/unrevert.diff"
check "revert #53: main is untouched" test "$(git rev-parse main)" = "$M53"
check "revert #53: no Ledger commit for a task with no close-out" sh -c '! printf "%s\n" "$1" | grep -q ledger_commit' _ "$out"
refused "refuses a second branch for the same revert" "exists already" check 53 --base main --pr-json "$TMP/pr53.json"

# Revert pull request 52 after a later merge (53) on other files: it reverts cleanly, 53 stays.
git switch -q main
out=$(python3 -I "$RT" revert 52 --base main --pr-json "$TMP/pr52.json" --date 2026-12-12)
REV=$(printf '%s\n' "$out" | sed -n 's/^revert_commit: //p')
check "revert #52: on the branch revert-52-session-07-kit-1-add-c" test "$(git branch --show-current)" = revert-52-session-07-kit-1-add-c
git diff "$P52" "$M52" > "$TMP/merge52.diff"
git diff "$REV" "$REV^" > "$TMP/unrevert52.diff"
check "revert #52: its diff is the exact reverse of the merge's" cmp -s "$TMP/merge52.diff" "$TMP/unrevert52.diff"
check "revert #52: a.txt is back as before the merge" test "$(git show "$REV:a.txt")" = "$(git show "$P52:a.txt")"
check "revert #52: c.txt is gone" sh -c '! git cat-file -e "$1:c.txt" 2>/dev/null' _ "$REV"
check "revert #52: the later merge's b.txt stays" test "$(git show "$REV:b.txt")" = "$(git show "$M53:b.txt")"
check "revert #52: a second commit keeps the Ledger files" test "$(git rev-parse HEAD^)" = "$REV"
check "revert #52: the brief is kept as merged" test "$(git show HEAD:docs/briefs/BRIEF-session-07-add-c.md)" = "$(git show "$M52:docs/briefs/BRIEF-session-07-add-c.md")"
check "revert #52: the close-out gains a Reverted line" grep -q '^\*\*Reverted\*\* (2026-12-12): by the pull request "Revert: Session 07: KIT-1, add c"' docs/briefs/SESSION-07-close-out.md
check "revert #52: beside the Ledger files, the branch differs from main only by the revert" sh -c 'test "$(git diff --name-only "$1" HEAD | sort | tr "\n" " ")" = "a.txt c.txt docs/briefs/SESSION-07-close-out.md "' _ "$M53"

# Once the revert of 53 merges, 53 is refused as reverted already.
git switch -q main
git merge -q --no-ff -m "Merge revert of 53" revert-53-change-b
refused "refuses a pull request that is reverted already" "reverted already" check 53 --base main --pr-json "$TMP/pr53.json"

# A later merge that changes the same line as 52 makes the revert conflict: refused, files named.
git branch -D -q revert-52-session-07-kit-1-add-c
git switch -q -c task-a
printf 'One!\ntwo\nthree\n' > a.txt
git add a.txt && git commit -q -m "Change a again"
git switch -q main
git merge -q --no-ff -m "Merge task a (#55)" task-a
HEADM=$(git rev-parse HEAD)
err=$(python3 -I "$RT" revert 52 --base main --pr-json "$TMP/pr52.json" 2>&1 >/dev/null); code=$?
check "conflict: exits 3" test "$code" -eq 3
check "conflict: names the file" sh -c 'printf "%s\n" "$1" | grep -qx "CONFLICT: a.txt"' _ "$err"
check "conflict: says stop, report and ask, never force" sh -c 'printf "%s\n" "$1" | grep -q "Stop, report these files and ask. Never force."' _ "$err"
check "conflict: the tree is clean afterwards" test -z "$(git status --porcelain --untracked-files=no)"
check "conflict: no commit was made" test "$(git rev-parse HEAD)" = "$HEADM"
check "conflict: main is untouched" test "$(git rev-parse main)" = "$HEADM"

echo "revert-task: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
