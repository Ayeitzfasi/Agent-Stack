#!/usr/bin/env bash
# Tests the starter template's smoke test, templates/project/scripts/smoke.sh (plan task
# "Template: CI on main, preview deployments and a smoke test"). It starts a tiny local web
# server (Python's http.server on a free port, 127.0.0.1 only) serving a good site, with a home
# page and a health route, and a broken one, with a home page but no health route. Then:
# the good site passes, the broken site fails after all its tries, a site that is down fails,
# and bad usage exits 2. SMOKE_WAIT=0 shortens the wait between tries, in this test only.
#
# Needs bash, curl and python3. No network beyond 127.0.0.1. Run from anywhere:
#   bash templates/2026-12-12-test-template-smoke.sh
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
smoke="$here/project/scripts/smoke.sh"

fails=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }

tmp="$(mktemp -d "${TMPDIR:-/tmp}/test-template-smoke.XXXXXX")"
server_pid=""
cleanup() {
  if [ -n "$server_pid" ]; then kill "$server_pid" 2>/dev/null; wait "$server_pid" 2>/dev/null; fi
  rm -rf "$tmp"
}
trap cleanup EXIT

for tool in curl python3; do
  if ! command -v "$tool" >/dev/null 2>&1; then echo "FAIL: $tool is not installed"; exit 1; fi
done

echo "== The script"
if [ -f "$smoke" ]; then pass "exists: project/scripts/smoke.sh"; else fail "missing: project/scripts/smoke.sh"; exit 1; fi
if [ -x "$smoke" ]; then pass "smoke.sh is executable"; else fail "smoke.sh is not executable"; fi
if bash -n "$smoke"; then pass "bash -n smoke.sh"; else fail "bash -n smoke.sh"; fi
# It reads no secret: a smoke test checks only what any visitor can see.
if grep -Eq 'secrets\.|TOKEN|PASSWORD|Authorization' "$smoke"; then
  fail "smoke.sh reads or sends a credential"
else pass "smoke.sh reads and sends no credential"; fi

echo "== A local site"
mkdir -p "$tmp/site/good" "$tmp/site/broken"
printf '<h1>home</h1>\n' > "$tmp/site/good/index.html"
printf 'ok\n' > "$tmp/site/good/health"
printf '<h1>home</h1>\n' > "$tmp/site/broken/index.html"   # no health route: it answers 404

# Port 0 lets the system pick a free port; the server prints which one it took.
python3 -I -u -m http.server 0 --bind 127.0.0.1 --directory "$tmp/site" > "$tmp/server.log" 2>&1 &
server_pid=$!
port=""
for _ in $(seq 1 50); do
  port="$(sed -n 's/.*port \([0-9][0-9]*\).*/\1/p' "$tmp/server.log" | head -n 1)"
  [ -n "$port" ] && curl -s -o /dev/null "http://127.0.0.1:$port/" && break
  port=""
  sleep 0.1
done
if [ -n "$port" ]; then pass "local server is up on 127.0.0.1:$port"; else
  fail "local server did not start"; cat "$tmp/server.log"; exit 1
fi
base="http://127.0.0.1:$port"

run() { SMOKE_WAIT=0 SMOKE_TIMEOUT=5 bash "$smoke" "$@" > "$tmp/out" 2>&1; }

echo "== Good site passes"
run "$base/good"; rc=$?
cat "$tmp/out" | sed 's/^/  /'
if [ "$rc" -eq 0 ] && grep -q "Smoke test passed" "$tmp/out"; then pass "good site passes"; else fail "good site (exit $rc)"; fi
if [ "$(grep -c '^ok:' "$tmp/out")" -eq 2 ]; then pass "home page and health route both checked"; else fail "expected two ok lines"; fi

echo "== Broken site fails after its tries"
run "$base/broken"; rc=$?
tail -n 3 "$tmp/out" | sed 's/^/  /'
if [ "$rc" -eq 1 ]; then pass "broken site exits 1"; else fail "broken site exit $rc, want 1"; fi
if [ "$(grep -c 'not yet: .*/health answered 404' "$tmp/out")" -eq 5 ]; then
  pass "health route tried five times by default"
else fail "health route tries: want five 'not yet' lines"; fi
if grep -q "FAILED: smoke. .*/health did not answer with success after 5 tries" "$tmp/out"; then
  pass "says which page failed"
else fail "no FAILED line for the health route"; fi
if grep -q "^ok: .*/broken/ answered 200" "$tmp/out"; then pass "home page still checked and passing"; else fail "home page line missing"; fi

echo "== A custom health path"
SMOKE_HEALTH_PATH=index.html run "$base/broken"; rc=$?
if [ "$rc" -eq 0 ]; then pass "SMOKE_HEALTH_PATH is used (and given a leading slash)"; else fail "SMOKE_HEALTH_PATH (exit $rc)"; fi

echo "== Site that is down fails"
# A port nobody listens on: bind a socket, read its number, close it.
down="$(python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')"
SMOKE_TRIES=2 run "http://127.0.0.1:$down"; rc=$?
if [ "$rc" -eq 1 ] && grep -q "answered 000" "$tmp/out"; then pass "site that is down fails (SMOKE_TRIES=2)"; else fail "down site (exit $rc)"; fi
if [ "$(grep -c '^not yet:' "$tmp/out")" -eq 4 ]; then pass "SMOKE_TRIES sets the tries per page"; else fail "SMOKE_TRIES"; fi

echo "== Bad usage exits 2"
run; rc=$?
if [ "$rc" -eq 2 ]; then pass "no url exits 2"; else fail "no url exit $rc"; fi
run "example.com"; rc=$?
if [ "$rc" -eq 2 ]; then pass "url without http(s):// exits 2"; else fail "bare host exit $rc"; fi
SMOKE_TRIES=abc run "$base/good"; rc=$?
if [ "$rc" -eq 2 ]; then pass "non-number SMOKE_TRIES exits 2"; else fail "SMOKE_TRIES=abc exit $rc"; fi

echo
if [ "$fails" -eq 0 ]; then echo "All smoke test checks passed."; exit 0; fi
echo "$fails smoke test check(s) failed."
exit 1
