#!/bin/sh
# Checks the discovery skill's templates (KIT-197): every template the skill names exists,
# the repo spec carries the sign-off line, the "Changes" table, Security and data and the
# Quality targets defaults, the templates hold no client content (no links, no email
# addresses, every blank a <<...>> marker), and the starter template has the client facts home.
cd "$(dirname "$0")/../.." || exit 1
pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; }
has() { # has <label> <file> <fixed text>
  if grep -qF -- "$3" "$2"; then ok; else bad "$1: '$3' not in $2"; fi
}

SKILL=skills/discovery/SKILL.md
T=skills/discovery/templates
PRD=$T/2026-12-12-repo-prd.md

# 1. Every template the skill names exists, and every template is named by the skill.
for f in 2026-12-12-parent-page.md 2026-12-12-child-model.md 2026-12-12-child-flow.md \
         2026-12-12-child-screens.md 2026-12-12-child-references.md \
         2026-12-12-build-brief.md 2026-12-12-repo-prd.md; do
  if [ -s "$T/$f" ]; then ok; else bad "template $f missing or empty"; fi
  has "skill names $f" "$SKILL" "\`$f\`"
done
for f in "$T"/*; do
  name=$(basename "$f")
  if grep -qF -- "\`$name\`" "$SKILL"; then ok; else bad "template $name is not named in the skill"; fi
done

# 2. The repo spec: sign-off line last, the Changes table, Security and data, Quality targets.
last=$(grep -v '^[[:space:]]*$' "$PRD" | tail -n 1)
case "$last" in
  "Client sign-off: <<NAME>>, <<DATE>>, <<COMMIT OF THIS FILE>>") ok ;;
  *) bad "repo spec does not end with the sign-off line (last line: $last)" ;;
esac
has "Changes heading" "$PRD" "## Changes"
has "Changes table columns" "$PRD" "| What changed | Why | Who asked | Date |"
has "Security and data heading" "$PRD" "## 9. Security and data"
has "Quality targets heading" "$PRD" "## 10. Quality targets"
has "Status line" "$PRD" "Status: Draft."
for d in "WCAG 2.2 AA" "within 2.5 seconds on a mid-range phone" \
         "The last two versions of Chrome, Safari, Edge and Firefox" "Phone and desktop"; do
  has "Quality targets default" "$PRD" "$d"
  has "skill states the default" "$SKILL" "$d"
done
# The repo spec keeps the project PRD template's numbered sections, so prd-ready-check reads both alike.
for h in "## 1. Problem and user" "## 2. Features and acceptance criteria" "## 3. Scope in and out" \
         "## 4. Repo, stack and affected areas" "## 5. Client-specific facts" "## 6. Dependencies" \
         "## 7. Open questions" "## 8. App Store readiness"; do
  has "project PRD section" "templates/project/docs/2026-12-06-prd-template.md" "$h"
  has "repo spec section" "$PRD" "$h"
done

# 3. No client content in any template: no links, no email addresses, blanks are markers.
for f in "$T"/*.md; do
  if grep -qiE 'https?://|www\.|atlassian\.net' "$f"; then bad "$(basename "$f") holds a link"; else ok; fi
  if grep -qE '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}' "$f"; then bad "$(basename "$f") holds an email address"; else ok; fi
  if grep -qF '<<' "$f"; then ok; else bad "$(basename "$f") has no <<...>> blanks"; fi
done
has "Client line is a blank" "$PRD" 'Client: <<CLIENT NAME, or "internal">>'
has "parent page client is a blank" "$T/2026-12-12-parent-page.md" '| Client | <<CLIENT NAME, or "internal">> |'

# 4. The client facts home in the starter template, and the checks that read the spec.
CF=templates/project/docs/client
if [ -s "$CF/README.md" ]; then ok; else bad "templates/project/docs/client/README.md missing"; fi
n=$(find "$CF" -type f | wc -l | tr -d ' ')
if [ "$n" = 1 ]; then ok; else bad "the client facts home holds $n files; only its README belongs in the template"; fi
for t in systems.md data.md limits.md rules.md; do has "client facts topic" "$CF/README.md" "\`$t\`"; done
has "CLAUDE.md names the client facts home" templates/project/CLAUDE.md '**Client facts:** `docs/client/`'
has "prd-ready-check: Quality targets item" skills/prd-ready-check/SKILL.md "9. Quality targets."
has "prd-ready-check: sign-off item" skills/prd-ready-check/SKILL.md "10. Sign-off."
has "prd-ready-check: the sign-off line" skills/prd-ready-check/SKILL.md 'Client sign-off: <name>, <date>, <commit of this file>'
has "qa-reviewer: Quality targets" agents/qa-reviewer.md "Quality targets (G3)."
has "task-breakdown: sizes" skills/task-breakdown/SKILL.md '`size:` (`S`, `M` or `L`)'
has "task-breakdown: spec commit" skills/task-breakdown/SKILL.md '`Spec: <PRD file> at <full commit>`'
has "usage-report: typical per size" skills/usage-report/SKILL.md "Typical hours and tokens per size"

# 5. The prototype step (KIT-218): the step in the skill, the "Agreed screens" list above the
# sign-off line, the CLAUDE.md lines the coordinator's review reads, and the starter PRD's targets.
has "skill: the prototype step" "$SKILL" "### Step 7: the prototype"
has "skill: seed data" "$SKILL" "scripts/seed/"
has "skill: Screen files line" "$SKILL" "Screen files:"
has "Agreed screens heading" "$PRD" "## 12. Agreed screens"
has "Agreed screens columns" "$PRD" "| Screen | Screenshots | Agreed on |"
agreed=$(grep -n '^## 12. Agreed screens' "$PRD" | cut -d: -f1)
signoff=$(grep -n '^Client sign-off:' "$PRD" | cut -d: -f1)
if [ -n "$agreed" ] && [ -n "$signoff" ] && [ "$agreed" -lt "$signoff" ]; then ok; else bad "Agreed screens is not above the sign-off line"; fi
has "prd-ready-check: agreed screens item" skills/prd-ready-check/SKILL.md "11. Agreed screens."
has "prd-ready-check: internal client" skills/prd-ready-check/SKILL.md 'A `Client:` line that reads `internal`'
C=templates/project/CLAUDE.md
# The review's parser (round-state.py repo_screen_patterns) reads a plain "- Screen files:" line, not a bold one.
if grep -qE '^[[:space:]]*[-*]?[[:space:]]*Screen files:' "$C"; then ok; else bad "CLAUDE.md has no plain Screen files: line"; fi
if grep -qE '^[[:space:]]*[-*]?[[:space:]]*Design system:' "$C"; then ok; else bad "CLAUDE.md has no Design system: line"; fi
ds=$(grep -n 'Design system:' "$C" | head -n 1 | cut -d: -f1)
sf=$(grep -n 'Screen files:' "$C" | head -n 1 | cut -d: -f1)
if [ -n "$ds" ] && [ -n "$sf" ] && [ $((sf - ds)) = 1 ]; then ok; else bad "Screen files: is not the line after Design system:"; fi
# The unfilled blank must add no pattern but itself: no comma in it.
if grep 'Screen files:' "$C" | grep -qF ','; then bad "the Screen files blank holds a comma, which the parser splits into patterns"; else ok; fi
SP=templates/project/docs/2026-12-06-prd-template.md
has "starter PRD: Quality targets" "$SP" "## 9. Quality targets"
for d in "WCAG 2.2 AA" "within 2.5 seconds on a mid-range phone" \
         "The last two versions of Chrome, Safari, Edge and Firefox" "Phone and desktop"; do
  has "starter PRD default" "$SP" "$d"
done

# 6. Criterion IDs (session 171): both templates' criteria start `AC-<n>:`, as the project PRD
# template and prd-ready-check item 2 ask, and the skill's step 4 says so.
has "skill: criterion ID form" "$SKILL" 'Each criterion starts with its ID, `AC-<n>:`'
has "project PRD: criterion ID form" "$SP" 'Each criterion starts with its ID, `AC-<n>:`'
for spec in "$PRD|## 2. Features and acceptance criteria" "$T/2026-12-12-child-flow.md|## Acceptance criteria"; do
  f=${spec%%|*}
  h=${spec#*|}
  has "criterion ID instruction" "$f" 'Each criterion starts with its ID, `AC-<n>:`, numbered through the whole PRD'
  # The bullets of the criteria section, from its heading to the next "## " heading.
  sec=$(awk -v h="$h" '$0 == h {on = 1; next} on && /^## / {on = 0} on' "$f")
  bullets=$(printf '%s\n' "$sec" | grep -c '^- ')
  ided=$(printf '%s\n' "$sec" | grep -cE '^- AC-[0-9]+: ')
  if [ "$bullets" -ge 2 ] && [ "$bullets" = "$ided" ]; then ok; else
    bad "$(basename "$f"): $ided of $bullets criteria start AC-<n>: (needs every one, at least two)"; fi
  dups=$(printf '%s\n' "$sec" | grep -oE '^- AC-[0-9]+:' | sort | uniq -d)
  if [ -z "$dups" ]; then ok; else bad "$(basename "$f"): criterion ID used twice: $dups"; fi
done

echo "discovery templates: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
