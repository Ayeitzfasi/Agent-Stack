#!/bin/sh
# Tests the /zeroe-start Mac check (2026-12-12-mac-check.py) on stub commands (KIT-195).
# Everything it writes is under a temp folder it makes and removes.
HERE=$(cd "$(dirname "$0")" && pwd)
CHECK="$HERE/2026-12-12-mac-check.py"
PY=$(command -v python3) || { echo "python3 not found"; exit 1; }
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; }
check() { if eval "$2"; then ok; else bad "$1"; fi; }

# stub <dir> <name> <exit code> <output>
stub() {
  mkdir -p "$1"
  printf '#!/bin/sh\necho "%s"\nexit %s\n' "$4" "$3" > "$1/$2"
  chmod +x "$1/$2"
}

READY="$T/ready"
stub "$READY" claude 0 "9.9.9 (Claude Code)"
stub "$READY" orca 0 "orca"
stub "$READY" gh 0 "Logged in"
stub "$READY" git 0 "git version 9.9"
CONF="$T/conf"
mkdir -p "$CONF/plugins" "$T/hm"
printf '{"version": 2, "plugins": {"zeroe-agentic@zeroe": [{"version": "abc123def456", "lastUpdated": "2026-12-12T10:00:00.000Z"}]}}\n' > "$CONF/plugins/installed_plugins.json"

mc() { # mc <PATH> <CLAUDE_CONFIG_DIR> [--json]
  p=$1; c=$2; shift 2
  env -i HOME="$T/hm" PATH="$p" CLAUDE_CONFIG_DIR="$c" "$PY" -I "$CHECK" "$@"
}
field() { "$PY" -I -c 'import json,sys; d=json.load(open(sys.argv[1])); r=[c for c in d["checks"] if c["name"]==sys.argv[2]][0]; print(r[sys.argv[3]])' "$1" "$2" "$3"; }

# 1. All ready.
mc "$READY:/usr/bin:/bin" "$CONF" --json > "$T/o.json"; rc=$?
check "all ready: exit 0" '[ "$rc" = 0 ]'
check "all ready: ready is true" 'grep -q "\"ready\": true" "$T/o.json"'
for n in "Claude Code" "The kit" "Orca" "GitHub sign-in" "git"; do
  check "all ready: $n is ready" '[ "$(field "$T/o.json" "$n" status)" = ready ]'
  check "all ready: $n has no fix" '[ -z "$(field "$T/o.json" "$n" fix)" ]'
done
check "all ready: the kit's version is shown" '[ "$(field "$T/o.json" "The kit" found)" = "version abc123def456, updated 2026-12-12" ]'
check "all ready: the claude version is shown" '[ "$(field "$T/o.json" "Claude Code" found)" = "9.9.9 (Claude Code)" ]'
mc "$READY:/usr/bin:/bin" "$CONF" > "$T/o.md"
check "all ready: the table has a header and five rows" '[ "$(grep -c "^|" "$T/o.md")" = 7 ]'

# 2. One missing: GitHub signed out.
OUT="$T/signedout"
mkdir -p "$OUT"
cp "$READY/claude" "$READY/orca" "$READY/git" "$OUT/"
stub "$OUT" gh 1 "You are not logged into any GitHub hosts"
mc "$OUT:/usr/bin:/bin" "$CONF" --json > "$T/o.json"; rc=$?
check "signed out: exit 1" '[ "$rc" = 1 ]'
check "signed out: ready is false" 'grep -q "\"ready\": false" "$T/o.json"'
check "signed out: GitHub sign-in is missing" '[ "$(field "$T/o.json" "GitHub sign-in" status)" = missing ]'
check "signed out: its fix is gh auth login" 'field "$T/o.json" "GitHub sign-in" fix | grep -q "gh auth login"'
check "signed out: the other four stay ready" '[ "$(grep -c "\"status\": \"ready\"" "$T/o.json")" = 4 ]'

# 3. One missing: the kit not installed.
mc "$READY:/usr/bin:/bin" "$T/empty-conf" --json > "$T/o.json"; rc=$?
check "no kit: exit 1" '[ "$rc" = 1 ]'
check "no kit: the kit is missing with the install fix" '[ "$(field "$T/o.json" "The kit" status)" = missing ] && field "$T/o.json" "The kit" fix | grep -q "plugin install zeroe-agentic@zeroe"'

# 4. One missing: Orca not on PATH.
NOORCA="$T/noorca"
mkdir -p "$NOORCA"
cp "$READY/claude" "$READY/gh" "$READY/git" "$NOORCA/"
mc "$NOORCA:/usr/bin:/bin" "$CONF" > "$T/o.md"; rc=$?
check "no orca: exit 1" '[ "$rc" = 1 ]'
check "no orca: the table says Orca is missing" 'grep -q "^| Orca | missing |" "$T/o.md"'

# 5. Read-only: nothing written in HOME or the config folder.
check "read-only: HOME stays empty" '[ -z "$(ls -A "$T/hm")" ]'
check "read-only: the config folder holds only the test's file" '[ "$(cd "$CONF" && find . -type f)" = "./plugins/installed_plugins.json" ]'

# 6. Usage error.
mc "$READY:/usr/bin:/bin" "$CONF" --bogus > /dev/null 2>&1; rc=$?
check "an unknown option exits 2" '[ "$rc" = 2 ]'

echo "mac check: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
