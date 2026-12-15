#!/usr/bin/env bash
# Test of the codebase-overview helper (2026-12-12-codemap.py, KIT-169, session 56). CI runs it by pattern.
#
# It builds a small made-up app repo in a temporary folder, writes docs/CODEMAP.md, checks the
# map names its folders, entry points and exports, then changes the code and checks a second
# run updates the map and keeps the hand-written notes. Portable: no stat, sed -i, date or readlink.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
MAPPER="$HERE/2026-12-12-codemap.py"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/zeroe-codemap-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
pass=0; fails=0

ok()  { pass=$((pass + 1)); echo "ok    | $1"; }
bad() { fails=$((fails + 1)); echo "WRONG | $1"; }
holds() { if grep -qF -- "$2" "$R/docs/CODEMAP.md"; then ok "$1"; else bad "$1 (no '$2' in the map)"; fi; }
lacks() { if grep -qF -- "$2" "$R/docs/CODEMAP.md"; then bad "$1 ('$2' is in the map)"; else ok "$1"; fi; }
run() { python3 -I "$MAPPER" "$@" > "$TMP/out" 2>&1; }

R="$TMP/app"
mkdir -p "$R/src/lib" "$R/src/app/api/users" "$R/tests" "$R/.github/workflows" "$R/node_modules/left-pad"
git -C "$R" init -q -b main
git -C "$R" config user.email test@example.invalid
git -C "$R" config user.name Test
printf '{"name":"demo","main":"src/index.ts","scripts":{"dev":"next dev","test":"vitest"}}\n' > "$R/package.json"
printf 'export function startServer() {}\nexport const PORT = 3000;\n' > "$R/src/index.ts"
printf 'export async function getUser(id: string) {}\nexport type User = { id: string };\n' > "$R/src/lib/users.ts"
printf 'export default function Page() { return null; }\n' > "$R/src/app/page.tsx"
printf 'export async function GET() {}\n' > "$R/src/app/api/users/route.ts"
printf 'test("x", () => {});\n' > "$R/tests/users.test.ts"
printf 'on: pull_request\n' > "$R/.github/workflows/checks.yml"
printf 'module.exports = 1;\n' > "$R/node_modules/left-pad/index.js"
printf 'node_modules/\n' > "$R/.gitignore"
git -C "$R" add -A && git -C "$R" commit -q -m "made-up app"

echo "== first run writes the map"
if run "$R" && [ -f "$R/docs/CODEMAP.md" ]; then ok "the helper wrote docs/CODEMAP.md"; else bad "no map written"; sed 's/^/      /' "$TMP/out"; fi
holds "it lists the src folder" '`src/` ('
holds "it lists a second-level folder" '`src/lib/` ('
holds "it lists the tests folder" '`tests/` ('
holds "package.json main is an entry point" 'main: `src/index.ts`'
holds "package.json scripts are named" '`npm run dev`'
holds "the index file is an entry point" '- `src/index.ts`'
holds "the Next.js page is an entry point" '- `src/app/page.tsx`'
holds "the CI workflow is an entry point" '`.github/workflows/checks.yml` (CI)'
holds "exports are named" '`src/lib/users.ts`: `getUser`, `User`'
holds "tests are placed" '**Tests:** `tests/`'
lacks "ignored node_modules is left out" 'left-pad'
lacks "no file body is copied" 'return null'

echo "== the map is a map, not a copy"
lines=$(wc -l < "$R/docs/CODEMAP.md" | tr -d ' ')
if [ "$lines" -lt 80 ]; then ok "the map is short ($lines lines)"; else bad "the map has $lines lines"; fi

echo "== a run on unchanged code changes nothing"
cp "$R/docs/CODEMAP.md" "$TMP/first.md"
run "$R"
if cmp -s "$R/docs/CODEMAP.md" "$TMP/first.md"; then ok "the second run left the map byte for byte"; else bad "the map changed with no code change"; fi
if run --check "$R"; then ok "--check says current"; else bad "--check said out of date on an unchanged repo"; fi

echo "== a change makes the map out of date, and a refresh updates it and keeps the notes"
python3 -I - "$R/docs/CODEMAP.md" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
start, end = "<!-- codemap:notes:start -->", "<!-- codemap:notes:end -->"
head, rest = t.split(start, 1)
open(p, "w", encoding="utf-8").write(head + start + "\nBilling lives in src/billing; ask before changing it.\n" + end + rest.split(end, 1)[1])
PY
mkdir -p "$R/src/billing"
printf 'export class Invoice {}\n' > "$R/src/billing/invoice.ts"
run --check "$R"; rc=$?
if [ "$rc" -eq 1 ]; then ok "--check exits 1 after the code changed"; else bad "--check exit $rc after a change, wanted 1"; fi
run "$R"
holds "the new folder is in the refreshed map" '`src/billing/` ('
holds "the new export is in the refreshed map" '`src/billing/invoice.ts`: `Invoice`'
holds "the hand-written notes were kept" 'Billing lives in src/billing; ask before changing it.'
if run --check "$R"; then ok "--check says current after the refresh"; else bad "--check still out of date after the refresh"; fi

echo "== a missing map fails --check, and the folder walk works without git"
P="$TMP/plain"
mkdir -p "$P/lib"
printf 'export const helper = 1;\n' > "$P/lib/helper.js"
run --check "$P"; rc=$?
if [ "$rc" -eq 1 ]; then ok "--check exits 1 with no map"; else bad "--check exit $rc with no map, wanted 1"; fi
R="$P"; run "$P"
holds "a folder that is not a git repo is mapped" '`lib/helper.js`: `helper`'

echo "== it writes only inside the repo"
S="$TMP/linked"
mkdir -p "$S" "$TMP/elsewhere"
ln -s "$TMP/elsewhere" "$S/docs"
run "$S"; rc=$?
if [ "$rc" -eq 2 ] && grep -q 'REFUSED' "$TMP/out"; then ok "a docs symlink is refused"; else bad "a docs symlink gave exit $rc"; fi
if [ ! -e "$TMP/elsewhere/CODEMAP.md" ]; then ok "nothing was written through the symlink"; else bad "the map was written through the symlink"; fi

echo "codebase-overview test: $pass passed, $fails failed"
[ "$fails" -eq 0 ]
