#!/bin/sh
# Checks the client facts helper (KIT-219) on stand-ins, no network: a project with a
# client facts home gets the right topic files with a source line per fact; a project
# with none gets nothing; duplicates, secrets and a link-style home are handled.
cd "$(dirname "$0")/../.." || exit 1
H=skills/knowledge-extraction/2026-12-12-client-facts.py
pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; }
has() { if grep -qF -- "$3" "$2"; then ok; else bad "$1: '$3' not in $2"; fi; }

T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
P="$T/with-home"
mkdir -p "$P/docs/client"
printf -- '- **Client facts:** `docs/client/`. Notes.\n' > "$P/CLAUDE.md"
cat > "$T/facts.json" <<'EOF'
[
 {"topic":"systems","fact":"Bookings run in a hosted calendar system","source":"call transcript 2026-12-10, minute 12","date":"2026-12-10"},
 {"topic":"limits","fact":"At most 500 messages a day","source":"email thread Rates, second message","date":"2026-12-11"},
 {"topic":"rules","fact":"Reminders must stop after a cancellation","source":"call transcript 2026-12-10, minute 31","date":"2026-12-10"}
]
EOF
python3 -I "$H" write "$P" "$T/facts.json" > "$T/out" 2>&1
has "reports adds" "$T/out" '"limits": 1'
for t in systems limits rules; do
  if [ -s "$P/docs/client/$t.md" ]; then ok; else bad "$t.md not written"; fi
done
if [ -e "$P/docs/client/data.md" ]; then bad "data.md written with no data fact"; else ok; fi
has "source line" "$P/docs/client/systems.md" "(source: call transcript 2026-12-10, minute 12; 2026-12-10)"
has "source line 2" "$P/docs/client/limits.md" "(source: email thread Rates, second message; 2026-12-11)"
# Every fact line carries a source.
if grep '^- ' "$P"/docs/client/*.md | grep -v '(source: ' | grep -q .; then bad "a fact has no source"; else ok; fi
# Running again adds nothing.
python3 -I "$H" write "$P" "$T/facts.json" > "$T/out2" 2>&1
has "duplicates skipped" "$T/out2" "duplicates skipped: 3"
n=$(grep -c '^- ' "$P/docs/client/rules.md")
[ "$n" = 1 ] && ok || bad "rules.md has $n facts after a second run"

# A secret and a bad topic are refused and not written.
cat > "$T/bad.json" <<'EOF'
[{"topic":"systems","fact":"The api key: abc123secretvalue","source":"call","date":"2026-12-10"},
 {"topic":"gossip","fact":"Something","source":"call","date":"2026-12-10"}]
EOF
python3 -I "$H" write "$P" "$T/bad.json" > "$T/out3" 2>&1
rc=$?
[ "$rc" = 1 ] && ok || bad "refused facts should exit 1, got $rc"
if grep -q abc123 "$P"/docs/client/*.md; then bad "secret was written"; else ok; fi

# Each realistic secret form is refused, not written and not printed; a plain mention passes.
cat > "$T/forms.json" <<'EOF'
[{"topic":"systems","fact":"The admin password is hunter2zebra","source":"call","date":"2026-12-10"},
 {"topic":"systems","fact":"Connect with postgres://app:s3cretpw@db.example.invalid/main","source":"call","date":"2026-12-10"},
 {"topic":"systems","fact":"Send the header Bearer qwertyuiop123","source":"call","date":"2026-12-10"},
 {"topic":"systems","fact":"Token JWTHERE","source":"call","date":"2026-12-10"},
 {"topic":"gossip","fact":"Odd topic with token is 9f8e7d6c5b","source":"call","date":"2026-12-10"},
 {"topic":"rules","fact":"They reset passwords monthly","source":"call","date":"2026-12-10"}]
EOF
# The JWT is built here so no token-shaped line sits in the file for the share scan.
sed "s/JWTHERE/eyJ$(printf 'hbGciOiJIUzI1NiJ9').eyJzdWIiOiIxIn0.sig/" "$T/forms.json" > "$T/forms2.json"
python3 -I "$H" write "$P" "$T/forms2.json" > "$T/out4" 2>&1
rc=$?
[ "$rc" = 1 ] && ok || bad "secret forms should exit 1, got $rc"
for s in hunter2 s3cretpw qwertyuiop eyJhbGci 9f8e7d6c; do
  if grep -rq "$s" "$P"/docs/client/ "$T/out4"; then bad "'$s' was written or printed"; else ok; fi
done
has "ordinary password mention written" "$P/docs/client/rules.md" "They reset passwords monthly"
if grep -q "Odd topic" "$T/out4"; then bad "bad-topic fact text printed"; else ok; fi
n=$(grep -c '^refused:' "$T/out4")
[ "$n" = 5 ] && ok || bad "expected 5 refused lines, got $n"

# No client facts home: one line, nothing written.
for variant in none link missing; do
  Q="$T/$variant"
  mkdir -p "$Q"
  case $variant in
    none) printf 'Rules only.\n' > "$Q/CLAUDE.md" ;;
    link) printf -- '- **Client facts:** `https://example.invalid/page`.\n' > "$Q/CLAUDE.md" ;;
    missing) printf -- '- **Client facts:** `docs/client/`.\n' > "$Q/CLAUDE.md" ;;
  esac
  python3 -I "$H" write "$Q" "$T/facts.json" > "$T/o" 2>&1
  has "$variant says so" "$T/o" "No client facts home"
  [ "$(wc -l < "$T/o" | tr -d ' ')" = 1 ] && ok || bad "$variant: not one line"
  if [ -e "$Q/docs" ]; then bad "$variant: wrote something"; else ok; fi
done

# The skill and the discovery skill mention the helper and the call.
has "skill names helper" skills/knowledge-extraction/SKILL.md "2026-12-12-client-facts.py"
has "discovery calls it" skills/discovery/SKILL.md "knowledge-extraction"

echo "client facts: $pass passed, $fail failed"
[ "$fail" = 0 ]
