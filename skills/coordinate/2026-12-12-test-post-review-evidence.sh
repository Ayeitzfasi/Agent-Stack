#!/usr/bin/env bash
# Tests post-review.sh's evidence comment (KIT-223, plan task "A full evidence trail on every
# merge") with stand-ins and no network: a stand-in plugin root holding the real post-review.sh,
# state helper, share scan and usage.py beside a stand-in guard that allows, and a stand-in gh on
# PATH that keeps the pull request's comments in a JSON file. Everything lives in a temporary
# folder this test makes and removes. Needs bash, jq and python3.
#
# Checks: the body holds every report and the head commit; a too-long report folds, and past the
# limit is cut with a line saying where the full one lives; a planted secret is redacted; a second
# post for the same head edits the comment instead of stacking a new one; a BLOCKED review posts no
# evidence; a share scan that cannot load posts none and still exits 0.
#
# Run from anywhere: bash skills/coordinate/2026-12-12-test-post-review-evidence.sh
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd -P)
fails=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }
# A here-string, not printf | grep -q: with pipefail, grep -q leaving early on a large body kills
# printf with SIGPIPE, and the pipeline then fails although the text is there (seen on Linux in CI).
has() { if grep -qF -- "$3" <<<"$2"; then pass "$1"; else fail "$1: no '$3'"; fi; }
hasnt() { if grep -qF -- "$3" <<<"$2"; then fail "$1: has '$3'"; else pass "$1"; fi; }
is() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1: got '$2', want '$3'"; fi; }
command -v jq >/dev/null || { echo "FAIL: jq is needed"; exit 1; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/test-post-evidence.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
umask 077

# The stand-in plugin root.
PP="$TMP/plugin"
mkdir -p "$PP/skills/coordinate" "$PP/hooks"
for f in 2026-12-06-post-review.sh 2026-12-06-round-state.py 2026-12-12-share-scan.py 2026-12-08-usage.py; do
  cp "$HERE/$f" "$PP/skills/coordinate/" || { echo "FAIL: cannot copy $f"; exit 1; }
done
printf '%s\n' '#!/bin/bash' 'cat > /dev/null' 'exit 0' > "$PP/hooks/2026-12-06-guard-hard-rules.sh"
POST="$PP/skills/coordinate/2026-12-06-post-review.sh"
chmod +x "$POST"

# The stand-in state: one run whose repo is Example/demo.
RUN=run_test1
export ZEROE_AGENTIC_DIR="$TMP/state"
SD="$ZEROE_AGENTIC_DIR/coordinator/$RUN"
mkdir -p "$SD/reviews"
printf '%s\n' '{"repo": "Example/demo", "workers": {}, "prs": {}, "settings": {}}' > "$SD/state.json"
URL=https://github.com/Example/demo/pull/7
SHA1=1111111111111111111111111111111111111111
SHA2=2222222222222222222222222222222222222222

# The stand-in gh. S holds: head (the pull request's head), comments.json, checks.json, calls.log.
S="$TMP/gh"; mkdir -p "$S" "$TMP/bin"
echo '[]' > "$S/comments.json"
printf '%s\n' '[{"name":"checks","state":"SUCCESS","bucket":"pass"},{"name":"share scan","state":"SUCCESS","bucket":"pass"}]' > "$S/checks.json"
printf '%s\n' \
  '#!/bin/bash' \
  'S="${GH_STUB:?}"; printf "%s\n" "$*" >> "$S/calls.log"' \
  'jqx=""; input=""; method=""; prev=""; path=""' \
  'for a in "$@"; do case "$prev" in --jq|-q) jqx=$a ;; --input) input=$a ;; -X) method=$a ;; esac; case "$a" in repos/*) path=$a ;; esac; prev=$a; done' \
  'case "$1 $2" in' \
  '  "pr view") cat "$S/head" ;;' \
  '  "pr comment") echo "$*" >> "$S/pr-comments.log"; echo "https://github.com/Example/demo/pull/7#issuecomment-1" ;;' \
  '  "pr checks") [ -f "$S/checks.json" ] && cat "$S/checks.json" || { echo "no checks reported" >&2; exit 1; } ;;' \
  '  "api user") echo "Coord-Bot" ;;' \
  '  *)' \
  '    [ "$1" = api ] || { echo "stand-in gh: not handled: $*" >&2; exit 1; }' \
  '    case "$method" in' \
  '      "") jq -r "$jqx" "$S/comments.json" ;;' \
  '      POST) id=$(( $(jq length "$S/comments.json") + 100 ))' \
  '            jq --argjson id "$id" --slurpfile b "$input" ". + [{id: \$id, user: {login: \"coord-bot\"}, body: \$b[0].body, html_url: (\"c\" + (\$id|tostring))}]" "$S/comments.json" > "$S/c.new" && mv "$S/c.new" "$S/comments.json"' \
  '            echo "c$id" ;;' \
  '      PATCH) id=${path##*/}' \
  '            jq --argjson id "$id" --slurpfile b "$input" "map(if .id == \$id then .body = \$b[0].body else . end)" "$S/comments.json" > "$S/c.new" && mv "$S/c.new" "$S/comments.json"' \
  '            echo "c$id" ;;' \
  '    esac ;;' \
  'esac' > "$TMP/bin/gh"
chmod +x "$TMP/bin/gh"
export GH_STUB="$S"
export PATH="$TMP/bin:$PATH"

# A review folder as review-pr leaves it: private, head.txt, comment.md, verdicts.txt, reports.
n=0
review() {  # review <sha> <PASS|BLOCKED>: a new, newer review folder; sets D to its path
  n=$((n + 1))
  local d="$SD/reviews/pr-7-2026121${n}T000000Z.Ab${n}Cd${n}"
  mkdir -m 700 "$d" || { fail "could not make review folder $d"; exit 1; }
  D=$d
  printf '%s\n' "$1" > "$d/head.txt"
  printf 'Coordinator review: %s at %s\n\n- security-reviewer: PASS\n- qa-reviewer: PASS\n- The task'"'"'s own checks: all 4 passed on this commit.\n' "$2" "$1" > "$d/comment.md"
  printf 'security-reviewer\tPASS\nqa-reviewer\tPASS (one note)\n' > "$d/verdicts.txt"
  printf 'pass\n' > "$d/ci.txt"
  printf '# Security review\n\nNothing unsafe in the guard change.\n\nPASS\n' > "$d/security-reviewer.md"
  printf '# QA review\n\nNote: the wording of step 3 could be shorter.\n\nPASS\n' > "$d/qa-reviewer.md"
}
evidence() { jq -r '[.[] | select(.body | startswith("<!-- zeroe-evidence "))]' "$S/comments.json"; }
count() { evidence | jq length; }
newest() { evidence | jq -r '.[-1].body // ""'; }

echo "== A PASS posts one evidence comment with every report and the head commit"
echo "$SHA1" > "$S/head"
review "$SHA1" PASS; D1=$D
out=$("$POST" "$RUN" "$URL" 2> "$TMP/err1"); rc=$?
is "exit 0" "$rc" 0
is "the PASS comment was posted once" "$(grep -c . "$S/pr-comments.log")" 1
is "one evidence comment" "$(count)" 1
has "says it posted the evidence" "$out" "evidence: posted the evidence comment for $SHA1"
body=$(newest)
is "first line is the marker, not 'Coordinator review:'" "$(printf '%s\n' "$body" | head -n 1)" "<!-- zeroe-evidence head=$SHA1 run=$RUN -->"
has "names the reviewed head commit in full" "$body" "Reviewed head commit: \`$SHA1\`"
has "says which run's coordinator merges it" "$body" "Merged by: the coordinator of run \`$RUN\`"
has "the security report in full" "$body" "Nothing unsafe in the guard change."
has "the QA report in full" "$body" "Note: the wording of step 3 could be shorter."
has "each verdict" "$body" "\`qa-reviewer\`: \`PASS (one note)\`"
has "GitHub's checks when the review started" "$body" "GitHub's checks when the review started: \`pass\`"
has "GitHub's checks now, by name" "$body" "checks pass; share scan pass"
has "the task's own checks" "$body" "The task's own checks: all 4 passed on this commit."
has "where the full folder lives, with no home path" "$body" "coordinator/$RUN/reviews/$(basename "$D1")"
hasnt "no home path of this Mac" "$body" "$TMP"
hasnt "short reports are not folded" "$body" "<details>"
has "evidence.md kept in the review folder" "$(cat "$D1/evidence.md")" "zeroe-evidence head=$SHA1"

echo "== A second post for the same head edits it, never stacks"
"$POST" "$RUN" "$URL" > "$TMP/out2" 2>&1; rc=$?
is "exit 0" "$rc" 0
is "still one evidence comment" "$(count)" 1
has "edited in place (PATCH)" "$(cat "$S/calls.log")" "-X PATCH repos/Example/demo/issues/comments/100"
has "says it replaced it" "$(cat "$TMP/out2")" "evidence: replaced the evidence comment for $SHA1"

echo "== A planted secret is redacted"
review "$SHA1" PASS
tok="gh""p_$(printf 'Z%.0s' $(seq 1 36))"
key_begin="-----BEGIN ""RSA PRIVATE KEY-----"; key_end="-----END ""RSA PRIVATE KEY-----"
homep="/Us""ers/jdoe-made-up/work/app"
printf 'The worker printed %s in a log.\n%s\nMIIEowIBAAKCAQEA made up\n%s\nIt ran in %s.\npassword = "%s"\nPASS\n' \
  "$tok" "$key_begin" "$key_end" "$homep" "hunter2hunter2hunter2" > "$D/security-reviewer.md"
"$POST" "$RUN" "$URL" > /dev/null 2>&1; rc=$?
is "exit 0" "$rc" 0
is "still one evidence comment for this head" "$(count)" 1
body=$(newest)
hasnt "the token is gone" "$body" "$tok"
has "the token is marked redacted" "$body" "[redacted: a GitHub token]"
hasnt "the private key is gone" "$body" "MIIEowIBAAKCAQEA"
has "the key is marked redacted" "$body" "[redacted: a private key]"
hasnt "the home folder's name is gone" "$body" "jdoe-made-up"
has "the home path is cut to a placeholder" "$body" "/someone/work/app"
hasnt "the password value is gone" "$body" "hunter2hunter2hunter2"
has "the count of redactions is said" "$body" "home paths: 4."
if printf '%s' "$body" > "$TMP/body.txt" && python3 -I - "$HERE" "$TMP/body.txt" <<'__PY__'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("s", sys.argv[1] + "/2026-12-12-share-scan.py")
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
bad = [w for line in open(sys.argv[2]) for w, rx in m.SECRET_SHAPES if rx.search(line)]
sys.exit(1 if bad else 0)
__PY__
then pass "no line of the body matches a secret shape"; else fail "a line of the body matches a secret shape"; fi

echo "== A too-long report folds, and past the limit is cut"
review "$SHA1" PASS
python3 -I -c 'import sys; open(sys.argv[1], "w").write("# QA review\n\n" + "long line of findings\n" * 1500 + "PASS\n")' "$D/qa-reviewer.md"
"$POST" "$RUN" "$URL" > /dev/null 2>&1
body=$(newest)
has "a long report folds into <details>" "$body" "<details><summary>qa-reviewer: PASS</summary>"
hasnt "a folded report is not cut while it fits" "$body" "[cut here"
is "still one evidence comment" "$(count)" 1
review "$SHA1" PASS
python3 -I -c 'import sys; open(sys.argv[1], "w").write("# QA review\n\n" + "a much longer line of findings\n" * 4000 + "PASS\n")' "$D/qa-reviewer.md"
"$POST" "$RUN" "$URL" > /dev/null 2>&1
body=$(newest)
len=$(jq -r '[.[] | select(.body | startswith("<!-- zeroe-evidence "))][-1].body | length' "$S/comments.json")
if [ "$len" -le 64000 ]; then pass "the body fits GitHub's limit ($len characters)"; else fail "the body is $len characters"; fi
has "the head of the report is kept" "$body" "a much longer line of findings"
has "a line says where the full report lives" "$body" "the full report is qa-reviewer.md in the review folder named above, on the coordinator's Mac"
has "the short report is kept whole" "$body" "Nothing unsafe in the guard change."

echo "== A new head gets its own comment"
echo "$SHA2" > "$S/head"
review "$SHA2" PASS
"$POST" "$RUN" "$URL" > /dev/null 2>&1
is "two evidence comments, one per head" "$(count)" 2
has "the new one names the new head" "$(newest)" "head=$SHA2"

echo "== A BLOCKED review posts no evidence"
review "$SHA2" BLOCKED
c0=$(count)
"$POST" "$RUN" "$URL" > /dev/null 2>&1; rc=$?
is "exit 0" "$rc" 0
is "no evidence comment added" "$(count)" "$c0"

echo "== No share scan: no evidence, the PASS stands"
review "$SHA2" PASS
mv "$PP/skills/coordinate/2026-12-12-share-scan.py" "$TMP/scan.away"
before=$(jq -r 'map(.body) | join("|")' "$S/comments.json")
p0=$(grep -c . "$S/pr-comments.log")
"$POST" "$RUN" "$URL" > /dev/null 2> "$TMP/err-noscan"; rc=$?
is "exit 0" "$rc" 0
is "the PASS comment was still posted" "$(grep -c . "$S/pr-comments.log")" "$((p0 + 1))"
is "no evidence comment posted or edited" "$(jq -r 'map(.body) | join("|")' "$S/comments.json")" "$before"
has "says why on stderr" "$(cat "$TMP/err-noscan")" "cannot load the share scan's secret shapes"
has "says the evidence comment is missing" "$(cat "$TMP/err-noscan")" "the evidence comment is missing"
mv "$TMP/scan.away" "$PP/skills/coordinate/2026-12-12-share-scan.py"

echo "== The script still cannot be given a comment's text"
if grep -qE -- '--body[^-]' "$HERE/2026-12-06-post-review.sh"; then fail "post-review names --body"; else pass "post-review takes no --body"; fi

echo
if [ "$fails" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$fails check(s) failed."
exit 1
