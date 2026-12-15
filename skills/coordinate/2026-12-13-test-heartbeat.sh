#!/bin/sh
# Tests the dead-man ping (2026-12-13-heartbeat.py; session 151, plan task "Add a dead-man alert").
# It never reaches the real service: every case that would send runs in-process with an opener
# that sends the request to a stand-in server on 127.0.0.1 instead, and records what it was asked
# to send. The CLI cases are only those that send nothing (no address, a refused one, bad
# arguments). Everything it writes is under a temp folder it makes and removes.
HERE=$(cd "$(dirname "$0")" && pwd)
HB="$HERE/2026-12-13-heartbeat.py"
PROFILE="$HERE/2026-12-11-profile.py"
PY=$(command -v python3) || { echo "python3 not found"; exit 1; }
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; }
check() { if eval "$2"; then ok; else bad "$1"; fi; }

Z="$T/zeroe"
mkdir -p "$Z"
UUID="0f1e2d3c-4b5a-4968-8776-a5b4c3d2e1f0"
KEY="AbCdEfGhIjKlMnOpQr_-12"
GOOD_UUID="https://hc-ping.com/$UUID"
GOOD_SLUG="https://hc-ping.com/$KEY/coordinator-rounds"
: >"$T/all-output.txt"
address() { printf '{"owner": {"name": "Practice Person"}, "heartbeat": {"url": %s}}\n' "$1" > "$Z/profile.json"; }

# inproc <mode>: runs ping in-process against the stand-in server and writes $T/r.json:
# {"code", "line", "secs", "sent": [what the opener was asked], "seen": [what the server got]}.
# Modes: ok (200), fail (500), hang (answers after 3 s; TIMEOUT is 1), redirect (302),
# closed (nothing listens on the port), boom (the opener raises), noreader (the reader is missing),
# offline (a case that must send nothing). Only the first five start the server; if it cannot start
# the harness exits 97, so a refused listen in the sandbox is told apart from every other failure.
HARNESS='
import contextlib, importlib.util, io, json, sys, threading, time, urllib.request
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from pathlib import Path
script, mode = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("hb", script)
hb = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hb)
hb.TIMEOUT = 1
if mode == "noreader":
    hb.PROFILE_PY = Path(script).parent / "no-such-reader.py"
seen = []
class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass
    def any(self):
        n = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(n) if n else b""
        seen.append({"method": self.command, "path": self.path, "body": len(body),
                     "chunked": self.headers.get("Transfer-Encoding") is not None})
        if mode == "hang":
            time.sleep(3)
        code = {"fail": 500, "redirect": 302}.get(mode, 200)
        try:
            self.send_response(code)
            if code == 302:
                self.send_header("Location", "http://127.0.0.1:%d/elsewhere" % self.server.server_address[1])
            self.send_header("Content-Length", "2")
            self.end_headers()
            self.wfile.write(b"OK")
        except OSError:
            pass
    do_GET = do_POST = do_PUT = do_HEAD = any
srv = None
port = 0
# The modes that send nothing (offline) or whose opener never reaches a socket (boom) start no
# server, so they run where the system refuses a listen. A server that cannot start in any other
# mode prints why and exits 97, which the test tells apart from every other failure.
if mode not in ("offline", "noreader", "boom"):
    try:
        srv = ThreadingHTTPServer(("127.0.0.1", 0), H)
    except OSError:
        import traceback
        traceback.print_exc()
        sys.exit(97)
    srv.daemon_threads = True
    port = srv.server_address[1]
    if mode == "closed":
        srv.server_close()
    else:
        threading.Thread(target=srv.serve_forever, daemon=True).start()
sent = []
class StandIn:
    def open(self, req, timeout=None):
        sent.append({"url": req.full_url, "method": req.get_method(), "data": req.data is not None,
                     "timeout": timeout})
        if mode == "boom":
            raise ValueError("boom")
        if srv is None:
            raise RuntimeError("offline mode: this case must send nothing")
        path = req.full_url.split("hc-ping.com", 1)[1]
        local = urllib.request.Request("http://127.0.0.1:%d%s" % (port, path), method=req.get_method(),
                                       data=req.data, headers=dict(req.header_items()))
        return hb.default_opener().open(local, timeout=timeout)
out = io.StringIO()
t0 = time.time()
with contextlib.redirect_stdout(out):
    code = hb.main(["ping"], opener=StandIn())
secs = time.time() - t0
print(json.dumps({"code": code, "line": out.getvalue().strip(), "secs": secs, "sent": sent, "seen": seen}))
'
inproc() {
  : > "$T/r.json"
  ZEROE_AGENTIC_DIR="$Z" "$PY" -I -c "$HARNESS" "$HB" "$1" > "$T/r.json" 2> "$T/r.err"
  irc=$?
  # The stand-in server did not start (exit 97): there is no result to read.
  [ "$irc" = 97 ] && return 0
  # Only what the script printed (its line and any stderr): "sent" is the harness's own record.
  { r line; cat "$T/r.err"; } >> "$T/all-output.txt"
}
# sandbox_refused <error output file> <value of ZEROE_CHECK_SANDBOX>: true only when the
# coordinator's sandboxed run set the variable to 1 and the output shows the system refused the
# listen (the bind: EPERM, "Operation not permitted"), which is how the Codex sandbox forbids even
# 127.0.0.1. Any other error, or no variable, is never skipped.
sandbox_refused() {
  [ "$2" = 1 ] || return 1
  grep -Eq 'EPERM|Operation not permitted' "$1" 2>/dev/null &&
    grep -Eq 'server_bind|server_activate|\.bind\(|listen' "$1" 2>/dev/null
}
r() { "$PY" -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."):
    d = d[int(k)] if isinstance(d, list) else d[k]
print(json.dumps(d) if isinstance(d, (list, dict, bool)) else d)' "$T/r.json" "$1"; }
cli() {
  ZEROE_AGENTIC_DIR="$Z" "$PY" -I "$HB" "$@" > "$T/c.out" 2>&1
  rc=$?
  cat "$T/c.out" >> "$T/all-output.txt"
}

# 1. No address: exit 3, one line saying the alert is not set up, nothing sent.
rm -f "$Z/profile.json"
inproc offline
check "no profile: exit 3" '[ "$(r code)" = 3 ]'
check "no profile: the line says the alert is not set up" 'r line | grep -q "^Dead-man alert not set up: no heartbeat.url"'
check "no profile: the opener was never asked, the server got nothing" '[ "$(r sent)" = "[]" ] && [ "$(r seen)" = "[]" ]'
printf '{"owner": {"name": "Practice Person"}}\n' > "$Z/profile.json"
inproc offline
check "profile without heartbeat: exit 3, nothing sent" '[ "$(r code)" = 3 ] && [ "$(r sent)" = "[]" ]'
address null
inproc offline
check "heartbeat.url null: exit 3, nothing sent" '[ "$(r code)" = 3 ] && [ "$(r sent)" = "[]" ]'
cli ping
check "CLI, no address: exit 3 with one line" '[ "$rc" = 3 ] && [ "$(wc -l < "$T/c.out" | tr -d " ")" = 1 ] && grep -q "not set up" "$T/c.out"'
printf '{"owner": ' > "$Z/profile.json"
inproc offline
check "unreadable profile: exit 3, says why, nothing sent" '[ "$(r code)" = 3 ] && r line | grep -q "not valid JSON" && [ "$(r sent)" = "[]" ]'

# 2. A bad address is refused before any request.
for a in "\"http://hc-ping.com/$UUID\"" "\"https://hc-ping.com.example.org/$UUID\"" "\"https://example.org/$UUID\"" \
         "\"https://hc-ping.com/$UUID/fail\"" "\"https://hc-ping.com/$UUID/start\"" "\"https://hc-ping.com/$UUID?rid=1\"" \
         "\"https://hc-ping.com/$UUID#x\"" "\"https://hc-ping.com:8443/$UUID\"" "\"https://user@hc-ping.com/$UUID\"" \
         "\"https://hc-ping.com/$UUID\\n\"" "\" https://hc-ping.com/$UUID\"" "\"HTTPS://hc-ping.com/$UUID\"" \
         "\"https://hc-ping.com/$KEY/Coordinator\"" "\"https://hc-ping.com/${KEY}x/rounds\"" "\"https://hc-ping.com/$KEY/rounds/0\"" \
         "\"https://hc-ping.com/$KEY\"" "\"https://hc-ping.com/\"" "\"https://hc-ping.com/ping/$UUID\"" "42" "[\"$GOOD_UUID\"]"; do
  address "$a"
  inproc offline
  check "bad address $a: exit 3, refused with a clear line" '[ "$(r code)" = 3 ] && r line | grep -q "must be a Healthchecks.io ping address"'
  check "bad address $a: nothing sent" '[ "$(r sent)" = "[]" ] && [ "$(r seen)" = "[]" ]'
done
address "\"https://hc-ping.com/$UUID/fail\""
cli ping
check "CLI, bad address: exit 3, the address not in the line" '[ "$rc" = 3 ] && ! grep -q "$UUID" "$T/c.out"'

# The skip itself, with planted errors, so it needs no socket and runs in the sandbox too.
printf '%s\n' 'Traceback (most recent call last):' '  File "socketserver.py", line 472, in server_bind' \
  'PermissionError: [Errno 1] Operation not permitted' > "$T/plant-eperm.err"
printf '%s\n' 'Traceback (most recent call last):' '  File "socketserver.py", line 472, in server_bind' \
  'OSError: [Errno 48] Address already in use' > "$T/plant-inuse.err"
check "a planted refused listen is skipped when ZEROE_CHECK_SANDBOX=1" 'sandbox_refused "$T/plant-eperm.err" 1'
check "a planted refused listen is not skipped without ZEROE_CHECK_SANDBOX" '! sandbox_refused "$T/plant-eperm.err" ""'
check "a planted refused listen is not skipped when ZEROE_CHECK_SANDBOX is not 1" '! sandbox_refused "$T/plant-eperm.err" 0'
check "a different listen error is not skipped when ZEROE_CHECK_SANDBOX=1" '! sandbox_refused "$T/plant-inuse.err" 1'

# Can the stand-in server start? If not, and only in the sandbox's own refusal, the server cases are
# skipped with one line; every other failure to start is a failure, and the cases then fail as usual.
SRV=1
address "\"$GOOD_UUID\""
inproc ok
if [ "$irc" = 97 ]; then
  if sandbox_refused "$T/r.err" "${ZEROE_CHECK_SANDBOX:-}"; then
    echo "SKIPPED: the sandbox refuses a listen on 127.0.0.1; CI runs the server cases"
    SRV=0
  else
    bad "the stand-in server starts: $(tail -n 1 "$T/r.err")"
  fi
fi

check "the script's own timeout is 10 seconds" 'grep -qx "TIMEOUT = 10 .*" "$HB"'
check "the script uses Python's HTTP client, never curl" '! grep -q "subprocess" "$HB" && grep -q "^import urllib.request" "$HB"'

if [ "$SRV" = 1 ]; then
# 3. A good address: exactly one plain GET, no body, to the address's own path.
address "\"$GOOD_UUID\""
inproc ok
check "uuid address: exit 0, sent" '[ "$(r code)" = 0 ] && [ "$(r line)" = "Dead-man ping sent." ]'
check "uuid address: the opener was asked once, a GET to the address, no data, 10 s cut to the test's 1" '[ "$(r sent.0.url)" = "$GOOD_UUID" ] && [ "$(r sent.0.method)" = GET ] && [ "$(r sent.0.data)" = false ] && [ "$(r sent.0.timeout)" = 1 ] && [ "$("$PY" -I -c "import json,sys; print(len(json.load(open(sys.argv[1]))[\"sent\"]))" "$T/r.json")" = 1 ]'
check "uuid address: the server got exactly one GET with no body" '[ "$("$PY" -I -c "import json,sys; print(len(json.load(open(sys.argv[1]))[\"seen\"]))" "$T/r.json")" = 1 ] && [ "$(r seen.0.method)" = GET ] && [ "$(r seen.0.body)" = 0 ] && [ "$(r seen.0.chunked)" = false ] && [ "$(r seen.0.path)" = "/$UUID" ]'
address "\"$GOOD_SLUG\""
inproc ok
check "key and slug address: exit 0, one GET, no body" '[ "$(r code)" = 0 ] && [ "$(r seen.0.method)" = GET ] && [ "$(r seen.0.body)" = 0 ] && [ "$(r seen.0.path)" = "/$KEY/coordinator-rounds" ] && [ "$(r sent.0.data)" = false ]'

# 4. A failing server: exit 4, fast, the reason without the address.
address "\"$GOOD_UUID\""
inproc fail
check "server 500: exit 4, the line names HTTP 500" '[ "$(r code)" = 4 ] && r line | grep -q "^Dead-man ping failed: the service answered HTTP 500"'
inproc hang
check "server that hangs: exit 4 within the timeout" '[ "$(r code)" = 4 ] && r line | grep -q "no answer within 1 seconds" && "$PY" -I -c "import sys; sys.exit(0 if float(sys.argv[1]) < 2.5 else 1)" "$(r secs)"'
inproc closed
check "nothing listening: exit 4 at once" '[ "$(r code)" = 4 ] && r line | grep -q "^Dead-man ping failed" && "$PY" -I -c "import sys; sys.exit(0 if float(sys.argv[1]) < 2.5 else 1)" "$(r secs)"'
inproc redirect
check "a redirect is not followed: exit 4, one request only" '[ "$(r code)" = 4 ] && r line | grep -q "HTTP 302" && [ "$("$PY" -I -c "import json,sys; print(len(json.load(open(sys.argv[1]))[\"seen\"]))" "$T/r.json")" = 1 ]'
fi
# These two need no server: the opener raises, or the reader is missing, before any socket.
address "\"$GOOD_UUID\""
inproc boom
check "an opener that raises: exit 4, no traceback" '[ "$(r code)" = 4 ] && r line | grep -q "ValueError" && [ ! -s "$T/r.err" ]'
inproc noreader
check "the profile reader missing: exit 3, says why, nothing sent" '[ "$(r code)" = 3 ] && r line | grep -q "profile reader could not run" && [ "$(r sent)" = "[]" ]'

# 5. Bad arguments: exit 2, nothing sent (no address read either).
cli
check "CLI, no arguments: exit 2" '[ "$rc" = 2 ]'
cli ping now
check "CLI, ping with more words: exit 2" '[ "$rc" = 2 ]'
cli send
check "CLI, another command: exit 2" '[ "$rc" = 2 ]'

# 6. The profile reader never prints the address.
address "\"$GOOD_SLUG\""
ZEROE_AGENTIC_DIR="$Z" "$PY" -I "$PROFILE" show > "$T/p.json"
cat "$T/p.json" >> "$T/all-output.txt"
check "profile show: heartbeat.url is \"set\"" '"$PY" -I -c "import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))[\"settings\"][\"heartbeat.url\"] == \"set\" else 1)" "$T/p.json"'
ZEROE_AGENTIC_DIR="$Z" "$PY" -I "$PROFILE" get heartbeat.url > "$T/g.out"
cat "$T/g.out" >> "$T/all-output.txt"
check "profile get heartbeat.url: set" '[ "$(cat "$T/g.out")" = set ]'
address "\"https://hc-ping.com/$UUID/fail\""
ZEROE_AGENTIC_DIR="$Z" "$PY" -I "$PROFILE" show > "$T/p.json"
cat "$T/p.json" >> "$T/all-output.txt"
check "profile show, bad address: refused, the default holds, one refused item" '"$PY" -I -c "import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d[\"settings\"][\"heartbeat.url\"] is None and [r[\"key\"] for r in d[\"refused\"]] == [\"heartbeat.url\"] and len(d[\"needs_you\"]) == 1 else 1)" "$T/p.json"'

# 7. The address never appears in anything the script or the reader printed.
check "the collected output holds the script's lines (so the next two checks read something)" 'grep -q "^Dead-man alert not set up" "$T/all-output.txt" && grep -q "must be a Healthchecks.io ping address" "$T/all-output.txt" && { [ "$SRV" = 0 ] || { grep -q "^Dead-man ping sent.$" "$T/all-output.txt" && grep -q "HTTP 500" "$T/all-output.txt"; }; }'
check "the uuid never appears in any output" '! grep -q "$UUID" "$T/all-output.txt"'
check "the ping key never appears in any output" '! grep -q -- "$KEY" "$T/all-output.txt"'
check "nothing written in the kit's folder but the test's profile" '[ "$(cd "$Z" && find . -type f)" = "./profile.json" ]'

echo "heartbeat: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
