#!/usr/bin/env bash
# Tests the starter template's code quality and dependency checks (plan task "Template: code
# quality and dependency checks"): scripts/check.sh passes on a clean copy of the template and
# fails, with its one plain "FAILED:" line, on each planted problem: a type error, a lint
# error, a formatting error, a GPL-licensed package and a package with a known high-severity
# advisory (lodash 4.17.20, GHSA-35jh-r3h4-6jhm, command injection, high). It also checks that
# the workflow sets up a pinned Node 22.13 or newer in every job that runs Node (KIT-176), and
# how check.sh judges loose and compound licence strings, from stubbed tool output (KIT-180).
#
# The file checks need no network. The install-dependent cases need the npm registry; without
# it they print SKIPPED and the file checks still run. The sample-app case listens on localhost;
# inside the coordinator's Codex sandbox (ZEROE_CHECK_SANDBOX=1), which forbids even that, a
# listen refused with EPERM prints SKIPPED too, and CI runs it. Everything is installed only into a
# temporary folder this test makes and removes. Needs bash, node, npm and ruby (for the YAML).
#
# Run from anywhere: bash templates/2026-12-12-test-template-checks.sh
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
tpl="$here/project"
check="$tpl/scripts/check.sh"

fails=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }

tmp="$(mktemp -d "${TMPDIR:-/tmp}/test-template-checks.XXXXXX")"
app_pid=""
trap '[ -z "$app_pid" ] || kill "$app_pid" 2>/dev/null; rm -rf "$tmp"' EXIT

echo "== Files exist"
for f in package.json package-lock.json tsconfig.json eslint.config.mjs prettier.config.mjs \
  licences-allowed.txt .github/dependabot.yml scripts/check.sh .jscpd.json \
  playwright.config.ts .github/workflows/2026-12-13-e2e.yml scripts/2026-12-13-sample-app.mjs \
  tests/e2e/AC-1.spec.ts tests/e2e/AC-2.spec.ts tests/e2e/AC-3.spec.ts; do
  if [ -f "$tpl/$f" ]; then pass "exists: project/$f"; else fail "missing: project/$f"; fi
done
[ "$fails" -eq 0 ] || { echo "Stopping: files are missing."; exit 1; }

echo "== Shell syntax"
if bash -n "$check"; then pass "bash -n scripts/check.sh"; else fail "bash -n scripts/check.sh"; fi
if bash -n "$0"; then pass "bash -n this test"; else fail "bash -n this test"; fi
if command -v shellcheck >/dev/null 2>&1; then
  if shellcheck "$check" "$0"; then pass "shellcheck"; else fail "shellcheck"; fi
else
  echo "SKIP: shellcheck is not installed"
fi

echo "== licences-allowed.txt lists exactly the six allowed licences"
got="$(grep -v '^[[:space:]]*\(#\|$\)' "$tpl/licences-allowed.txt" | tr -d '\r' | LC_ALL=C sort | paste -sd ' ' -)"
want="0BSD Apache-2.0 BSD-2-Clause BSD-3-Clause ISC MIT"
if [ "$got" = "$want" ]; then pass "licences-allowed.txt: $got"; else fail "licences-allowed.txt lists '$got', wanted '$want'"; fi
if grep -qi 'gpl' "$tpl/licences-allowed.txt"; then fail "licences-allowed.txt names a GPL licence"; else pass "no GPL or AGPL in the allow-list"; fi

echo "== dependabot.yml, package.json and the lock file"
if ! command -v ruby >/dev/null 2>&1; then
  fail "ruby is not installed, so dependabot.yml and package.json cannot be read"
elif ruby -ryaml -rjson -e '
  bad = 0
  ok = ->(c, m) { puts((c ? "  ok: " : "  FAIL: ") + m); bad += 1 unless c }
  d = YAML.safe_load(File.read(ARGV[0]))
  ok.(d.is_a?(Hash) && d["version"] == 2, "dependabot.yml parses and is version 2")
  ups = (d.is_a?(Hash) && d["updates"]) || []
  %w[npm github-actions].each do |eco|
    u = ups.find { |x| x["package-ecosystem"] == eco }
    ok.(!u.nil?, "dependabot.yml updates #{eco}")
    next unless u
    ok.(u["directory"] == "/", "#{eco}: directory is /")
    ok.((u["schedule"] || {})["interval"] == "weekly", "#{eco}: weekly")
    g = u["groups"] || {}
    ok.(g.size == 1 && Array(g.values.first["patterns"]) == ["*"], "#{eco}: every update grouped into one pull request")
  end
  ok.(ups.size == 2, "dependabot.yml has exactly the two ecosystems")
  pkg = JSON.parse(File.read(ARGV[1]))
  dev = pkg["devDependencies"] || {}
  ok.(!dev.empty?, "package.json has devDependencies")
  dev.each { |n, v| ok.(v =~ /\A\d+\.\d+\.\d+\z/, "#{n} is pinned to an exact version (#{v})") }
  %w[typescript eslint prettier vitest license-checker-rseidelsohn].each { |n| ok.(dev.key?(n), "devDependencies include #{n}") }
  s = pkg["scripts"] || {}
  ok.(s["typecheck"] == "tsc --noEmit", "typecheck is tsc --noEmit")
  ok.(s["lint"].to_s.start_with?("eslint"), "lint runs eslint")
  ok.(s["format:check"].to_s.start_with?("prettier --check"), "format:check runs prettier --check")
  ok.(!s["test"].to_s.empty?, "npm test has a script")
  # Playwright end-to-end tests (KIT-478): pinned exactly, kept out of vitest, run by test:e2e.
  ok.(dev["@playwright/test"].to_s =~ /\A\d+\.\d+\.\d+\z/, "devDependencies pin @playwright/test exactly (#{dev["@playwright/test"]})")
  ok.(s["test:e2e"] == "playwright test", "test:e2e runs playwright test")
  ok.(s["test"].to_s.include?("--exclude \x27tests/e2e/**\x27"), "npm test (vitest) leaves the Playwright files in tests/e2e/ alone")
  ok.(s["start"] == "node scripts/2026-12-13-sample-app.mjs", "npm start runs the sample app")
  eng = (pkg["engines"] || {})["node"].to_s
  # eslint 10 and vitest 5 refuse Node 22.12, 23 and 25 (KIT-554).
  ok.(eng == "^22.13.0 || >=24", "package.json engines.node is ^22.13.0 || >=24 (#{eng})")
  # The duplicate-code check (decision 44, KIT-191): jscpd pinned, one dupcheck script.
  ok.(dev["jscpd"] == "5.4.3", "devDependencies pin jscpd 5.4.3")
  ok.(s["dupcheck"] == "jscpd --baseline-from-ref origin/main --fail-on-new-clones 0 --no-tips --reporters ai .",
      "dupcheck compares the branch with origin/main and fails on a new copy")
  ok.(s["dupcheck"].to_s !~ /semantic|--url/, "dupcheck turns on no semantic or network feature")
  cfg = JSON.parse(File.read(ARGV[4]))
  ok.(cfg["minTokens"] == 50 && cfg["minLines"] == 5 && cfg["gitignore"] == true, ".jscpd.json has the doc settings (50 tokens, 5 lines, gitignore)")
  ign = cfg["ignore"] || []
  %w[**/node_modules/** docs/** tests/** **/package-lock.json].each { |g| ok.(ign.include?(g), ".jscpd.json ignores #{g}") }
  ok.((cfg.keys - %w[minTokens minLines gitignore ignore reporters]).empty?, ".jscpd.json uses only the doc keys (no semantic or url setting)")
  ok.((pkg["dependencies"] || {}).empty?, "the template ships no runtime dependencies")
  ts = JSON.parse(File.read(ARGV[3]))
  ok.((ts["compilerOptions"] || {})["strict"] == true, "tsconfig.json is strict")
  lock = JSON.parse(File.read(ARGV[2]))
  root = (lock["packages"] || {})[""] || {}
  ok.(root["devDependencies"] == dev, "package-lock.json matches package.json devDependencies")
  leng = (root["engines"] || {})["node"].to_s
  ok.(leng == "^22.13.0 || >=24", "package-lock.json root engines.node is ^22.13.0 || >=24 (#{leng})")
  ok.(((lock["packages"] || {})["node_modules/jscpd"] || {})["version"] == "5.4.3", "package-lock.json locks jscpd 5.4.3")
  pw = ((lock["packages"] || {})["node_modules/@playwright/test"] || {})["version"]
  ok.(!pw.nil? && pw == dev["@playwright/test"], "package-lock.json locks @playwright/test #{dev["@playwright/test"]} (got #{pw})")
  res = (lock["packages"] || {}).values.map { |p| p["resolved"] }.compact
  ok.(res.all? { |r| r.start_with?("https://registry.npmjs.org/") }, "every locked package comes from the npm registry")
  exit(bad.zero? ? 0 : 1)
' "$tpl/.github/dependabot.yml" "$tpl/package.json" "$tpl/package-lock.json" "$tpl/tsconfig.json" "$tpl/.jscpd.json"; then
  pass "dependabot.yml, package.json and package-lock.json"
else
  fail "dependabot.yml, package.json or package-lock.json (see the FAIL lines above)"
fi

echo "== The end-to-end step: playwright.config.ts, tests/e2e/ and the e2e workflow (KIT-478)"
# The workflow's rules: pull_request and push to main only, never prod (owner, 13 Dec 2026), never pull_request_target; read-only
# permissions, no job widening them, no environment, no secret or token; every action pinned to
# a full commit SHA; Node's major from package.json's engines (KIT-176); npm ci, the Chromium
# install, the tests, and the screenshots and report uploaded even when a test fails.
e2e_wf_ok() {  # e2e_wf_ok <workflow file> <package.json>: prints each problem, exit 1 on any
  ruby -ryaml -rjson -e '
    text = File.read(ARGV[0])
    code = text.lines.reject { |l| l =~ /\A\s*#/ }.join
    w = YAML.safe_load(text) || {}
    bad = []
    on = w["on"] || w[true] || {}
    on = {} unless on.is_a?(Hash)
    bad << "no pull_request trigger" unless on.key?("pull_request")
    bad << "push is not limited to main" unless (on["push"] || {})["branches"] == ["main"]
    bad << "pull_request is not limited to main" unless (on["pull_request"] || {})["branches"] == ["main"]
    bad << "a trigger names prod" if %w[pull_request push].any? { |t| Array((on[t] || {})["branches"]).include?("prod") }
    bad << "a pull_request_target trigger" if on.key?("pull_request_target") || code =~ /pull_request_target/
    bad << "permissions are not exactly contents: read" unless w["permissions"] == { "contents" => "read" }
    jobs = w["jobs"] || {}
    jobs.each do |n, j|
      bad << "job #{n} sets its own permissions" if j.key?("permissions")
      bad << "job #{n} names an environment" if j.key?("environment")
    end
    bad << "a secret or token is named" if code =~ /secrets\.|secrets:|github\.token|GITHUB_TOKEN/
    steps = jobs.values.flat_map { |j| j["steps"] || [] }
    steps.map { |s| s["uses"] }.compact.each do |u|
      bad << "#{u} is not pinned to a full commit SHA" unless u =~ /\A[^@\s]+@[0-9a-f]{40}\z/
    end
    want = (JSON.parse(File.read(ARGV[1]))["engines"] || {})["node"].to_s[/\d+/]
    node = steps.find { |s| s["uses"].to_s.start_with?("actions/setup-node@") }
    got = node && (node["with"] || {})["node-version"].to_s
    bad << "setup-node Node #{got.inspect} is not the engines major #{want.inspect}" unless want && got == want
    runs = steps.map { |s| s["run"].to_s }.join("\n")
    bad << "no npm ci" unless runs =~ /^npm ci\b/
    bad << "no playwright install --with-deps chromium" unless runs.include?("playwright install --with-deps chromium")
    bad << "does not run npm run test:e2e" unless runs.include?("npm run test:e2e")
    up = steps.find { |s| s["uses"].to_s.start_with?("actions/upload-artifact@") }
    paths = up ? (up["with"] || {})["path"].to_s.split : []
    bad << "does not upload test-results/ and playwright-report/" unless (%w[test-results/ playwright-report/] - paths).empty?
    bad << "the upload does not run when a test fails" unless up && up["if"].to_s.include?("!cancelled()")
    bad.each { |b| puts "    problem: #{b}" }
    exit(bad.empty? ? 0 : 1)
  ' "$1" "$2"
}
e2e_wf="$tpl/.github/workflows/2026-12-13-e2e.yml"
# The planted sed expressions hold the workflow's own ${{ }} text, which must stay unexpanded.
# shellcheck disable=SC2016
if ! command -v ruby >/dev/null 2>&1; then
  fail "ruby is not installed, so the e2e workflow cannot be read"
else
  if e2e_wf_ok "$e2e_wf" "$tpl/package.json"; then pass "the e2e workflow keeps its rules"; else fail "the e2e workflow breaks a rule (see the problems above)"; fi
  # Each planted break must be caught, by its own problem line:
  # plant <name> <sed expression> <the problem it must name>.
  plant() {
    local f="$tmp/e2e-$1.yml" out
    sed "$2" "$e2e_wf" > "$f"
    if cmp -s "$f" "$e2e_wf"; then fail "planted $1: the change did not apply"; return; fi
    if out="$(e2e_wf_ok "$f" "$tpl/package.json")"; then
      fail "planted $1: the check passed it"
    elif printf '%s\n' "$out" | grep -qF -- "problem: $3"; then
      pass "planted $1 is caught: $3"
    else
      printf '%s\n' "$out"
      fail "planted $1: caught, but not as '$3'"
    fi
  }
  plant pull_request_target 's/^  pull_request:$/  pull_request_target:/' "a pull_request_target trigger"
  plant secret 's/run: npm run test:e2e$/run: npm run test:e2e -- --grep "${{ secrets.DEPLOY_TOKEN }}"/' "a secret or token is named"
  plant unpinned-action 's/upload-artifact@[0-9a-f]*/upload-artifact@v7/' "actions/upload-artifact@v7 is not pinned"
  plant wider-permission 's/^  contents: read$/  contents: write/' "permissions are not exactly contents: read"
  plant other-node 's/node-version: "22"/node-version: "20"/' 'setup-node Node "20" is not the engines major "22"'
  plant no-upload-on-failure 's/if: \${{ !cancelled() }}/if: success()/' "the upload does not run when a test fails"
  plant prod-pull-request '/^  pull_request:$/,/branches:/s/^    branches: \[main\]$/    branches: [main, prod]/' "a trigger names prod"
  plant prod-push '/^  push:$/,/branches:/s/^    branches: \[main\]$/    branches: [main, prod]/' "a trigger names prod"
  plant deploy-environment 's/^    timeout-minutes: 20$/    environment: production/' "job e2e names an environment"
fi

cfg="$tpl/playwright.config.ts"
for want in 'testDir: "tests/e2e"' 'outputDir: "test-results"' 'outputFolder: "playwright-report"' \
  'headless: true' 'screenshot: "on"' 'projects: [{ name: "chromium", use: { ...devices["Desktop Chrome"] } }]' \
  'command: "bash scripts/seed/2026-12-12-load.sh && npm start"' 'reuseExistingServer: false' 'forbidOnly: true'; do
  if grep -qF -- "$want" "$cfg"; then pass "playwright.config.ts: $want"; else fail "playwright.config.ts lacks: $want"; fi
done

shopt -s nullglob
specs=("$tpl"/tests/e2e/*.spec.ts)
shopt -u nullglob
if [ "${#specs[@]}" -ge 1 ]; then pass "tests/e2e/ holds ${#specs[@]} example test(s)"; else fail "tests/e2e/ holds no test"; fi
for f in "${specs[@]}"; do
  id="$(basename "$f" .spec.ts)"
  if printf '%s\n' "$id" | grep -qE '^[A-Z]+-[0-9]+$'; then pass "tests/e2e/$id.spec.ts is named after a criterion ID"; else fail "tests/e2e/$id.spec.ts is not named <criterion ID>.spec.ts"; fi
  if grep -qF "test(\"$id: " "$f"; then pass "$id's test title starts with $id"; else fail "$id's test title does not start with \"$id: \""; fi
done

echo "== The sample app starts with the seed data and passes scripts/smoke.sh"
# start_app <folder> <log> [node option...]: starts the sample app on a free port; sets app_pid,
# and app_url once it listens (empty when it did not start: it exited, or 10 seconds passed).
start_app() {
  local dir=$1 log=$2
  shift 2
  (cd "$dir" && PORT=0 exec node "$@" scripts/2026-12-13-sample-app.mjs > "$log" 2>&1) &
  app_pid=$!
  app_url=""
  for _ in $(seq 1 50); do
    app_url="$(grep -oE 'http://127\.0\.0\.1:[0-9]+' "$log" 2>/dev/null | head -n 1)"
    [ -n "$app_url" ] && return 0
    kill -0 "$app_pid" 2>/dev/null || break
    sleep 0.2
  done
  app_url="$(grep -oE 'http://127\.0\.0\.1:[0-9]+' "$log" 2>/dev/null | head -n 1)"
}
stop_app() { [ -z "$app_pid" ] || { kill "$app_pid" 2>/dev/null; wait "$app_pid" 2>/dev/null; }; app_pid=""; }
# sandbox_refused <log> <value of ZEROE_CHECK_SANDBOX>: true only when the coordinator's sandboxed
# run set the variable to 1 (run-checks --codex does, KIT-540) and the app could not listen with
# EPERM, which is how the sandbox forbids even localhost. Any other error is never skipped.
sandbox_refused() { [ "$2" = 1 ] && grep -q 'listen EPERM' "$1"; }
if ! command -v node >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1; then
  echo "SKIPPED: node or curl is not installed"
else
  app="$tmp/app"; mkdir "$app"; cp -R "$tpl/." "$app/"
  bash "$app/scripts/seed/2026-12-12-load.sh" >/dev/null || fail "the seed data did not load into the copy"
  # The skip itself, with a planted refused listen (node --import runs this before the app), so
  # it needs no socket and runs in the sandbox too: EPERM is skipped only with the variable set,
  # and another error (EADDRINUSE) never is.
  printf '%s\n' 'import net from "node:net";' \
    'const code = process.env.PLANT_LISTEN_ERROR;' \
    'const text = { EPERM: "operation not permitted", EADDRINUSE: "address already in use" }[code];' \
    'net.Server.prototype.listen = function () {' \
    '  const e = Object.assign(new Error("listen " + code + ": " + text + " 127.0.0.1"), { code, syscall: "listen" });' \
    '  process.nextTick(() => this.emit("error", e));' \
    '  return this;' \
    '};' > "$tmp/refuse-listen.mjs"
  PLANT_LISTEN_ERROR=EPERM start_app "$app" "$tmp/plant-eperm.log" --import "$tmp/refuse-listen.mjs"; stop_app
  if [ -z "$app_url" ] && sandbox_refused "$tmp/plant-eperm.log" 1; then pass "a planted EPERM listen is skipped when ZEROE_CHECK_SANDBOX=1"; else fail "a planted EPERM listen is not skipped when ZEROE_CHECK_SANDBOX=1"; fi
  if sandbox_refused "$tmp/plant-eperm.log" ""; then fail "a planted EPERM listen is skipped without ZEROE_CHECK_SANDBOX"; else pass "a planted EPERM listen still fails without ZEROE_CHECK_SANDBOX"; fi
  PLANT_LISTEN_ERROR=EADDRINUSE start_app "$app" "$tmp/plant-inuse.log" --import "$tmp/refuse-listen.mjs"; stop_app
  if [ -z "$app_url" ] && ! sandbox_refused "$tmp/plant-inuse.log" 1; then pass "a planted EADDRINUSE listen still fails when ZEROE_CHECK_SANDBOX=1"; else fail "a planted EADDRINUSE listen is skipped when ZEROE_CHECK_SANDBOX=1"; fi

  start_app "$app" "$tmp/app.log"
  url=$app_url
  if [ -z "$url" ] && sandbox_refused "$tmp/app.log" "${ZEROE_CHECK_SANDBOX:-}"; then
    echo "SKIPPED: the sandbox forbids even localhost; CI runs this case"
  elif [ -z "$url" ]; then
    sed 's/^/    | /' "$tmp/app.log"
    fail "the sample app did not start"
  else
    if SMOKE_TRIES=2 SMOKE_WAIT=1 bash "$tpl/scripts/smoke.sh" "$url" >/dev/null 2>&1; then pass "scripts/smoke.sh passes against the sample app ($url)"; else fail "scripts/smoke.sh fails against the sample app"; fi
    if curl -sS "$url/" | grep -qF '<a href="/items/item-002">Second sample item</a> (done)'; then pass "the home page lists the seed items"; else fail "the home page does not list the seed items"; fi
    if curl -sS "$url/items/item-002" | grep -qF '<p>Owner: Ben Sample</p>'; then pass "an item page names its owner"; else fail "an item page does not name its owner"; fi
    code="$(curl -sS -o /dev/null -w '%{http_code}' "$url/items/no-such-item")"
    if [ "$code" = "404" ]; then pass "an unknown item answers 404"; else fail "an unknown item answered $code, wanted 404"; fi
  fi
  stop_app
fi

echo "== check.sh --migrations: apply and undo on an empty local database"
# Runs only the migrations step, so it needs no npm install. With no migrations/ folder the step
# is silent; the full run below ("clean template passes") shows check.sh is otherwise unchanged.
mig_case() {  # mig_case <name> <folder> <wanted exit> <wanted text>
  local out rc ok=0
  out="$(bash "$2/scripts/check.sh" --migrations 2>&1)"; rc=$?
  if [ -z "$4" ]; then
    [ -z "$out" ] && ok=1
  elif printf '%s' "$out" | grep -qF -- "$4"; then
    ok=1
  fi
  if [ "$rc" -eq "$3" ] && [ "$ok" -eq 1 ]; then
    pass "$1"
  else
    printf '%s\n' "$out" | tail -10 | sed 's/^/    | /'
    fail "$1: wanted exit $3 and '${4:-no output}', got exit $rc"
  fi
}
m="$tmp/mig"; mkdir -p "$m/none/scripts"; cp "$check" "$m/none/scripts/check.sh"
mig_case "no migrations/ folder: nothing printed, exit 0" "$m/none" 0 ""
if ! command -v sqlite3 >/dev/null 2>&1; then
  echo "SKIPPED: sqlite3 is not installed, so the migration pairs cannot be tried"
else
  for c in good noundo badundo; do
    mkdir -p "$m/$c/scripts" "$m/$c/migrations/undo"; cp "$check" "$m/$c/scripts/check.sh"
    printf '%s\n' 'CREATE TABLE bookings (id TEXT PRIMARY KEY, created_at TEXT NOT NULL);' > "$m/$c/migrations/0001_bookings.sql"
    printf '%s\n' 'DROP TABLE bookings;' > "$m/$c/migrations/undo/0001_bookings.sql"
    printf '%s\n' 'ALTER TABLE bookings ADD COLUMN ends_at TEXT;' 'CREATE INDEX bookings_by_end ON bookings (ends_at);' > "$m/$c/migrations/0002_bookings_by_end.sql"
  done
  printf '%s\n' 'DROP INDEX bookings_by_end;' 'ALTER TABLE bookings DROP COLUMN ends_at;' > "$m/good/migrations/undo/0002_bookings_by_end.sql"
  printf '%s\n' 'DROP INDEX bookings_by_end;' > "$m/badundo/migrations/undo/0002_bookings_by_end.sql"
  mig_case "a made-up migration pair applies, undoes and applies again" "$m/good" 0 "2 migration(s) applied, undone and applied again."
  mig_case "a migration with no undo file fails" "$m/noundo" 1 "FAILED: migrations. migrations/0002_bookings_by_end.sql has no undo file."
  mig_case "an undo that leaves a column behind fails" "$m/badundo" 1 "FAILED: migrations. migrations/undo/0002_bookings_by_end.sql does not put the schema back"
fi

echo "== The workflow pins Node in every job that runs it (KIT-176)"
# A job runs Node when a step's run calls npm, npx or node, or runs scripts/check.sh (which
# installs with npm). Before the first such step it must use actions/setup-node pinned to a
# full commit SHA with its version in a comment, and a node-version of at least 22.13 (eslint
# 10 in the lock file needs ^22.13.0 or >=24; a major alone, such as "24", means its newest
# release). The second run drops the setup-node steps, to show the check catches it.
wf="$tpl/.github/workflows/2026-12-06-checks-and-release.yml"
node_pin_check() {  # node_pin_check <workflow> keep|drop
  ruby -ryaml -e '
    raw = File.read(ARGV[0])
    d = YAML.safe_load(raw)
    bad = 0; seen = 0
    ok = ->(c, m) { puts((c ? "  ok: " : "  FAIL: ") + m); bad += 1 unless c }
    setup = ->(s) { s["uses"].to_s.start_with?("actions/setup-node@") }
    runs_node = ->(s) { s["run"].to_s =~ /(^|[\s;&|(])(npm|npx|node)\s|scripts\/check\.sh/ }
    (d["jobs"] || {}).each do |name, job|
      steps = job["steps"] || []
      steps = steps.reject { |s| setup.(s) } if ARGV[1] == "drop"
      first = steps.index { |s| runs_node.(s) }
      next if first.nil?
      seen += 1
      s = steps[0...first].find { |x| setup.(x) }
      ok.(!s.nil?, "job #{name}: a setup-node step comes before its first Node step")
      next unless s
      ok.(s["uses"] =~ /\Aactions\/setup-node@[0-9a-f]{40}\z/, "job #{name}: setup-node is pinned to a full commit SHA")
      v = ((s["with"] || {})["node-version"]).to_s
      parts = v.split(".").map(&:to_i)
      good = v =~ /\A\d+(\.\d+){0,2}\z/ &&
        (parts[0] > 22 || (parts[0] == 22 && (parts.size == 1 || parts[1] >= 13)))
      ok.(good, "job #{name}: node-version #{v.inspect} is at least 22.13")
    end
    lines = raw.lines.grep(/uses:\s*actions\/setup-node@/)
    ok.(lines.all? { |l| l =~ /@[0-9a-f]{40} # v\d+\.\d+\.\d+\s*\z/ }, "every setup-node line names its version in a comment") if ARGV[1] == "keep"
    ok.(seen > 0, "at least one job runs Node")
    exit(bad.zero? ? 0 : 1)
  ' "$1" "$2"
}
if ! command -v ruby >/dev/null 2>&1; then
  fail "ruby is not installed, so the workflow cannot be read"
else
  if node_pin_check "$wf" keep; then pass "every job that runs Node sets up a pinned Node 22.13 or newer first"; else fail "a job runs Node without a pinned setup-node of 22.13 or newer (see the FAIL lines above)"; fi
  if node_pin_check "$wf" drop >/dev/null; then fail "the Node pin check passes a workflow with no setup-node step"; else pass "the Node pin check fails a workflow with no setup-node step"; fi
fi

echo "== check.sh --licences: loose and compound licence strings (KIT-180)"
# The licence tool's JSON is stubbed here, one package per file, so these cases need no
# install. The judgement is check.sh's own (the tool's --onlyAllow passes any licence that names
# an allowed one, so it passed "(MIT AND GPL-3.0-only)"). The full run below shows the real tool
# feeding it.
lic_case() {  # lic_case <wanted exit: 0 pass, 1 fail> <licenses JSON value> <description>
  local f out rc
  f="$tmp/lic-$RANDOM$RANDOM.json"
  printf '{ "demo@1.0.0": { "licenses": %s, "path": "/tmp/demo" } }\n' "$2" > "$f"
  out="$(bash "$check" --licences "$f" 2>&1)"; rc=$?
  if { [ "$1" -eq 0 ] && [ "$rc" -eq 0 ]; } || { [ "$1" -ne 0 ] && [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q "not allowed: demo@1.0.0"; }; then
    pass "licence $2: $3"
  else
    printf '%s\n' "$out" | tail -5 | sed 's/^/    | /'
    fail "licence $2: wanted $3, got exit $rc"
  fi
}
if ! command -v node >/dev/null 2>&1; then
  echo "SKIPPED: node is not installed, so the licence judgement cannot run"
else
  lic_case 0 '"(MIT OR GPL-3.0-only)"' "passes (OR, one side allowed)"
  lic_case 1 '"(MIT AND GPL-3.0-only)"' "fails (AND with a disallowed side)"
  lic_case 1 '"BSD"' "fails (a loose BSD can mean the 4-clause form)"
  lic_case 1 '"BSD*"' "fails (the tool's form of a loose BSD)"
  lic_case 0 '"MIT"' "passes"
  lic_case 0 '"MIT*"' "passes (guessed from the licence file, then judged)"
  lic_case 0 '"(MIT AND (ISC OR GPL-2.0-only))"' "passes (AND of allowed sides)"
  lic_case 0 '"Apache-2.0 WITH LLVM-exception"' "passes (WITH counts as its licence)"
  lic_case 1 '"GPL-3.0-only"' "fails"
  lic_case 1 '"MIT-0"' "fails (exact names only, no substring match)"
  lic_case 1 '"(MIT OR"' "fails (not an expression)"
  lic_case 1 '["MIT", "GPL-3.0-only"]' "fails (a list passes only when every entry does)"
  lic_case 1 'null' "fails (no licence)"
  printf '{}\n' > "$tmp/lic-none.json"
  if bash "$check" --licences "$tmp/lic-none.json" >/dev/null 2>&1; then pass "no packages: passes"; else fail "no packages: wanted a pass"; fi
  printf 'not json\n' > "$tmp/lic-garbage.json"
  if bash "$check" --licences "$tmp/lic-garbage.json" >/dev/null 2>&1; then fail "unreadable tool output: wanted a failure"; else pass "unreadable tool output: fails"; fi
fi

echo "== check.sh on a copy of the template"
if ! command -v npm >/dev/null 2>&1; then
  echo "SKIPPED: npm is not installed, so the install-dependent cases cannot run"
elif ! npm view typescript@6.0.3 version --fetch-timeout=15000 --fetch-retries=1 >/dev/null 2>&1; then
  echo "SKIPPED: the npm registry cannot be reached, so the install-dependent cases cannot run"
else
  echo "  node $(node --version), npm $(npm --version)"
  base="$tmp/base"
  mkdir "$base"
  cp -R "$tpl/." "$base/"

  # Each run of check.sh does a full npm ci, and CI's job has a time cap, so the planted
  # problems share copies: one copy holds the three code problems, one the two package
  # problems. check.sh runs every check after the install, so each planted problem still shows
  # its own FAILED line, and the test checks that exactly the wanted lines appear, no others.
  #
  # run_case <name> <folder> [<wanted FAILED check>...]   (no wanted check: the run must pass)
  run_case() {
    local name="$1" dir="$2" out rc lines w ok=1
    shift 2
    out="$(bash "$dir/scripts/check.sh" 2>&1)"; rc=$?
    lines="$(printf '%s\n' "$out" | grep '^FAILED:')"
    echo "  $name -> exit $rc"
    [ -z "$lines" ] || printf '%s\n' "$lines" | sed 's/^/    /'
    if [ "$#" -eq 0 ]; then
      if [ "$rc" -eq 0 ] && [ -z "$lines" ] && printf '%s' "$out" | grep -q "All checks passed."; then
        pass "$name"
      else
        printf '%s\n' "$out" | tail -30 | sed 's/^/    | /'
        fail "$name: wanted a pass"
      fi
      return
    fi
    [ "$rc" -ne 0 ] || ok=0
    [ "$(printf '%s\n' "$lines" | grep -c .)" -eq "$#" ] || ok=0
    for w in "$@"; do
      if printf '%s\n' "$lines" | grep -q "^FAILED: $w\. "; then
        pass "$name: the plain line 'FAILED: $w. ...'"
      else
        fail "$name: no line 'FAILED: $w. ...'"
      fi
    done
    if [ "$ok" -eq 1 ]; then
      pass "$name: exit non-zero with exactly $# FAILED line(s)"
    else
      printf '%s\n' "$out" | tail -30 | sed 's/^/    | /'
      fail "$name: wanted exit non-zero with exactly $# FAILED line(s)"
    fi
  }

  run_case "clean template passes" "$base"

  # Code problems, one file each: a type error, a lint error (an unused variable) and a
  # formatting error. Each file is clean for the other two checks.
  d="$tmp/code"; mkdir "$d"; cp -R "$tpl/." "$d/"; mkdir "$d/src"
  printf '%s\n' 'const count: number = "three";' '' 'export default count;' > "$d/src/type-error.ts"
  printf '%s\n' 'const unused = 1;' '' 'export {};' > "$d/src/lint-error.ts"
  printf '%s\n' 'export const point = {x:1,   y:2};' > "$d/src/format-error.ts"
  run_case "a type error, a lint error and a formatting error" "$d" "type check" "lint" "formatting"

  # Package problems: a GPL package, made here so the case does not depend on a third party's
  # package, and lodash 4.17.20, which has a high advisory (GHSA-35jh-r3h4-6jhm).
  d="$tmp/packages"; mkdir "$d"; cp -R "$tpl/." "$d/"; mkdir -p "$d/vendor/gpl-demo"
  printf '%s\n' '{' '  "name": "gpl-demo",' '  "version": "1.0.0",' '  "license": "GPL-3.0-only"' '}' \
    > "$d/vendor/gpl-demo/package.json"
  if (cd "$d" && npm install --save --save-exact --no-audit --no-fund ./vendor/gpl-demo lodash@4.17.20 >/dev/null 2>&1); then
    run_case "a GPL-3.0-only package and lodash 4.17.20" "$d" "licences" "vulnerabilities"
  else
    fail "could not add the GPL package and lodash 4.17.20 to the copy"
  fi
fi

echo
if [ "$fails" -eq 0 ]; then
  echo "All checks passed."
  exit 0
fi
echo "$fails check(s) failed."
exit 1
