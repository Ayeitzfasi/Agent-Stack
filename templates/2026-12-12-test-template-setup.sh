#!/usr/bin/env bash
# Tests the starter template's workspace setup (plan task "Template: workspace setup, secrets
# and seed data", KIT-167): scripts/setup.sh, the secrets link, the seed data, .gitignore and
# orca.yaml's setup and archive scripts. It copies the template to a temporary folder with a
# made-up HOME, so it never reads or writes this Mac's real secrets folder.
#
#   bash templates/2026-12-12-test-template-setup.sh
#
# Part 1 needs no network: the copy has no package.json and a stand-in check.sh that counts its
# runs. Part 2 runs the real template (npm ci and the real check.sh) twice, and prints SKIPPED
# when npm, the npm registry or the template's package-lock.json is not there.
# Exit 0 when every case is right.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd -P)"
tpl="$here/project"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/test-template-setup.XXXXXX")" || exit 1
trap 'chmod -R u+rwx "$tmp" 2>/dev/null; rm -rf "$tmp"' EXIT
tmp="$(cd "$tmp" && pwd -P)"
export HOME="$tmp/home"
mkdir -p "$HOME"
unset ZEROE_AGENTIC_DIR ZEROE_REPO_NAME SEED_DATA_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

ok=0; bad=0
pass() { echo "OK: $*"; ok=$((ok + 1)); }
fail() { echo "FAIL: $*"; bad=$((bad + 1)); }

# A copy of the template as a git repo named <name>, with one commit on main.
copy() {
  local dir="$tmp/$1"
  mkdir -p "$dir"
  cp -R "$tpl/." "$dir/"
  git -C "$dir" init -q -b main
  git -C "$dir" add -A && git -C "$dir" commit -qm "from the template"
}
# The copy without npm: no package files, and a check.sh that only counts its runs.
offline() {
  local dir="$tmp/$1"
  rm -f "$dir/package.json" "$dir/package-lock.json"
  printf '#!/usr/bin/env bash\necho run >> "%s"\necho "stand-in checks passed"\n' "$tmp/$1.checks" > "$dir/scripts/check.sh"
  git -C "$dir" add -A && git -C "$dir" commit -qm "offline stand-ins"
}
checks() { [ -f "$tmp/$1.checks" ] && wc -l < "$tmp/$1.checks" | tr -d ' ' || echo 0; }
# Runs setup in the copy; its exit code in $rc, its output in $tmp/out.
setup() { ( cd "$tmp/$1" && bash scripts/setup.sh ) > "$tmp/out" 2>&1; rc=$?; }
# Every file under the copy but .git, with its contents' hash and link target: a "nothing changed" check.
snapshot() {
  ( cd "$tmp/$1" && find . -path ./.git -prune -o -print | LC_ALL=C sort | while IFS= read -r f; do
      if [ -L "$f" ]; then printf '%s -> %s\n' "$f" "$(readlink "$f")"
      elif [ -f "$f" ]; then printf '%s %s\n' "$f" "$(cksum < "$f")"
      else printf '%s/\n' "$f"; fi
    done )
}
secrets_for() { printf '%s/.zeroe-agentic/secrets/%s' "$HOME" "$1"; }
make_secrets() {
  local d; d="$(secrets_for "$1")"
  mkdir -p "$d" && chmod 700 "$HOME/.zeroe-agentic" "$HOME/.zeroe-agentic/secrets" "$d"
  printf '%s\n' "$2" > "$d/.env" && chmod 600 "$d/.env"
}

echo "== The files"
for f in .gitignore .env.example orca.yaml scripts/setup.sh scripts/seed/2026-12-12-load.sh \
         scripts/seed/2026-12-12-sample-data.json docs/2026-12-12-secrets.md; do
  if [ -f "$tpl/$f" ]; then pass "exists: $f"; else fail "missing: $f"; fi
done
for f in scripts/setup.sh scripts/seed/2026-12-12-load.sh; do
  if bash -n "$tpl/$f"; then pass "bash -n $f"; else fail "bash -n $f"; fi
done
grep -q 'scripts/setup.sh' "$tpl/CLAUDE.md" && pass "CLAUDE.md names scripts/setup.sh" || fail "CLAUDE.md does not name scripts/setup.sh"
# KIT-515: a /coordinate round has nobody to answer, so the rules must say it runs unattended and skips the start steps.
grep -E '/coordinate.*unattended' "$tpl/CLAUDE.md" | grep -q 'skips' && pass "CLAUDE.md names /coordinate rounds as unattended, skipping the start steps" || fail "CLAUDE.md lacks the line naming /coordinate rounds as unattended"
setup_line="$(sed -n 's/^  setup: //p' "$tpl/orca.yaml")"
archive_line="$(sed -n 's/^  archive: //p' "$tpl/orca.yaml")"
[ "$setup_line" = "bash scripts/setup.sh" ] && pass "orca.yaml's setup script is bash scripts/setup.sh" || fail "orca.yaml's setup is '$setup_line'"
grep -qx 'setupAgentStartupPolicy: wait-for-setup' "$tpl/orca.yaml" && pass "orca.yaml waits for setup before the agent" || fail "orca.yaml lacks setupAgentStartupPolicy: wait-for-setup"
if grep -E '^[A-Za-z_][A-Za-z0-9_]*=' "$tpl/.env.example" | grep -viqE '=(development|http://localhost:[0-9]+|\.local/seed|made-up.*)$'; then
  fail ".env.example has a value that is not a made-up default"
else pass ".env.example holds only made-up values"; fi

echo "== Part 1, no network: setup in a fresh copy"
copy p1; offline p1
setup p1
[ "$rc" -eq 0 ] && pass "setup with no secrets file and nothing required exits 0" || { fail "setup exit $rc"; cat "$tmp/out"; }
[ ! -e "$tmp/p1/.env" ] && [ ! -L "$tmp/p1/.env" ] && pass "no secrets file: .env is not linked" || fail ".env was made with no secrets file"
grep -q 'is not linked' "$tmp/out" && pass "it says .env is not linked" || fail "no line about the missing link"
[ "$(checks p1)" = 1 ] && pass "check.sh ran once" || fail "check.sh ran $(checks p1) times"

make_secrets p1 "APP_ENV=development"
setup p1
[ "$rc" -eq 0 ] && pass "setup with a secrets file exits 0" || { fail "setup exit $rc"; cat "$tmp/out"; }
[ "$(readlink "$tmp/p1/.env" 2>/dev/null)" = "$(secrets_for p1)/.env" ] && pass ".env links to ~/.zeroe-agentic/secrets/<repo>/.env" || fail ".env links to '$(readlink "$tmp/p1/.env" 2>/dev/null)'"
( cd "$tmp/p1" && git check-ignore -q .env ) && pass "git check-ignore .env" || fail ".env is not ignored"
[ -z "$(git -C "$tmp/p1" status --porcelain)" ] && pass "git status is clean after setup (nothing set up shows as a change)" || { fail "git status after setup:"; git -C "$tmp/p1" status --porcelain; }
cmp -s "$tmp/p1/scripts/seed/2026-12-12-sample-data.json" "$tmp/p1/.local/seed/2026-12-12-sample-data.json" && pass "the seed data loaded into .local/seed" || fail "the seed data did not load"
[ "$(checks p1)" = 2 ] && pass "check.sh ran once more" || fail "check.sh ran $(checks p1) times in all"

before="$(snapshot p1)"
setup p1
[ "$rc" -eq 0 ] && pass "setup run a second time exits 0" || { fail "second run exit $rc"; cat "$tmp/out"; }
[ "$before" = "$(snapshot p1)" ] && pass "the second run changed no file" || fail "the second run changed files"
grep -q 'already links' "$tmp/out" && grep -q '0 file(s) into .local/seed, 1 already there' "$tmp/out" && pass "the second run says the link and the seed were already there" || { fail "second run output:"; cat "$tmp/out"; }

echo "== Part 1: ignore rules"
for f in .env.local .env.production node_modules/x report/x dist/x .DS_Store a.zip .local/seed/x; do
  ( cd "$tmp/p1" && git check-ignore -q "$f" ) && pass "ignored: $f" || fail "not ignored: $f"
done
( cd "$tmp/p1" && git check-ignore -q .env.example ) && fail ".env.example is ignored" || pass "not ignored: .env.example"

echo "== Part 1: a missing secret stops setup with its name"
printf '\n# required. A made-up sandbox key for this test.\nTEST_SANDBOX_KEY=made-up-key-0000\n' >> "$tmp/p1/.env.example"
n="$(checks p1)"
setup p1
[ "$rc" -ne 0 ] && grep -q 'Missing secret TEST_SANDBOX_KEY' "$tmp/out" && pass "a required variable the secrets file lacks stops setup, naming it" || { fail "missing secret: exit $rc"; cat "$tmp/out"; }
[ "$(checks p1)" = "$n" ] && pass "it stopped before the checks" || fail "the checks ran after a missing secret"
printf 'TEST_SANDBOX_KEY=""\n' >> "$(secrets_for p1)/.env"
setup p1
[ "$rc" -ne 0 ] && grep -q 'Missing secret TEST_SANDBOX_KEY' "$tmp/out" && pass "an empty value counts as missing" || { fail "empty value: exit $rc"; cat "$tmp/out"; }
printf 'TEST_SANDBOX_KEY=made-up-value-for-the-test\n' >> "$(secrets_for p1)/.env"
setup p1
[ "$rc" -eq 0 ] && pass "with the value added, setup passes" || { fail "with the value: exit $rc"; cat "$tmp/out"; }
grep -q 'made-up-value-for-the-test' "$tmp/out" && fail "setup printed a secret's value" || pass "setup never prints a secret's value"
chmod 640 "$(secrets_for p1)/.env"
setup p1
[ "$rc" -ne 0 ] && grep -q 'can be read by other users' "$tmp/out" && pass "a secrets file others can read stops setup" || { fail "readable secrets: exit $rc"; cat "$tmp/out"; }
chmod 600 "$(secrets_for p1)/.env"

copy p2; offline p2
printf '\n# required. A made-up key.\nTEST_SANDBOX_KEY=made-up-key-0000\n' >> "$tmp/p2/.env.example"
setup p2
[ "$rc" -ne 0 ] && grep -q 'Missing secret TEST_SANDBOX_KEY: there is no secrets file' "$tmp/out" && pass "no secrets file and a required variable: stops, naming it" || { fail "no secrets file: exit $rc"; cat "$tmp/out"; }

echo "== Part 1: setup never overwrites a real .env"
copy p3; offline p3
printf 'LOCAL=1\n' > "$tmp/p3/.env"
make_secrets p3 "APP_ENV=development"
setup p3
[ "$rc" -ne 0 ] && grep -q 'real file' "$tmp/out" && [ ! -L "$tmp/p3/.env" ] && [ "$(cat "$tmp/p3/.env")" = "LOCAL=1" ] && pass "a real .env stops setup and is left as it was" || { fail "real .env: exit $rc"; cat "$tmp/out"; }
mv "$tmp/p3/.env" "$tmp/p3-env-moved"
ln -s "$tmp/elsewhere" "$tmp/p3/.env"
setup p3
[ "$rc" -ne 0 ] && grep -q 'not to this repo' "$tmp/out" && pass "a .env link to somewhere else stops setup" || { fail "wrong link: exit $rc"; cat "$tmp/out"; }

echo "== Part 1: one setup at a time"
copy p7; offline p7
mkdir -p "$tmp/p7/.local/setup.lock"
sleep 30 & holder=$!
echo "$holder" > "$tmp/p7/.local/setup.lock/pid"
( cd "$tmp/p7" && SETUP_LOCK_WAIT=4 bash scripts/setup.sh ) > "$tmp/out" 2>&1; rc=$?
[ "$rc" -ne 0 ] && grep -q 'still working after 4s' "$tmp/out" && [ "$(checks p7)" = 0 ] && pass "a second run waits for a live one, and stops when it does not finish" || { fail "live lock: exit $rc"; cat "$tmp/out"; }
kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null
setup p7
[ "$rc" -eq 0 ] && grep -q 'taking over a lock' "$tmp/out" && [ ! -e "$tmp/p7/.local/setup.lock" ] && pass "a lock left by a run that ended is taken over, and released at the end" || { fail "stale lock: exit $rc"; cat "$tmp/out"; }
( sleep 3; rm -f "$tmp/p7/.local/setup.lock/pid"; rmdir "$tmp/p7/.local/setup.lock" ) &
mkdir "$tmp/p7/.local/setup.lock"; echo "$$" > "$tmp/p7/.local/setup.lock/pid"
setup p7
wait
[ "$rc" -eq 0 ] && grep -q 'waiting for it to finish' "$tmp/out" && pass "a second run waits for the first to finish, then carries on" || { fail "waiting run: exit $rc"; cat "$tmp/out"; }

echo "== Part 1: bad seed data stops setup"
copy p4; offline p4
printf '{ not json\n' > "$tmp/p4/scripts/seed/bad.json"
setup p4
[ "$rc" -ne 0 ] && grep -q 'bad.json is not valid JSON' "$tmp/out" && pass "a seed file that does not parse stops setup" || { fail "bad seed: exit $rc"; cat "$tmp/out"; }
copy p5; offline p5
( cd "$tmp/p5" && SEED_DATA_DIR=../outside bash scripts/seed/2026-12-12-load.sh ) > "$tmp/out" 2>&1
[ $? -ne 0 ] && [ ! -e "$tmp/outside" ] && pass "the seed loader refuses a folder outside the repo" || fail "the seed loader wrote outside the repo"

echo "== Part 1: the archive script only writes a log line"
copy p6
git -C "$tmp/p6" checkout -q -b session-99-x-unmerged
printf 'work\n' > "$tmp/p6/work.txt"
git -C "$tmp/p6" add work.txt && git -C "$tmp/p6" commit -qm "unmerged work"
printf 'not committed\n' > "$tmp/p6/draft.txt"
refs_before="$(git -C "$tmp/p6" for-each-ref --format='%(refname) %(objectname)')"
files_before="$(snapshot p6)"
( cd "$tmp/p6" && bash -c "$archive_line" ) > "$tmp/out" 2>&1
arc=$?
[ "$arc" -eq 0 ] && pass "the archive script exits 0" || fail "the archive script exit $arc"
[ "$(wc -l < "$tmp/out" | tr -d ' ')" = 1 ] && grep -q 'session-99-x-unmerged, nothing removed' "$tmp/out" && pass "it writes one log line naming the branch" || { fail "archive output:"; cat "$tmp/out"; }
[ "$refs_before" = "$(git -C "$tmp/p6" for-each-ref --format='%(refname) %(objectname)')" ] && pass "every branch and its commits are still there" || fail "the archive script changed a branch"
[ "$files_before" = "$(snapshot p6)" ] && pass "every file, uncommitted work too, is still there" || fail "the archive script changed files"

echo "== Part 2, with the network: the real template, set up twice"
if ! [ -f "$tpl/package-lock.json" ]; then
  echo "SKIPPED: the template has no package-lock.json yet, so there is nothing to install"
elif ! command -v npm >/dev/null 2>&1; then
  echo "SKIPPED: npm is not installed"
elif ! curl -s -o /dev/null -m 15 https://registry.npmjs.org/; then
  echo "SKIPPED: the npm registry cannot be reached"
else
  copy n1
  setup n1
  if [ "$rc" -eq 0 ] && [ -d "$tmp/n1/node_modules" ]; then pass "real setup, first run: installed and the checks passed"; else fail "real setup, first run exit $rc"; tail -n 30 "$tmp/out"; fi
  setup n1
  if [ "$rc" -eq 0 ] && grep -q 'dependencies already installed' "$tmp/out"; then pass "real setup, second run: install skipped, checks passed"; else fail "real setup, second run exit $rc"; tail -n 30 "$tmp/out"; fi
  [ -z "$(git -C "$tmp/n1" status --porcelain)" ] && pass "real setup leaves git status clean" || { fail "git status after real setup:"; git -C "$tmp/n1" status --porcelain; }
fi

echo "template-setup: $ok OK, $bad failed"
[ "$bad" -eq 0 ]
