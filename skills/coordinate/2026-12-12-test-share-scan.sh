#!/usr/bin/env bash
# Test of the share scan (2026-12-12-share-scan.py, KIT-141, session 46). CI runs it by pattern.
#
# It builds a throwaway git repo with a made-up personal-words file, so this test, a kit file,
# names no real person. The fake secrets are put together at run time, so this file holds none.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
TOP="$(cd "$HERE/../.." && pwd)"
SCAN="$HERE/2026-12-12-share-scan.py"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/zeroe-share-scan-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
pass=0; fails=0

ok()  { pass=$((pass + 1)); echo "ok    | $1"; }
bad() { fails=$((fails + 1)); echo "WRONG | $1"; }

# expect <name> <exit code> [text the output must hold]
expect() {
  local name="$1" want="$2" holds="${3:-}" rc
  python3 -I "$SCAN" scan --base base --repo "$R" > "$TMP/out" 2>&1; rc=$?
  if [ "$rc" -ne "$want" ]; then bad "$name (exit $rc, wanted $want)"; sed 's/^/      /' "$TMP/out"; return; fi
  if [ -n "$holds" ] && ! grep -qF -- "$holds" "$TMP/out"; then bad "$name (no '$holds' in the output)"; sed 's/^/      /' "$TMP/out"; return; fi
  ok "$name"
}

R="$TMP/repo"
mkdir -p "$R/docs" "$R/skills/tool" "$R/plan" "$R/hooks"
git -C "$R" init -q -b main
git -C "$R" config user.email test@example.invalid
git -C "$R" config user.name Test
git -C "$R" config commit.gpgsign false
OWNER=zanzibarowner                      # a made-up owner, nowhere else
printf '# test words\nname %s\ngithub-user zz-owner-gh\n' "$OWNER" > "$R/docs/2026-12-12-personal-words.txt"
printf 'echo hello\n# an old line by %s, already in the repo\n' "$OWNER" > "$R/skills/tool/run.sh"
git -C "$R" add -A && git -C "$R" commit -qm base && git -C "$R" branch base

# A change is a commit on top of base; reset after each case.
change() { git -C "$R" add -A && git -C "$R" commit -qm change; }
# git keeps no empty folder, so make the ones the cases write into again after each reset.
reset()  { git -C "$R" reset -q --hard base; git -C "$R" clean -qfd; mkdir -p "$R/plan" "$R/hooks" "$R/handoffs"; }
reset

# 1. Nothing added: passes.
expect "an empty change passes" 0 "no secret"

# 2. A planted fake GitHub token in a kit file: refused, and the token is never printed.
TOKEN="gh""p_$(printf 'A1b2C3d4%.0s' 1 2 3 4 5)"
printf 'export GH=%s\n' "$TOKEN" >> "$R/skills/tool/run.sh"; change
expect "a planted GitHub token is refused" 1 "skills/tool/run.sh:3: looks like a GitHub token"
if grep -qF "$TOKEN" "$TMP/out"; then bad "the token was printed"; else ok "the token is not printed"; fi
reset

# 3. A planted secret in the build record is refused too: the secret scan covers every file.
printf 'password = "%s"\n' "hunter2-made-up-$$-long" >> "$R/plan/notes.md"; change
expect "a planted password in plan/ is refused" 1 "plan/notes.md:1: looks like a password or token value"
reset

# 4. A planted private key block.
printf -- '-----BEGIN RSA ''PRIVATE KEY-----\n' > "$R/skills/tool/key.pem"; change
expect "a planted private key is refused" 1 "looks like a private key"
reset

# 5. The owner's name added to a kit file: refused, case ignored, the word never printed.
printf 'echo "ask Zanzibarowner first"\n' >> "$R/skills/tool/run.sh"; change
expect "the owner's name in a kit file is refused" 1 "skills/tool/run.sh:3: adds a personal detail to a kit file (name)"
if grep -qiF "$OWNER" "$TMP/out"; then bad "the personal word was printed"; else ok "the personal word is not printed"; fi
reset

# 6. The GitHub user in a kit file.
printf 'claude plugin marketplace add zz-owner-gh/kit\n' > "$R/README.md"; change
expect "the GitHub user in README.md is refused" 1 "README.md:1: adds a personal detail to a kit file (github-user)"
reset

# 7. A real-looking home path in a kit file is refused; a made-up one passes.
printf 'cd /%s/janedoe/work\n' "Users" >> "$R/skills/tool/run.sh"; change   # built at run time: this file is a kit file
expect "a home-folder path in a kit file is refused" 1 "(a home-folder path)"
reset
printf 'cd /Users/example/work\n' >> "$R/skills/tool/run.sh"; change
expect "a made-up home path (/Users/example) passes" 0
reset
printf 'cd /%s/janedoe/work\n' "home" >> "$R/skills/tool/run.sh"; change
expect "a /home/<name> path in a kit file is refused" 1 "(a home-folder path)"
reset
printf 'cd /home/runner/work\n' >> "$R/skills/tool/run.sh"; change
expect "a made-up /home path (/home/runner) passes" 0
reset

# 8. Documentation, handoffs and root rules have the same personal-data checks.
mkdir -p "$R/handoffs"
for f in plan/a.md docs/b.md handoffs/c.md CLAUDE.md KIT_OPEN_ITEMS.md KIT-CONTRACT.md; do
  printf 'asked %s on 12 Dec\n' "$OWNER" >> "$R/$f"
done
change
expect "the name in build records is refused" 1 "docs/b.md:1: adds a personal detail"
for f in plan/a.md docs/b.md handoffs/c.md CLAUDE.md KIT_OPEN_ITEMS.md KIT-CONTRACT.md; do
  if grep -Fq "$f:1: adds a personal detail" "$TMP/out"; then ok "checks $f"; else bad "skipped $f"; fi
done
reset

# 9. A CLAUDE.md that is not at the top is a kit file.
printf 'asked %s\n' "$OWNER" > "$R/skills/tool/CLAUDE.md"; change
expect "the name in skills/tool/CLAUDE.md is refused" 1 "skills/tool/CLAUDE.md:1"
reset

# 10. An unchanged old line passes: a change elsewhere in the same file adds no personal detail.
printf 'echo goodbye\n' >> "$R/skills/tool/run.sh"; change
expect "an old line with the name, unchanged, passes" 0
reset

# 11. A deliberate fake from the audit's list passes in its own file, and only there.
line=$(grep -m1 '^URL_TOKEN="ghp_madeUp' "$TOP/hooks/2026-12-06-test-hook-check.sh")
if [ -z "$line" ]; then bad "could not read the audit's fake from hooks/2026-12-06-test-hook-check.sh"; fi
printf '%s\n' "$line" > "$R/hooks/2026-12-06-test-hook-check.sh"; change
expect "an allowed fake (test-hook-check.sh URL_TOKEN) passes in its own file" 0
reset
printf '%s\n' "$line" > "$R/hooks/other-test.sh"; change
expect "the same fake in another file is refused" 1 "hooks/other-test.sh:1: looks like a GitHub token"
reset

# 11b. A real token beside an allowed fake, on the same line in the allowed file, is still refused.
cline=$(grep -m1 '^GH_TOKEN=madeUpTokenValueForTheTest ' "$TOP/skills/coordinate/2026-12-06-test-coordinate.sh")
mkdir -p "$R/skills/coordinate"
printf '%s # %s\n' "$cline" "$TOKEN" > "$R/skills/coordinate/2026-12-06-test-coordinate.sh"; change
expect "a token beside an allowed fake is refused" 1 "skills/coordinate/2026-12-06-test-coordinate.sh:1: looks like a GitHub token"
reset; mkdir -p "$R/skills/coordinate"
printf '%s\n' "$cline" > "$R/skills/coordinate/2026-12-06-test-coordinate.sh"; change
expect "that allowed fake alone passes" 0
reset

# 11c. A new kit file whose path holds a personal word is refused, even with no text line.
: > "$R/skills/tool/notes-$OWNER.md"; change
expect "a kit file named with the owner's word is refused" 1 "the file's path holds a personal detail (name)"
reset

# 11d. An added line starting with "++ " is not a file header: the lines after it stay in their file.
printf '++ b/docs/x.md\n# by %s\n' "$OWNER" >> "$R/skills/tool/run.sh"; change
expect "a '++ ' line does not move later lines to another file" 1 "skills/tool/run.sh:4: adds a personal detail to a kit file (name)"
reset

# 12. Re-check moved text even if it did not change.
git -C "$R" mv skills/tool/run.sh skills/tool/run2.sh; change
expect "renamed files are rescanned" 1 "skills/tool/run2.sh:2: adds a personal detail"
reset

# Treat a move into documentation like an addition. Only the exact declaration
# in the public list may contain its own sentinel.
git -C "$R" mv skills/tool/run.sh docs/moved.md; change
expect "moving a script into documentation is scanned" 1 "docs/moved.md:2: adds a personal detail"
reset
words=docs/2026-12-12-personal-words.txt
cp "$TOP/$words" "$R/$words"; change
expect "exact public declarations pass in the dictionary" 0
awk '$1=="name" {print $0 " extra"}' "$TOP/$words" >> "$R/$words"
change
expect "three fields make the dictionary invalid" 3 "cannot check"
# Keep two fields, but the noncanonical spacing must not qualify for an exemption.
awk '$1=="name" {print $1 "  " $2}' "$TOP/$words" > "$R/$words"
awk '$1=="name"' "$TOP/$words" > "$R/docs/copied.md"; change
expect "a public declaration elsewhere is refused" 1 "docs/copied.md:1: adds a personal detail"
if grep -Fq "$words:1: adds a personal detail" "$TMP/out"; then ok "only exact declaration spacing is exempt"
else bad "a changed declaration escaped the check"; fi
printf 'name %s\n' "$OWNER" > "$TMP/overlay"
printf '%s\n' "$OWNER" > "$R/README.md"; change
python3 -I "$SCAN" scan --base base --repo "$R" --words "$TMP/overlay" > "$TMP/out" 2>&1; rc=$?
if [ "$rc" = 1 ] && grep -q "README.md:1: adds a personal detail" "$TMP/out" && ! grep -q "$OWNER" "$TMP/out"; then
  ok "a separate overlay detects and redacts a private match"
else bad "overlay detection or redaction failed"; fi
reset

# 13. No words file: it cannot check, so it fails with 3.
git -C "$R" rm -q docs/2026-12-12-personal-words.txt; change
expect "a missing personal-words file fails (exit 3)" 3 "cannot check"
reset

# 14. A ref that starts with '-' is refused before git sees it.
python3 -I "$SCAN" scan --base=--output=x --repo "$R" > "$TMP/out" 2>&1; rc=$?
if [ "$rc" -eq 3 ]; then ok "a ref starting with '-' is refused"; else bad "a ref starting with '-' gave exit $rc"; fi

# 15. The public sentinel file provides all five kinds. Print counts only.
python3 -I "$SCAN" check-words --repo "$TOP" > "$TMP/kinds" 2>&1; rc=$?
for kind in name github-user worker-account home-user confluence-space; do
  if [ "$rc" -eq 0 ] && grep -q "^$kind [1-9]" "$TMP/kinds"; then ok "the sentinel file has a $kind word"
  else bad "the sentinel file has no $kind word (exit $rc)"; fi
done

# 16. Every tracked line of this repo: no secret outside the allow list. A new deliberate fake
#     must be added to ALLOWED_FAKES, with its file, or this fails.
if python3 -I "$SCAN" secrets-tree --repo "$TOP" > "$TMP/tree" 2>&1; then ok "the repo holds no secret outside ALLOWED_FAKES"
else bad "secrets-tree found lines outside ALLOWED_FAKES"; sed 's/^/      /' "$TMP/tree"; fi

# 17. The secret shapes come from usage.py, the one list, not a copy.
if python3 -I - "$HERE" <<'PY'
import importlib.util, sys
def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m); return m
u = load("u", sys.argv[1] + "/2026-12-08-usage.py")
s = load("s", sys.argv[1] + "/2026-12-12-share-scan.py")
sys.exit(0 if [r.pattern for _, r in s.SECRET_SHAPES] == [r.pattern for _, r in u.CODEX_SECRET_SHAPES] else 1)
PY
then ok "the secret shapes are usage.py's CODEX_SECRET_SHAPES"; else bad "the secret shapes differ from usage.py's"; fi

echo "share-scan test: $pass passed, $fails failed"
[ "$fails" -eq 0 ]
