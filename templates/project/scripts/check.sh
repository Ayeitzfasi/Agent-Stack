#!/usr/bin/env bash
# The project's checks. GitHub runs this on every pull request into main or prod, and again
# before a deploy from prod (.github/workflows/2026-12-06-checks-and-release.yml). Run it
# yourself with "bash scripts/check.sh" (or "npm run check") before you push.
#
# These are the checks for the default stack (TypeScript on npm; see the house-conventions
# skill): install, type check, lint, formatting, tests, known vulnerabilities and licences.
# A project on another stack replaces the commands below with its own, keeping the rule that
# the script exits non-zero when any check fails. It runs on a fresh Linux runner, so it
# installs what it needs first.
#
# Each failing check prints one line starting "FAILED:" that says which check failed and what
# to do. The script runs every check after the install, then exits 1 if any failed.
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1

# Migrations, only when a migrations/ folder exists; with none, this step does and prints
# nothing. Each migrations/<name>.sql has an undo file, migrations/undo/<name>.sql (a separate
# folder, because wrangler applies every .sql file at the top of migrations/). On an empty
# SQLite database (D1 is SQLite), each migration in order is applied, undone, checked to leave
# the schema as it was, and applied again; then all are undone, newest first, and the schema
# must be empty. "bash scripts/check.sh --migrations" runs only this step. A project on another
# database replaces it with the same apply-and-undo check for that database.
check_migrations() {
  [ -d migrations ] || return 0
  echo; echo "== Migrations (apply and undo on an empty local database)"
  if ! command -v sqlite3 >/dev/null 2>&1; then
    echo "FAILED: migrations. sqlite3 is not installed, so the migrations cannot be tried. It ships with macOS and the Ubuntu runner; on another database, replace this step in scripts/check.sh." >&2
    return 1
  fi
  local db f name before done_list=() bad=""
  db="$(mktemp "${TMPDIR:-/tmp}/check-migrations.XXXXXX")" || return 1
  schema() { sqlite3 "$db" "SELECT type, name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name;"; }
  for f in migrations/*.sql; do
    [ -e "$f" ] || continue
    name="$(basename "$f")"
    if [ ! -f "migrations/undo/$name" ]; then
      bad="$f has no undo file. Add migrations/undo/$name that reverses it."; break
    fi
    before="$(schema)"
    sqlite3 -bail "$db" < "$f" || { bad="$f did not apply. Fix the SQL error above."; break; }
    sqlite3 -bail "$db" < "migrations/undo/$name" || { bad="migrations/undo/$name did not run. Fix the SQL error above."; break; }
    [ "$(schema)" = "$before" ] || { bad="migrations/undo/$name does not put the schema back as it was before $f. Make it reverse everything $f does."; break; }
    sqlite3 -bail "$db" < "$f" || { bad="$f did not apply again after its undo. Make the undo reverse it fully."; break; }
    done_list+=("$name")
  done
  if [ -z "$bad" ]; then
    local i
    for ((i = ${#done_list[@]} - 1; i >= 0; i--)); do
      sqlite3 -bail "$db" < "migrations/undo/${done_list[$i]}" || { bad="undoing all, newest first: migrations/undo/${done_list[$i]} did not run."; break; }
    done
    [ -n "$bad" ] || [ -z "$(schema)" ] || bad="undoing every migration, newest first, leaves tables behind. Check the undo files."
  fi
  rm -f "$db"
  if [ -n "$bad" ]; then
    echo "FAILED: migrations. $bad" >&2
    return 1
  fi
  echo "${#done_list[@]} migration(s) applied, undone and applied again."
}
if [ "${1:-}" = "--migrations" ]; then
  check_migrations
  exit $?
fi

# Licences, judged from the licence tool's JSON (license-checker-rseidelsohn --json). The
# tool's own --onlyAllow is not used: it passes a licence when an allowed name appears anywhere
# in it, so "(MIT AND GPL-3.0-only)" would pass. Here each package's licence is read as an SPDX
# expression and must be met by licences-allowed.txt alone:
# - "A OR B" passes when either side is allowed; "A AND B" only when both are.
# - "A WITH exception" counts as A. "A+" counts as A.
# - Names match exactly (any case): a loose "BSD" fails, since it can mean the 4-clause form.
# - A trailing "*" (the tool guessed the licence from the package's licence file) is dropped,
#   and the guess is judged like any other name.
# - A missing licence, a list where any entry fails, or text that is not an expression fails.
# "bash scripts/check.sh --licences <json file>" runs only this judgement on a file you give.
check_licences_json() {  # check_licences_json <json file>
  local allowed
  allowed="$(grep -v '^[[:space:]]*\(#\|$\)' licences-allowed.txt | tr -d '\r' | paste -sd ';' -)"
  node -e '
    const fs = require("fs");
    const [file, list] = process.argv.slice(1);
    const allowed = new Set(list.split(";").map((s) => s.trim().toLowerCase()).filter(Boolean));
    const ok = (expr) => {
      const toks = String(expr).trim().replace(/\*$/, "").match(/\(|\)|[^\s()]+/g) || [];
      let i = 0;
      const peek = () => (toks[i] || "").toUpperCase();
      const leaf = () => {
        const t = toks[i++];
        if (t === undefined || ["AND", "OR", "WITH", ")"].includes(t.toUpperCase())) throw new Error("bad");
        let v;
        if (t === "(") {
          v = or();
          if (toks[i++] !== ")") throw new Error("bad");
        } else {
          v = allowed.has(t.replace(/\+$/, "").toLowerCase());
        }
        if (peek() === "WITH") {
          i++;
          const e = toks[i++];
          if (e === undefined || e === "(" || e === ")") throw new Error("bad");
        }
        return v;
      };
      const and = () => { let v = leaf(); while (peek() === "AND") { i++; v = leaf() && v; } return v; };
      const or = () => { let v = and(); while (peek() === "OR") { i++; v = and() || v; } return v; };
      try { const v = or(); return i === toks.length && v; } catch { return false; }
    };
    let data;
    try { data = JSON.parse(fs.readFileSync(file, "utf8")); } catch { data = null; }
    if (data === null || typeof data !== "object" || Array.isArray(data)) {
      console.error("  the licence tool gave no readable JSON in " + file);
      process.exit(2);
    }
    const bad = [];
    for (const [pkg, info] of Object.entries(data)) {
      const lic = info ? info.licenses : undefined;
      const all = Array.isArray(lic) ? lic : [lic];
      if (all.length === 0 || !all.every((l) => typeof l === "string" && ok(l))) bad.push(pkg + ": " + JSON.stringify(lic));
    }
    for (const b of bad) console.error("  not allowed: " + b);
    process.exit(bad.length ? 1 : 0);
  ' "$1" "$allowed"
}
if [ "${1:-}" = "--licences" ]; then
  if [ -z "${2:-}" ] || [ ! -s licences-allowed.txt ]; then
    echo "Usage: bash scripts/check.sh --licences <json file from license-checker-rseidelsohn --json>, with licences-allowed.txt in place." >&2
    exit 2
  fi
  check_licences_json "$2"
  exit $?
fi

if [ ! -f package.json ]; then
  echo "FAILED: setup. scripts/check.sh is still the template placeholder for the default stack (npm), and this project has no package.json. Replace its commands with this project's real checks (tests, linter, type check)." >&2
  exit 1
fi

failed=0
fail() { echo "FAILED: $*" >&2; failed=$((failed + 1)); }
step() { echo; echo "== $*"; }

step "Install (npm ci)"
if ! npm ci --no-audit --no-fund; then
  echo "FAILED: install. npm ci did not finish. Check that package-lock.json is committed and matches package.json (run npm install and commit both), then run this again." >&2
  exit 1
fi

step "Type check (tsc --noEmit, strict)"
npm run -s typecheck || fail "type check. Fix the type errors tsc listed above."

step "Lint (eslint)"
npm run -s lint || fail "lint. Fix the eslint errors listed above."

step "Formatting (prettier --check)"
npm run -s format:check || fail "formatting. Run npm run format, check the result and commit it."

step "Tests (npm test)"
npm test || fail "tests. Fix the failing tests listed above."

check_migrations || failed=$((failed + 1))

step "Known vulnerabilities (npm audit --audit-level=high)"
npm audit --audit-level=high || fail "vulnerabilities. A package has a high or critical advisory: run npm audit, upgrade or replace that package, and commit the new package-lock.json."

step "Licences of the packages that ship (allowed: licences-allowed.txt)"
# Only "dependencies" are checked: they ship with the product. Build and test tools in
# "devDependencies" never leave the developer's machine or the CI runner.
if [ ! -s licences-allowed.txt ]; then
  fail "licences. licences-allowed.txt is missing or empty. Restore it from the starter template."
else
  lic_json="$(mktemp "${TMPDIR:-/tmp}/check-licences.XXXXXX")" || exit 1
  if ! npx --no-install license-checker-rseidelsohn --production --excludePrivatePackages --json --out "$lic_json"; then
    fail "licences. The licence tool (license-checker-rseidelsohn) did not run. Run npm ci, then this again."
  elif ! check_licences_json "$lic_json"; then
    fail "licences. A package's licence is not met by licences-allowed.txt (GPL and AGPL never are; see the packages above). Replace that package, or ask the owner before you add a licence to the list."
  fi
  rm -f "$lic_json"
fi

echo
if [ "$failed" -ne 0 ]; then
  echo "$failed check(s) failed. See the FAILED lines above." >&2
  exit 1
fi
echo "All checks passed."
