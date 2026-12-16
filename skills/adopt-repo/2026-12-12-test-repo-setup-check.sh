#!/usr/bin/env bash
# Test of the read-only setup check (2026-12-12-repo-setup-check.py, KIT-190, session 61). CI runs it by pattern.
#
# It builds made-up repos in a temporary folder: an empty repo, a repo with everything, a repo
# with its own CLAUDE.md that must not be overwritten, a repo whose main deploys to production,
# and a repo whose Ledger mirror is on. It checks each report, and that the check changes
# nothing. No network, no push: "on GitHub" is a remote-tracking ref made with update-ref.
# Portable: no stat, sed -i, date or readlink.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
CHECK="$HERE/2026-12-12-repo-setup-check.py"
TEMPLATE="$(cd "$HERE/../../templates/project" && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/zeroe-setup-check-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
pass=0; fails=0

ok()  { pass=$((pass + 1)); echo "ok    | $1"; }
bad() { fails=$((fails + 1)); echo "WRONG | $1"; }
# jget <file> <python expression over r>: prints the value.
jget() { python3 -I -c 'import json,sys; r=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$1" "$2"; }
is()  { local got; got="$(jget "$2" "$3")"; if [ "$got" = "$4" ]; then ok "$1"; else bad "$1 (got '$got', want '$4')"; fi; }
report() { python3 -I "$CHECK" check "$1" --format json > "$2" 2> "$TMP/err" || { bad "check failed on $1"; cat "$TMP/err"; }; }
# A fingerprint of a repo: every file's bytes, .git included, so any write shows.
print_tree() { (cd "$1" && find . -type f | LC_ALL=C sort | while IFS= read -r f; do printf '%s ' "$f"; cksum < "$f"; done); }
newrepo() { mkdir -p "$1"; git -C "$1" init -q -b main; git -C "$1" config user.email test@example.invalid; git -C "$1" config user.name Test; }
commit_all() { git -C "$1" add -A && git -C "$1" commit -q -m "made-up state"; }
on_github() { for b in "$@"; do git -C "$R" update-ref "refs/remotes/origin/$b" HEAD; done; }

LEDGER_SECTION='## Project Ledger — rules of engagement'

echo "== 1. an empty repo"
R="$TMP/empty"; newrepo "$R"
print_tree "$R" > "$TMP/before"
report "$R" "$TMP/r1.json"
print_tree "$R" > "$TMP/after"
if cmp -s "$TMP/before" "$TMP/after"; then ok "the check wrote nothing in the empty repo"; else bad "the check changed the empty repo"; fi
is "seven pieces reported" "$TMP/r1.json" 'len(r["pieces"])' 7
is "all seven missing" "$TMP/r1.json" 'r["counts"]["missing"]' 7
is "none present" "$TMP/r1.json" 'r["counts"]["present"]' 0
is "it plans to copy CLAUDE.md" "$TMP/r1.json" 'any(w["path"]=="CLAUDE.md" and w["action"]=="copy" for w in r["writes"])' True
is "it plans the Ledger bootstrap" "$TMP/r1.json" 'any(w["action"]=="zeroe-ledger-bootstrap" for w in r["writes"])' True
is "a missing README is copied before indexing" "$TMP/r1.json" '[w["action"] for w in r["writes"] if w["path"]=="README.md"]' "['copy', 'append']"
is "it does not switch the guard on before prod exists" "$TMP/r1.json" 'any(w["action"]=="set-hooks-path" for w in r["writes"])' False
is "no main yet: the person decides" "$TMP/r1.json" '[p["action"] for p in r["person_steps"]]' "['decide-main']"
is "no production hold" "$TMP/r1.json" 'r["production"]["hold"]' False

echo "== 2. a repo with everything"
R="$TMP/full"; mkdir -p "$R"; cp -R "$TEMPLATE/." "$R/"; newrepo "$R"
printf '\n%s\n\nRead KIT-CONTRACT.md first.\n' "$LEDGER_SECTION" >> "$R/CLAUDE.md"
mkdir -p "$R/.ledger"; printf '{"prefix":"DEMO","session":0,"mirror":{"adapter":"none"}}\n' > "$R/.ledger/ledger.json"
commit_all "$R"; on_github main prod
git -C "$R" config core.hooksPath hooks
report "$R" "$TMP/r2.json"
is "all seven present" "$TMP/r2.json" 'r["counts"]["present"]' 7
is "no writes planned" "$TMP/r2.json" 'len(r["writes"])' 0
is "current starter has no standing review" "$TMP/r2.json" 'r["outdated_rules"]' "[]"
is "no steps for the person" "$TMP/r2.json" 'len(r["person_steps"])' 0
is "the template's workflow is not a production deploy of main" "$TMP/r2.json" 'r["production"]["deploys_main"]' no
print_tree "$R" > "$TMP/before"
report "$R" "$TMP/r2b.json"
print_tree "$R" > "$TMP/after"
if cmp -s "$TMP/before" "$TMP/after" && cmp -s "$TMP/r2.json" "$TMP/r2b.json"; then ok "a second run changes nothing and says the same"; else bad "a second run differed"; fi
python3 -I "$CHECK" check "$R" > "$TMP/t2.txt"
if grep -qF "| Step | What I found | What I'll do and why | What you need to do |" "$TMP/t2.txt"; then ok "the table has decision 91's four columns"; else bad "the table header is wrong"; fi
if grep -qF "Pieces: 7 present, 0 missing, 0 differ. Planned writes: 0." "$TMP/t2.txt"; then ok "the table ends with the counts"; else bad "no counts line"; cat "$TMP/t2.txt"; fi

echo "== 2a. an older starter that still requires a review comment"
cp "$R/CLAUDE.md" "$TMP/current"
old='- Stop at an open pull request. Merge once an independent review finds nothing blocking and the comment starts `Coordinator review: PASS at <full 40-character head sha>`.'
sed '/^# Working rules$/q' "$TMP/current" > "$R/CLAUDE.md"
printf '%s\n%s\n' "$old" "$LEDGER_SECTION" >> "$R/CLAUDE.md"
cp "$R/CLAUDE.md" "$TMP/old"
report "$R" "$TMP/old.json"
is "old starter marked different with a PR offer" "$TMP/old.json" 'any(p["piece"]=="claude-md" and p["status"]=="differs" and "pull request" in p["plan"] for p in r["pieces"])' True
is "the offer never schedules a write" "$TMP/old.json" 'r["writes"]' "[]"
if cmp -s "$TMP/old" "$R/CLAUDE.md"; then ok "old rules untouched"; else bad "old rules changed"; fi
cp "$TMP/current" "$R/CLAUDE.md"
printf '\n## History\n%s\n' "$old" >> "$R/CLAUDE.md"
report "$R" "$TMP/history.json"
is "a historical example outside the rules is ignored" "$TMP/history.json" 'r["counts"]["differs"]' 0
cp "$TMP/current" "$R/CLAUDE.md"

echo "== Old review wording scattered through a connected project"
R="$TMP/scattered"; cp -R "$TMP/full" "$R"
printf '# Working rules\n- The review runs them too, and a failed case blocks the merge.\n' > "$R/CLAUDE.md"
printf '1. The coordinator merges it once the checks pass and an independent review finds nothing blocking.\n' > "$R/README.md"
printf '# scripts/check.sh runs on it, it is reviewed, and only the coordinator merges it into main.\n' > "$R/.github/dependabot.yml"
printf '%s\n' '- qa-reviewer agent: <!-- result -->' > "$R/.github/pull_request_template.md"
for file in "$R"/.github/workflows/*.yml; do
  printf '# The coordinator merges a change to it after review\n' >> "$file"
done
report "$R" "$TMP/scattered.json"
is "six affected files with line numbers" "$TMP/scattered.json" 'len(set(s.split(":")[0] for s in r["outdated_rules"] if s.split(":")[1].isdigit()))' 6
python3 -I "$CHECK" check "$R" > "$TMP/offer"
if [ "$(grep -c 'Offer one pull request' "$TMP/offer")" = 1 ]; then ok "one offer covers all lines"; else bad "one offer expected"; fi
R="$TMP/full"

echo "== 2b. the same repo before prod exists"
git -C "$R" update-ref -d refs/remotes/origin/prod; git -C "$R" config --unset core.hooksPath
report "$R" "$TMP/r2c.json"
is "prod missing: the person pushes it" "$TMP/r2c.json" '[p["command"] for p in r["person_steps"]]' "['git push origin main:prod']"
is "the guard waits for prod" "$TMP/r2c.json" 'any(w["action"]=="set-hooks-path" for w in r["writes"])' False
on_github prod
report "$R" "$TMP/r2d.json"
is "once prod exists, the guard is switched on" "$TMP/r2d.json" 'any(w["action"]=="set-hooks-path" for w in r["writes"])' True

echo "== 3. a repo with its own CLAUDE.md"
R="$TMP/own"; newrepo "$R"; mkdir -p "$R/src"
printf '# Our project\n\nOur own rules, written by the owner.\n' > "$R/CLAUDE.md"
printf 'export default function App() { return null; }\n' > "$R/src/App.tsx"
printf '# Our readme\n' > "$R/README.md"
commit_all "$R"; on_github main
cp "$R/CLAUDE.md" "$TMP/claude-before"
report "$R" "$TMP/r3.json"
if cmp -s "$R/CLAUDE.md" "$TMP/claude-before"; then ok "CLAUDE.md is byte for byte as before"; else bad "CLAUDE.md changed"; fi
is "no write overwrites or copies over an existing file" "$TMP/r3.json" '[w["path"] for w in r["writes"] if w["action"]=="copy" and w["path"] in ("CLAUDE.md","README.md")]' "[]"
is "CLAUDE.md differs, not missing" "$TMP/r3.json" '[p["status"] for p in r["pieces"] if p["piece"]=="claude-md"][0]' differs
is "CLAUDE.md writes are appends only" "$TMP/r3.json" 'sorted({w["action"] for w in r["writes"] if w["path"]=="CLAUDE.md"})' "['append']"
is "a repo with screens needs the Design system line" "$TMP/r3.json" 'any(w.get("what")=="Design system: line" for w in r["writes"])' True
is "README.md is the repo's own" "$TMP/r3.json" '[p["files"]["README.md"] for p in r["pieces"] if p["piece"]=="template-files"][0]' differs
is "one Ledger append to the existing README" "$TMP/r3.json" '[(w["piece"], w["action"], w["what"]) for w in r["writes"] if w["path"]=="README.md"]' "[('ledger', 'append', 'Where are we?')]"
python3 -I "$CHECK" check "$R" > "$TMP/t3.txt"
if grep -Fq 'appends the "Where are we?" block to README.md and changes or removes nothing else there' "$TMP/t3.txt" &&
   ! grep -Fq 'stay as they are' "$TMP/t3.txt" &&
   grep -Fq "Planned writes: $(jget "$TMP/r3.json" 'len(r["writes"])')." "$TMP/t3.txt"; then
  ok "the plan discloses and counts the README append before approval"
else bad "the table misstates the README change"; fi
is "main on GitHub, prod missing: the person pushes prod" "$TMP/r3.json" '[p["action"] for p in r["person_steps"]]' "['push-prod']"

echo "== 3a. local push rules before and after adding the kit's rules"
printf '%s\n' 'Only prod deploys. Agents never push to main or prod themselves.' >> "$R/CLAUDE.md"
cat >> "$R/README.md" <<'EOF'
| `hooks/pre-push` | Guard that stops a push to `main` or `prod` from this computer. |
The pre-push guard refuses a direct push to `main` or to `prod`, so every change goes through a pull request.
Never push directly to `main`.
Do it in this order: the guard refuses any push to `main` or `prod`, so set it up afterwards.
Never push to prod. Prefer a pull request into main.
Direct pushes to main are not allowed during a freeze.
Should we forbid direct pushes to main?
```text
No direct pushes to main.
```
## History
Direct pushes to main are forbidden.
EOF
report "$R" "$TMP/planned.json"
is "only clear bans conflict with planned worker rules" "$TMP/planned.json" 'r.get("push_conflicts")' "['CLAUDE.md:4', 'README.md:2', 'README.md:3', 'README.md:4', 'README.md:5']"
printf '%s\n' '# Working rules' >> "$R/CLAUDE.md"
report "$R" "$TMP/local.json"
is "no conflict without an existing or planned allowance" "$TMP/local.json" 'r.get("push_conflicts", [])' "[]"
sed -n '/^# Working rules$/,$p' "$TEMPLATE/CLAUDE.md" | tail -n +2 >> "$R/CLAUDE.md"
printf '%s\n' "$LEDGER_SECTION" >> "$R/CLAUDE.md"
mkdir "$R/.ledger"; printf '{}\n' > "$R/.ledger/ledger.json"
print_tree "$R" > "$TMP/before"
report "$R" "$TMP/conflict.json"
python3 -I "$CHECK" check "$R" > "$TMP/conflict.txt"
print_tree "$R" > "$TMP/after"
is "owner decides even after adoption" "$TMP/conflict.json" 'any(p["action"]=="resolve-push-conflict" for p in r["person_steps"])' True
is "no rewrite or second README append" "$TMP/conflict.json" '[w for w in r["writes"] if w["path"]=="README.md" or w.get("what")=="worker rules"]' "[]"
if grep -Fq '| Push rule conflict | CLAUDE.md:4, README.md:2, README.md:3, README.md:4, README.md:5 |' "$TMP/conflict.txt" &&
   cmp -s "$TMP/before" "$TMP/after"; then
  ok "the table lists each conflict and leaves both files untouched"
else bad "missing conflict or changed local rules"; fi

echo "== 4. a repo whose main deploys to production"
R="$TMP/deploys"; newrepo "$R"; mkdir -p "$R/.github/workflows"
printf 'name: Deploy\non:\n  push:\n    branches:\n      - main\njobs:\n  ship:\n    runs-on: ubuntu-latest\n    steps:\n      - run: npx wrangler deploy\n' > "$R/.github/workflows/deploy.yml"
commit_all "$R"; on_github main
report "$R" "$TMP/r4.json"
is "main deploys to production" "$TMP/r4.json" 'r["production"]["deploys_main"]' deploys
is "the hold is reported" "$TMP/r4.json" 'r["production"]["hold"]' True
is "the owner's step is to agree the split" "$TMP/r4.json" 'any(p["action"]=="agree-split" for p in r["person_steps"])' True
python3 -I "$CHECK" check "$R" > "$TMP/t4.txt"
if grep -qF "Agents do not merge into main until the owner agrees" "$TMP/t4.txt"; then ok "the table says agents do not merge"; else bad "the table has no hold line"; fi
printf 'on: push\njobs:\n  d:\n    environment: production\n' > "$R/.github/workflows/deploy.yml"
report "$R" "$TMP/r4b.json"
is "on: push with a production environment counts as deploying main" "$TMP/r4b.json" 'r["production"]["deploys_main"]' deploys
printf 'on:\n  push:\n    branches: [prod]\njobs:\n  d:\n    steps:\n      - run: npx wrangler deploy\n' > "$R/.github/workflows/deploy.yml"
report "$R" "$TMP/r4c.json"
is "a deploy on prod only is no hold" "$TMP/r4c.json" 'r["production"]["deploys_main"]' no
printf 'on:\n  push:\n    branches: [main, prod]\njobs:\n  checks:\n    runs-on: ubuntu-latest\n  ship:\n    if: github.ref == '"'"'refs/heads/main'"'"'\n    environment: production\n' > "$R/.github/workflows/deploy.yml"
report "$R" "$TMP/r4e.json"
is "a deploy job gated to main, in a workflow on main and prod, deploys main" "$TMP/r4e.json" 'r["production"]["deploys_main"]' deploys
printf 'on:\n  push:\n    branches: [main, prod]\njobs:\n  checks:\n    runs-on: ubuntu-latest\n  ship:\n    if: github.ref == '"'"'refs/heads/prod'"'"'\n    environment: production\n' > "$R/.github/workflows/deploy.yml"
report "$R" "$TMP/r4f.json"
is "the same job gated to prod does not" "$TMP/r4f.json" 'r["production"]["deploys_main"]' no
printf '{}\n' > "$R/vercel.json"
report "$R" "$TMP/r4d.json"
is "host settings with no deploying workflow are unknown, and held" "$TMP/r4d.json" '(r["production"]["deploys_main"], r["production"]["hold"])' "('unknown', True)"

echo "== 5. the mirror's pages and status-sync's (decision 82)"
R="$TMP/mirror"; newrepo "$R"; mkdir -p "$R/.ledger"
printf '{"mirror":{"adapter":"atlassian","confluenceSpace":"DEMO","confluence":{"hub":"111","build_status":"222","roadmap":"","sessions":{"01":"444"}}}}\n' > "$R/.ledger/ledger.json"
python3 -I "$CHECK" mirror-pages "$R" > "$TMP/m.json"
is "the mirror owns the three page IDs it holds" "$TMP/m.json" 'r["pages"]' "['111', '222', '444']"
python3 -I "$CHECK" overlap "$R" --pages 222,333 > "$TMP/o.json"
is "status-sync keeps only pages the mirror does not own" "$TMP/o.json" '(r["keep"], r["mirror_owns"])' "(['333'], ['222'])"
printf '{"mirror":{"adapter":"none","confluence":{"hub":"111"}}}\n' > "$R/.ledger/ledger.json"
python3 -I "$CHECK" overlap "$R" --pages 111 > "$TMP/o2.json"
is "with the mirror off it owns nothing" "$TMP/o2.json" 'r["keep"]' "['111']"

echo "== Adopt an existing checkout without a bot or template"
if grep -q 'setup-mac/SKILL.md#project-bot-home' "$HERE/SKILL.md" && grep -q 'client or unknown ownership' "$HERE/SKILL.md"; then
  ok "adoption keeps the ownership stop before optional Home setup"
else bad "adoption is missing project setup"; fi
(
  export ZEROE_AGENTIC_DIR="$TMP/local" PATH="$TMP/bin:$PATH"
  mkdir "$TMP/bin"
  printf '%s\n' '#!/bin/sh' 'test "$*" = "orchestration run-current --environment local --json" || exit 1' \
    'cat "$ZEROE_AGENTIC_DIR/current.json"' > "$TMP/bin/orca"
  mkdir "$ZEROE_AGENTIC_DIR"
  printf '%s\n' '{"ok":true,"result":{"runId":"run_adopt"}}' > "$ZEROE_AGENTIC_DIR/current.json"
  chmod +x "$TMP/bin/orca"
  cd "$TMP/empty" || exit 1
  git remote add origin git@github.com:example/existing.git || exit 1
  state="$HERE/../coordinate/2026-12-06-round-state.py"
  python3 -I "$state" init run_adopt --repo example/existing --repo-path "$PWD" >/dev/null || exit 1
  python3 -I "$state" project-chat run_adopt --repo example/existing --repo-path "$PWD" --chat c1 --register >/dev/null || exit 1
  for chat in c1 c1 other; do
    python3 -I "$state" project-chat run_adopt --repo example/existing --repo-path "$PWD" --chat "$chat" >/dev/null 2>&1
    rc=$?
    if [ "$chat" = c1 ]; then [ "$rc" = 0 ] || exit 1
    else [ "$rc" = 3 ] || exit 1; fi
  done
  test "$(python3 -I "$state" get run_adopt project_chat)" = c1 && test ! -e CLAUDE.md
) && ok "adoption reuses a chat on repeat setup" || bad "failed to connect existing repo"

echo "== 6. refusals"
if python3 -I "$CHECK" check "$TMP/nope" >/dev/null 2>&1; then bad "a missing folder was accepted"; else [ $? -eq 2 ] && ok "a missing folder is refused with exit 2" || bad "wrong exit code"; fi
if python3 -I "$CHECK" check "$TMP/empty" --format xml >/dev/null 2>&1; then bad "a bad format was accepted"; else ok "a bad option is refused"; fi

echo
echo "$pass passed, $fails failed"
if [ "$fails" -ne 0 ]; then echo "TEST FAILED: $0"; exit 1; fi
