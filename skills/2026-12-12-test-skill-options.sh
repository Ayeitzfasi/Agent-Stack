#!/bin/sh
# Checks every skills/*/SKILL.md shows its options (KIT-192, decision 88):
# an argument-hint that ends with "short", no user-invocable: false, an Options section,
# and the loop's own skills say so in their hint.
cd "$(dirname "$0")/.." || exit 1
pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; }
LOOP="coordinate fix-dispatch status-sync knowledge-extraction watch-workers documentation"
for f in skills/*/SKILL.md; do
  name=$(basename "$(dirname "$f")")
  front=$(awk 'NR==1&&/^---$/{inf=1;next} inf&&/^---$/{exit} inf{print}' "$f")
  hint=$(printf '%s\n' "$front" | sed -n 's/^argument-hint: *//p' | sed 's/^"//; s/"$//')
  if [ -n "$hint" ]; then ok; else bad "$name: no argument-hint"; fi
  case "$hint" in
    *"| short") ok ;;
    *) bad "$name: hint does not end with '| short'" ;;
  esac
  if printf '%s\n' "$front" | grep -q 'user-invocable: *false'; then bad "$name: hidden (user-invocable: false)"; else ok; fi
  if grep -q '^## Options' "$f"; then ok; else bad "$name: no '## Options' section"; fi
  for l in $LOOP; do
    if [ "$l" = "$name" ]; then
      case "$hint" in
        *"used by the loop; you can also run it by hand"*) ok ;;
        *) bad "$name: hint lacks the loop wording" ;;
      esac
    fi
  done
done
echo "skill options: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
