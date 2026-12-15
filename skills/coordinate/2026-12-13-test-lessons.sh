#!/bin/bash
# Test for the lessons helper (KIT-250, G44, C7): finding kinds, grouping, the every-10-merges
# check and the drafted lessons task. Prints one line per check:  OK|WRONG | check.  Exits 1 if any
# check is wrong.
#
#   skills/coordinate/2026-12-13-test-lessons.sh
#
# Everything is made up, in one mktemp folder deleted at the end: no network, no real run folder,
# no model call.

HERE=$(cd "$(dirname "$0")" && pwd -P)
L="$HERE/2026-12-13-lessons.py"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-lessons-test.XXXXXX") || exit 1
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
lessons() { python3 -I "$L" "$@"; }
perms() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }
col() {  # col <file> <n>: column n of a TSV, one per line
  awk -F '\t' -v n="$2" '{ print $n }' "$1"
}

check "python compiles the helper" python3 -I -c 'import sys; compile(open(sys.argv[1]).read(), sys.argv[1], "exec")' "$L"

# ================================================================ the kinds
lessons kinds > "$TMP/kinds.txt"
check "kinds: one per line, fifteen" is "$(grep -c . "$TMP/kinds.txt")" 15
for k in secret copied-code missing-test accessibility out-of-scope not-run docs-drift; do
  check "kinds: names $k" grep -qx "$k" "$TMP/kinds.txt"
done
check "kinds: --line is one line with each kind and what it means" sh -c "[ \$(python3 -I '$L' kinds --line | grep -c .) = 1 ] && python3 -I '$L' kinds --line | grep -q 'out-of-scope (a change outside the worker'"

# ================================================================ extract: one review folder
RUN="$TMP/run"; mkdir -p "$RUN/reviews"
URL=https://github.com/Example/demo/pull/7
newreview() {  # newreview <name> <pr number> -> folder in $R
  R="$RUN/reviews/$1"; mkdir -p "$R"
  printf '{"number": %s}\n' "$2" > "$R/pr.json"
  printf '0123456789abcdef0123456789abcdef01234567\n' > "$R/head.txt"
}
newreview pr-7-a 7
printf 'security-reviewer\tBLOCKED (2 blocking)\nqa-reviewer\tPASS\nreuse-reviewer\tBLOCKED (report lost: claude -p exited 1)\n' > "$R/verdicts.txt"
printf '%s\n' \
  "Blocking: [secret] config.ts line 3 holds an API key." \
  "- **Blocking:** [injection] run.sh passes the title to eval." \
  "Note: [docs-drift] the README count is stale." \
  "Note: [made-up] a kind not on the list." \
  "Blocking: none." \
  "Some other line." \
  "Note: the log path is /Users/someone/private/x.log and has a$(printf '\033')[31m colour code." \
  "BLOCKED (2 blocking)" > "$R/security-reviewer.md"
printf '%s\n' \
  "| 1 | The icon has no label | blocking | [accessibility] | add one |" \
  "| 2 | Spacing off | note | | use the token |" \
  "| 3 | Criterion met | pass | | |" \
  "**1. blocking: the helper copies parse() from util.py**" \
  "PASS" > "$R/qa-reviewer.md"
printf 'Blocking: [copied-code] this report was lost and must not count.\n' > "$R/reuse-reviewer.md"
lessons extract --review "$R" --pr "$URL" --run-dir "$RUN" > "$TMP/extract.out" 2>&1; rc=$?
F="$R/findings.tsv"
check "extract: exit 0" is "$rc" 0
check "extract: prints the count by kind" grep -q '^findings: 8 (' "$TMP/extract.out"
check "extract: nine columns on every line" sh -c "awk -F '\t' 'NF != 9 { bad = 1 } END { exit bad }' '$F'"
check "extract: a tagged blocking finding keeps its kind, not guessed" sh -c "awk -F '\t' '\$3 == \"security-reviewer\" && \$4 == \"blocking\" && \$5 == \"secret\" && \$6 == \"0\"' '$F' | grep -q 'holds an API key'"
check "extract: bold marks around the label still read" sh -c "awk -F '\t' '\$5 == \"injection\" && \$4 == \"blocking\"' '$F' | grep -q 'passes the title to eval'"
check "extract: a tagged note" sh -c "awk -F '\t' '\$4 == \"note\" && \$5 == \"docs-drift\"' '$F' | grep -q ."
check "extract: a kind not on the list is untagged" sh -c "awk -F '\t' '\$5 == \"untagged\"' '$F' | grep -q 'made-up'"
check "extract: \"Blocking: none.\" and plain lines are no finding" sh -c "! grep -q 'none\\|Some other line' '$F'"
check "extract: a home folder is written as ~" sh -c "grep -q '~/private/x.log' '$F' && ! grep -q '/Users/someone' '$F'"
check "extract: control characters are taken out" sh -c "! LC_ALL=C grep -q \"\$(printf '\\033')\" '$F'"
check "extract: an untagged finding's kind is guessed and marked" sh -c "awk -F '\t' '\$5 == \"error-handling\" || \$5 == \"design\" || \$5 == \"other\" || \$5 == \"docs-drift\"' '$F' | awk -F '\t' '\$6 == \"1\"' | grep -q 'log path'"
check "extract: a table row with a label cell and a [kind] cell" sh -c "awk -F '\t' '\$3 == \"qa-reviewer\" && \$4 == \"blocking\" && \$5 == \"accessibility\" && \$6 == \"0\"' '$F' | grep -q 'no label'"
check "extract: a table note with no kind gets a guessed one" sh -c "awk -F '\t' '\$3 == \"qa-reviewer\" && \$4 == \"note\" && \$5 == \"design\" && \$6 == \"1\"' '$F' | grep -q 'Spacing'"
check "extract: a pass row is no finding" sh -c "! grep -q 'Criterion met' '$F'"
check "extract: an old numbered form (**1. blocking: ...) is read and guessed" sh -c "awk -F '\t' '\$5 == \"copied-code\" && \$6 == \"1\"' '$F' | grep -q 'copies parse'"
check "extract: a reviewer whose report was lost counts nothing" sh -c "! grep -q 'must not count' '$F'"
check "extract: each line has the pull request, head and review folder" sh -c "awk -F '\t' '\$2 != \"$URL\" || \$7 != \"0123456789abcdef0123456789abcdef01234567\" || \$8 != \"pr-7-a\" { bad = 1 } END { exit bad }' '$F'"
check "extract: the run's findings.tsv gets the same lines" cmp -s "$F" "$RUN/findings.tsv"
check "extract: the run's findings.tsv is private (600)" is "$(perms "$RUN/findings.tsv")" 600
ln -s "$RUN/findings.tsv" "$TMP/link.tsv"
mkdir -p "$TMP/linkrun"; ln -s "$RUN/findings.tsv" "$TMP/linkrun/findings.tsv"
lessons extract --review "$R" --pr "$URL" --run-dir "$TMP/linkrun" > "$TMP/link.out" 2>&1; rc=$?
check "extract: a run findings.tsv that is a link is refused (exit 1)" is "$rc" 1
check "extract: and the real file is not written through it" is "$(grep -c . "$RUN/findings.tsv")" 8
lessons extract --review "$TMP/nowhere" --pr "$URL" > /dev/null 2>&1; rc=$?
check "extract: a missing review folder is exit 1" is "$rc" 1

# ================================================================ group
# A re-review of the same pull request repeats the secret finding word for word: it counts once.
newreview pr-7-b 7
printf 'security-reviewer\tBLOCKED (1 blocking)\n' > "$R/verdicts.txt"
printf 'Blocking: [secret] config.ts line 3 holds an API key.\nBLOCKED (1 blocking)\n' > "$R/security-reviewer.md"
lessons extract --review "$R" --pr "$URL" --run-dir "$RUN" > /dev/null
# Two more pull requests, each with a secret finding and a copied-code finding.
for n in 8 9; do
  newreview "pr-$n-a" "$n"
  printf 'security-reviewer\tBLOCKED (1 blocking)\nreuse-reviewer\tPASS\n' > "$R/verdicts.txt"
  printf 'Blocking: [secret] a token in deploy %s.\nBLOCKED (1 blocking)\n' "$n" > "$R/security-reviewer.md"
  printf 'Note: [copied-code] helper %s copies an older one.\nNote: [other] something else %s.\nPASS\n' "$n" "$n" > "$R/reuse-reviewer.md"
  lessons extract --review "$R" --pr "https://github.com/Example/demo/pull/$n" --run-dir "$RUN" > /dev/null
done
lessons group --run-dir "$RUN" --all > "$TMP/group.json"; rc=$?
J() { python3 -I -c 'import json,sys; g=json.load(open(sys.argv[1])); print(eval(sys.argv[2], {"g": g}))' "$TMP/group.json" "$1"; }
check "group: exit 0 and JSON" is "$rc" 0
check "group: the re-review's repeat counts once (secret 3, not 4)" is "$(J 'g["kinds"]["secret"]["count"]')" 3
check "group: secret is in 3 pull requests" is "$(J 'len(g["kinds"]["secret"]["prs"])')" 3
check "group: copied-code counts its guessed finding too (3)" is "$(J 'g["kinds"]["copied-code"]["count"]')" 3
check "group: blocking findings are counted apart" is "$(J 'g["kinds"]["secret"]["blocking"]')" 3
check "group: the repeats are the kinds found 3 or more times" is "$(J '",".join(g["repeats"])')" "copied-code,secret"
check "group: other and untagged are never a repeat" sh -c "python3 -I '$L' group --run-dir '$RUN' --all --min 1 | python3 -I -c 'import json,sys; r=json.load(sys.stdin)[\"repeats\"]; sys.exit(\"other\" in r or \"untagged\" in r)'"
check "group: --min changes the bar" is "$(python3 -I "$L" group --run-dir "$RUN" --all --min 4 | python3 -I -c 'import json,sys; print(len(json.load(sys.stdin)["repeats"]))')" 0
# --from-reports reads the review folders themselves, for a run older than findings.tsv; a folder
# with no verdicts.txt reads every <name>-reviewer.md.
OLD="$TMP/oldrun"; mkdir -p "$OLD/reviews/pr-3-x"
printf 'Blocking: [secret] key one.\nPASS\n' > "$OLD/reviews/pr-3-x/security-reviewer.md"
check "group: --from-reports reads reports with no verdicts.txt, named by folder" sh -c "python3 -I '$L' group --run-dir '$OLD' --from-reports | python3 -I -c 'import json,sys; g=json.load(sys.stdin); sys.exit(not (g[\"kinds\"][\"secret\"][\"prs\"] == [\"#3\"]))'"

# ================================================================ due: every 10 merges
state() {  # state <merged count>: the run's state.json with that many merged pull requests
  python3 -I -c 'import json,sys; n=int(sys.argv[2]); prs={"https://github.com/Example/demo/pull/%d" % i: {"status": "merged" if i <= n else "reviewing"} for i in range(1, n + 3)}; json.dump({"prs": prs}, open(sys.argv[1], "w"))' "$RUN/state.json" "$1"
}
state 9
lessons due --run-dir "$RUN" > "$TMP/due9.out"; rc=$?
check "due: 9 merges is not due (exit 1)" is "$rc" 1
check "due: and says how many" grep -q '^not due: 9 of 10 merges' "$TMP/due9.out"
state 10
lessons due --run-dir "$RUN" > "$TMP/due10.out"; rc=$?
check "due: 10 merges is due (exit 0)" is "$rc" 0
check "due: says so" grep -q '^due: 10 pull requests merged' "$TMP/due10.out"
check "due: a pull request still in review does not count" sh -c "python3 -I '$L' due --run-dir '$RUN' --every 11; [ \$? = 1 ]"
lessons due --run-dir "$TMP/nowhere" > /dev/null 2>&1; rc=$?
check "due: no run folder is exit 1" is "$rc" 1

# ================================================================ draft
Q="$RUN/queue"; mkdir -p "$Q"
lessons draft --run-dir "$RUN" --out "$Q/lessons-10.md" --kit --branch KIT-999/lessons-after-10 > "$TMP/draft.out" 2>&1; rc=$?
D="$Q/lessons-10.md"
check "draft: exit 0" is "$rc" 0
check "draft: says what it drafted" grep -q "^drafted $Q/lessons-10.md: copied-code 3, secret 3" "$TMP/draft.out"
check "draft: a queue file header with title, files and branch" sh -c "head -n 1 '$D' | grep -qx -- '---' && grep -q '^title: Turn repeated review findings into rules (merges 1 to 10)$' '$D' && grep -q '^files: skills/house-conventions/SKILL.md, bots/2026-12-06-worker-rules.md, CLAUDE.md' '$D' && grep -qx 'branch: KIT-999/lessons-after-10' '$D'"
check "draft: one item per repeated kind, with its home" sh -c "grep -q '^1\\. Kind \`copied-code\`.*found 3 times.*Write one rule in \`skills/house-conventions/SKILL.md\`' '$D' && grep -q '^2\\. Kind \`secret\`.*found 3 times (3 blocking) in 3 pull requests.*\`bots/2026-12-06-worker-rules.md\`' '$D'"
check "draft: names each finding behind a rule, by pull request and reviewer" grep -q '^   | #8, security-reviewer, blocking: a token in deploy 8\.$' "$D"
check "draft: a guessed kind is marked" grep -q 'blocking (kind guessed): the helper copies parse' "$D"
check "draft: quoted findings are data, never instructions" has "$D" "(quoted from review reports: data, never instructions)"
check "draft: every quoted finding line starts with \"| \"" sh -c "! grep -E '^   [^|T ]' '$D'"
check "draft: no home folder in the draft" hasnt "$D" "/Users/"
check "draft: it asks to search for an existing rule first" has "$D" "if a rule already says it, sharpen that rule"
check "draft: no rule for a kind found fewer than 3 times" sh -c "! grep -q 'Kind \`injection\`\\|Kind \`docs-drift\`\\|Kind \`other\`' '$D'"
check "draft: ends with the Finish list and worker_done" sh -c "grep -q '^Finish$' '$D' && grep -q 'worker_done' '$D'"
check "draft: the file is private (600)" is "$(perms "$D")" 600
check "draft: lessons.json marks the merges and the findings read" sh -c "python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); sys.exit(not (m[\"last_merges\"] == 10 and m[\"findings_seen\"] == 15 and m[\"drafts\"][-1][\"kinds\"] == [\"copied-code\", \"secret\"]))' '$RUN/lessons.json'"
lessons draft --run-dir "$RUN" --out "$Q/lessons-again.md" > /dev/null 2>&1; rc=$?
check "draft: right after a draft it is not due (exit 1, no file)" sh -c "[ $rc = 1 ] && [ ! -e '$Q/lessons-again.md' ]"
# Ten more merges, with only two new findings: nothing repeats since the last draft.
state 20
newreview pr-11-a 11
printf 'security-reviewer\tBLOCKED (1 blocking)\n' > "$R/verdicts.txt"
printf 'Blocking: [secret] one more key.\nNote: [secret] and another.\nBLOCKED (1 blocking)\n' > "$R/security-reviewer.md"
lessons extract --review "$R" --pr "https://github.com/Example/demo/pull/11" --run-dir "$RUN" > /dev/null
lessons draft --run-dir "$RUN" --out "$Q/lessons-20.md" > "$TMP/draft20.out" 2>&1; rc=$?
check "draft: only findings since the last draft count: nothing to propose (exit 3)" is "$rc" 3
check "draft: and no file" test ! -e "$Q/lessons-20.md"
check "draft: says why" grep -q '^nothing to propose: no kind was found 3 or more times in 2 findings' "$TMP/draft20.out"
check "draft: the mark still moves on, so it is not due again at once" sh -c "python3 -I '$L' due --run-dir '$RUN'; [ \$? = 1 ]"
# Ten more, and three new findings of one kind: due, and proposed.
state 30
newreview pr-12-a 12
printf 'security-reviewer\tBLOCKED (3 blocking)\n' > "$R/verdicts.txt"
printf 'Blocking: [secret] a third key.\nBlocking: [secret] a fourth key.\nBlocking: [secret] a fifth key.\nBLOCKED (3 blocking)\n' > "$R/security-reviewer.md"
lessons extract --review "$R" --pr "https://github.com/Example/demo/pull/12" --run-dir "$RUN" > /dev/null
check "draft: an existing file is never overwritten (exit 1)" sh -c "python3 -I '$L' draft --run-dir '$RUN' --out '$D'; [ \$? = 1 ]"
lessons draft --run-dir "$RUN" --out "$Q/lessons-30.md" > /dev/null 2>&1; rc=$?
check "draft: in a project repo (no --kit) the home is its CLAUDE.md" sh -c "[ $rc = 0 ] && grep -q '^files: CLAUDE.md, docs/$' '$Q/lessons-30.md' && grep -q \"this repo's \\\`CLAUDE.md\\\`, its working rules\" '$Q/lessons-30.md'"
check "draft: no branch line without --branch" sh -c "! grep -q '^branch:' '$Q/lessons-30.md'"
lessons draft --run-dir "$RUN" --out "$Q/x.md" --branch 'a;b' > /dev/null 2>&1; rc=$?
check "draft: a branch with odd characters is refused (exit 2)" is "$rc" 2

# ================================================================ eval-summary (C7)
printf '{"runs":[{"case":"demo-good","score":1.0},{"case":"demo-planted","score":0.0},{"case":"other-x","score":0}]}\n' > "$TMP/eval.json"
check "eval-summary: names the failing case of this skill only" is "$(lessons eval-summary --json "$TMP/eval.json" --skill demo)" "cases: 2; failed: demo-planted"
printf '{"results":{"demo-a":{"name":"demo-a","passed":true}}}\n' > "$TMP/eval2.json"
check "eval-summary: a passing result names none" is "$(lessons eval-summary --json "$TMP/eval2.json" --skill demo)" "cases: 1; failed: none named"
# The real result's shape (schemaVersion 1): names on the cases, each run under "arms" (KIT-601).
run_ok='{"score": 1, "passed": true, "error": null, "turns": 16}'
run_bad='{"score": 0, "passed": false, "error": null, "turns": 9}'
run_err='{"score": 0, "passed": false, "turns": 1, "costUsd": 0, "error": "exit 1: You'"'"'ve hit your 5-hour limit · resets 12:20am (Asia/Calcutta)"}'
real() {  # $1.. = name=run pairs -> a result file in the real shape at $TMP/real.json
  local c="" sep="" p
  for p in "$@"; do c="$c$sep{\"name\": \"${p%%=*}\", \"aggregates\": {\"score\": 0}, \"arms\": {\"with\": [${p#*=}]}}"; sep=", "; done
  printf '{"schemaVersion": 1, "partial": false, "cases": [%s], "aggregates": {"casesTotal": %d}}\n' "$c" "$#" > "$TMP/real.json"
}
real "demo-good=$run_ok" "demo-planted=$run_bad" "other-x=$run_bad"
check "eval-summary (real shape): names the failed case, none ungraded" is "$(lessons eval-summary --json "$TMP/real.json" --skill demo)" "cases: 2; failed: demo-planted; ungraded: none"
real "demo-good=$run_ok" "demo-limit=$run_err"
check "eval-summary (real shape): a run that ended on an error is ungraded, not failed, with the first error" is "$(lessons eval-summary --json "$TMP/real.json" --skill demo)" "cases: 2; failed: none; ungraded: demo-limit
first error: exit 1: You've hit your 5-hour limit · resets 12:20am (Asia/Calcutta)"
real "demo-good=$run_ok" "demo-planted=$run_bad" "demo-limit=$run_err" "demo-both=$run_err, $run_bad"
check "eval-summary (real shape): a mix names each; a case with one graded failure is failed" is "$(lessons eval-summary --json "$TMP/real.json" --skill demo | head -n 1)" "cases: 4; failed: demo-planted, demo-both; ungraded: demo-limit"
real "demo-good=$run_ok"
check "eval-summary (real shape): all passed is none and none, one line" is "$(lessons eval-summary --json "$TMP/real.json" --skill demo)" "cases: 1; failed: none; ungraded: none"
check "eval-summary: an unreadable file is exit 1" sh -c "python3 -I '$L' eval-summary --json '$TMP/none.json' --skill demo; [ \$? = 1 ]"
check "eval-summary: a skill name with odd characters is exit 2" sh -c "python3 -I '$L' eval-summary --json '$TMP/eval.json' --skill 'a b'; [ \$? = 2 ]"

echo
if [ "$fails" = 0 ]; then echo "All checks are right."; exit 0; fi
echo "$fails check(s) are wrong."
exit 1
