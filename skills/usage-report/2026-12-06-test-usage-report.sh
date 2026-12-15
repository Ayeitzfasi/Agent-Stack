#!/bin/bash
# Test for the usage receiver and /usage-report (decision 26).
# Prints one line per check:  OK|WRONG | check
# Exits 1 if any check is wrong. Run it from anywhere:
#   skills/usage-report/2026-12-06-test-usage-report.sh
#
# Everything happens in one mktemp folder, deleted at the end: a made-up register, made-up
# OpenTelemetry batches, made-up session logs, made-up git repos and a stand-in 'orca' that
# answers from canned records. The receivers listen on 127.0.0.1 on ports the system picks,
# and are stopped at the end. No network, no real ~/.zeroe-agentic, ~/.claude or Orca.

HERE=$(cd "$(dirname "$0")" && pwd -P)
RECEIVER="$HERE/2026-12-06-usage-receiver.py"
REPORT="$HERE/2026-12-06-usage-report.py"
HOOK="$HERE/../../hooks/2026-12-06-session-register.sh"
JQ=/usr/bin/jq
[ -x "$JQ" ] || JQ=$(command -v jq) || { echo "WRONG | jq is needed for this test"; exit 1; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-usage-test.XXXXXX") || exit 1
export CODEX_HOME="$TMP/codex"
PIDS=""
cleanup() { for p in $PIDS; do kill "$p" 2>/dev/null; done; rm -rf "$TMP"; }
trap cleanup EXIT

fails=0
check() {  # check "<name>" <command...>   passes when the command succeeds
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then echo "OK    | $name"; else echo "WRONG | $name"; fails=$((fails + 1)); fi
}
perms() { stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1"; }   # mode bits: GNU stat, then macOS stat
has() { printf '%s\n' "$1" | grep -Eq -- "$2"; }     # has "<text>" "<regex>"
hasnt() { ! printf '%s\n' "$1" | grep -Eq -- "$2"; }
before() {  # before "<text>" "<regex a>" "<regex b>": a line matching a comes before one matching b
  printf '%s\n' "$1" | awk -v a="$2" -v b="$3" '$0 ~ a && !fa {fa=NR} $0 ~ b && !fb {fb=NR} END {exit !(fa && fb && fa < fb)}'
}

# A marker made at the very start. A .pyc beside the scripts that is newer than it was written by
# this run. (The temporary folder itself is no marker: its time moves each time a file is added.)
MARK="$TMP/start-marker"; : > "$MARK"
pyc_beside() { find "$HERE" "$HERE/../restore-sessions" -name '*.pyc' -newer "$MARK" 2>/dev/null; }
export RESTORE_TEST=1                       # lets the shared register code take the stand-ins below
export ZEROE_AGENTIC_DIR="$TMP/zeroe"
export CLAUDE_PROJECTS_DIR="$TMP/projects"
export ORCA_WORKSPACES_ROOT="$TMP/workspaces"
export ORCA_BIN="$TMP/bin/orca"
mkdir -p "$TMP/bin" "$ZEROE_AGENTIC_DIR/usage" "$CLAUDE_PROJECTS_DIR" "$ORCA_WORKSPACES_ROOT"
USAGE="$ZEROE_AGENTIC_DIR/usage"
report() { python3 -I -B "$REPORT" "$@" 2>&1; }   # -B: no __pycache__ in the repo

newrepo() {  # newrepo <folder> <origin url>: an empty repo with a remote, no network
  mkdir -p "$1" && git -C "$1" init -q && git -C "$1" config remote.origin.url "$2"
}

# Times, in nanoseconds since 1970 (UTC)
T1=1796551200000000000   # 2026-12-06 10:00
T2=1796558400000000000   # 2026-12-06 12:00
TN=1795165200000000000   # 2026-11-20 09:00
S0=1796547600000000000   # 2026-12-06 09:00, start of the cumulative stream

dp() {  # dp <session> <type or -> <value> <time> [model] [start]: one OTLP data point
  local attrs="{\"key\":\"session.id\",\"value\":{\"stringValue\":\"$1\"}}"
  [ "$2" != "-" ] && attrs="$attrs,{\"key\":\"type\",\"value\":{\"stringValue\":\"$2\"}}"
  [ -n "${5:-}" ] && attrs="$attrs,{\"key\":\"model\",\"value\":{\"stringValue\":\"$5\"}}"
  printf '{"attributes":[%s],"startTimeUnixNano":"%s","timeUnixNano":"%s","asDouble":%s}' \
    "$attrs" "${6:-$4}" "$4" "$3"
}
metric() {  # metric <name> <unit> <temporality 1 delta, 2 cumulative> <data points...>
  local name=$1 unit=$2 temp=$3; shift 3
  local IFS=,
  printf '{"name":"%s","unit":"%s","sum":{"aggregationTemporality":%s,"isMonotonic":true,"dataPoints":[%s]}}' \
    "$name" "$unit" "$temp" "$*"
}
batch() {  # batch <metrics...>: a whole OTLP metrics batch, with the account attributes Claude Code adds
  local IFS=,
  printf '{"resourceMetrics":[{"resource":{"attributes":[{"key":"service.name","value":{"stringValue":"claude-code"}},{"key":"user.email","value":{"stringValue":"someone@example.invalid"}},{"key":"user.account_uuid","value":{"stringValue":"ACCOUNT-UUID-EXAMPLE"}}]},"scopeMetrics":[{"scope":{"name":"com.anthropic.claude_code"},"metrics":[%s]}]}]}' "$*"
}
saved() {  # saved <batch JSON>: one line as the receiver saves it
  printf '{"received":"2026-12-06T12:00:01Z","batch":%s}\n' "$1"
}
A=claude_code.active_time.total; K=claude_code.token.usage; C=claude_code.cost.usage

# ================= the receiver

start_receiver() {  # start_receiver <name> [options...]: sets PORT and RPID; output in $TMP/<name>.out/.err
  local name=$1; shift
  python3 -I -B "$RECEIVER" --port 0 "$@" > "$TMP/$name.out" 2> "$TMP/$name.err" &
  RPID=$!; PIDS="$PIDS $RPID"; PORT=""
  for _ in $(seq 1 50); do
    PORT=$(sed -n 's|.*http://127\.0\.0\.1:\([0-9]*\)/.*|\1|p' "$TMP/$name.out" 2>/dev/null)
    [ -n "$PORT" ] && break
    sleep 0.1
  done
}
# sandbox_refused <receiver output files...> <value of ZEROE_CHECK_SANDBOX>: true only when the
# coordinator's sandboxed run set the variable to 1 and the receiver's own output shows the system
# refused the listen (the bind: EPERM, "Operation not permitted"), which is how the Codex sandbox
# forbids even 127.0.0.1. Any other error, or no variable, is never skipped.
sandbox_refused() {
  local v=${!#} f; local -a files=("${@:1:$#-1}")
  [ "$v" = 1 ] || return 1
  for f in "${files[@]}"; do
    grep -Eq 'EPERM|Operation not permitted' "$f" 2>/dev/null &&
      grep -Eq 'server_bind|server_activate|\.bind\(|listen' "$f" 2>/dev/null && return 0
  done
  return 1
}
# The skip itself, with planted logs, so it needs no socket and runs in the sandbox too.
printf '%s\n' 'Traceback (most recent call last):' '  File "socketserver.py", line 472, in server_bind' \
  'PermissionError: [Errno 1] Operation not permitted' > "$TMP/plant-eperm.err"
printf '%s\n' 'Traceback (most recent call last):' '  File "socketserver.py", line 472, in server_bind' \
  'OSError: [Errno 48] Address already in use' > "$TMP/plant-inuse.err"
check "a planted refused listen is skipped when ZEROE_CHECK_SANDBOX=1" sandbox_refused "$TMP/plant-eperm.err" 1
check "a planted refused listen is not skipped without ZEROE_CHECK_SANDBOX" bash -c "$(declare -f sandbox_refused); ! sandbox_refused '$TMP/plant-eperm.err' ''"
check "a planted refused listen is not skipped when ZEROE_CHECK_SANDBOX is not 1" bash -c "$(declare -f sandbox_refused); ! sandbox_refused '$TMP/plant-eperm.err' 0"
check "a different listen error is not skipped when ZEROE_CHECK_SANDBOX=1" bash -c "$(declare -f sandbox_refused); ! sandbox_refused '$TMP/plant-inuse.err' 1"

start_receiver r1 --deadline 2
RECV_SKIP=0
if [ -z "$PORT" ] && sandbox_refused "$TMP/r1.err" "$TMP/r1.out" "${ZEROE_CHECK_SANDBOX:-}"; then
  echo "SKIPPED: the sandbox refuses a listen on 127.0.0.1; CI runs the receiver cases"
  RECV_SKIP=1
else
  check "receiver starts" test -n "$PORT"
fi
URL="http://127.0.0.1:$PORT/v1/metrics"
DAY="$USAGE/$(date -u +%Y-%m-%d)-metrics.jsonl"
KEYFILE="$USAGE/receiver-key"
if [ "$RECV_SKIP" = 0 ]; then
check "the shared key is made on the first run" test -s "$KEYFILE"
check "the key file is private (600)" test "$(perms "$KEYFILE")" = 600
KEY=$(cat "$KEYFILE")
fi
post() {  # post <file> [curl options...]: with the key; prints the HTTP status
  local f=$1; shift
  curl -s -o /dev/null -w '%{http_code}' -X POST -H 'Expect:' -H "Authorization: Bearer $KEY" \
    --data-binary "@$f" "$@" "$URL"
}
post_nokey() {
  local f=$1; shift
  curl -s -o /dev/null -w '%{http_code}' -X POST -H 'Expect:' --data-binary "@$f" "$@" "$URL"
}
lines() { cat "$USAGE"/*-metrics.jsonl 2>/dev/null | wc -l | tr -d ' '; }

LOC='{"name":"claude_code.lines_of_code.count","unit":"count","sum":{"aggregationTemporality":1,"dataPoints":[{"attributes":[{"key":"session.id","value":{"stringValue":"sess-a"}}],"timeUnixNano":"1796551200000000000","asInt":"7"}]}}'
batch \
  "$(metric $A s 1 "$(dp sess-a cli 1800 $T1)" "$(dp sess-a user 5000 $T1)")" \
  "$(metric $K tokens 1 "$(dp sess-a input 1000 $T1 claude-opus-5-5)" "$(dp sess-a output 2000 $T1 claude-opus-5-5)" \
                         "$(dp sess-a cacheRead 30000 $T1 claude-opus-5-5)" "$(dp sess-a cacheCreation 4000 $T1 claude-opus-5-5)")" \
  "$(metric $C USD 1 "$(dp sess-a - 1.25 $T1 claude-opus-5-5)")" "$LOC" > "$TMP/batch1.json"

if [ "$RECV_SKIP" = 0 ]; then   # every case from here to the report needs the running receiver
# --- the shared key (item 2)
check "no key: refused (401)" test "$(post_nokey "$TMP/batch1.json" -H 'Content-Type: application/json')" = 401
check "a wrong key: refused (401)" test "$(post_nokey "$TMP/batch1.json" -H 'Content-Type: application/json' -H 'Authorization: Bearer not-the-key-at-all-000000000')" = 401
check "the key without 'Bearer': refused (401)" test "$(post_nokey "$TMP/batch1.json" -H 'Content-Type: application/json' -H "Authorization: $KEY")" = 401
check "refused without the key: nothing saved" test "$(lines)" = 0

check "receiver takes a sample OTLP JSON batch with the key (200)" test "$(post "$TMP/batch1.json" -H 'Content-Type: application/json')" = 200
SAVED=$(ls "$USAGE"/*-metrics.jsonl 2>/dev/null | head -n 1)
check "the batch is saved under the usage folder" test -s "$SAVED"
check "the saved file is private (600)" test "$(perms "$SAVED")" = 600

# --- trimmed to what the report uses (item 5)
check "saved: only the three metrics the report uses" "$JQ" -e '[.batch.resourceMetrics[0].scopeMetrics[0].metrics[].name] == ["claude_code.active_time.total","claude_code.token.usage","claude_code.cost.usage"]' "$SAVED"
check "saved: the attributes the report reads are kept" "$JQ" -e '[.batch.resourceMetrics[0].scopeMetrics[0].metrics[1].sum.dataPoints[0].attributes[].key] == ["session.id","type","model"]' "$SAVED"
check "saved: the account attributes are dropped" bash -c "! grep -Eq 'someone@example|ACCOUNT-UUID|service.name|lines_of_code' '$SAVED'"

# --- chunked bodies (item 11); the Content-Length form is the post above
check "a chunked body is taken (200)" test "$(post "$TMP/batch1.json" -H 'Content-Type: application/json' -H 'Transfer-Encoding: chunked')" = 200
check "the chunked batch is saved" test "$(lines)" = 2
head -c 600000 /dev/zero | tr '\0' ' ' > "$TMP/big.json"
check "a body over the cap is refused (413)" test "$(post "$TMP/big.json" -H 'Content-Type: application/json')" = 413
check "a chunked body over the cap is refused (413)" test "$(post "$TMP/big.json" -H 'Content-Type: application/json' -H 'Transfer-Encoding: chunked')" = 413

check "logs are refused (404)" test "$(curl -s -o /dev/null -w '%{http_code}' -X POST -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' --data-binary "@$TMP/batch1.json" "http://127.0.0.1:$PORT/v1/logs")" = 404
check "GET is refused (405)" test "$(curl -s -o /dev/null -w '%{http_code}' "$URL")" = 405
check "a non-JSON content type is refused (415)" test "$(post "$TMP/batch1.json" -H 'Content-Type: application/x-protobuf')" = 415
printf '{"resourceMetrics":[],"extra":1}' > "$TMP/wrong.json"
check "JSON that is not a metrics batch is refused (400)" test "$(post "$TMP/wrong.json" -H 'Content-Type: application/json')" = 400
printf 'not json' > "$TMP/notjson.json"
check "a body that is not JSON is refused (400)" test "$(post "$TMP/notjson.json" -H 'Content-Type: application/json')" = 400
check "a request from a web page (Origin header) is refused (403)" test "$(post "$TMP/batch1.json" -H 'Content-Type: application/json' -H 'Origin: http://evil.example')" = 403
check "a compressed body is refused (415)" test "$(post "$TMP/batch1.json" -H 'Content-Type: application/json' -H 'Content-Encoding: gzip')" = 415
check "refused requests saved nothing" test "$(lines)" = 2
check "it listens on 127.0.0.1 only" bash -c "lsof -nP -a -p $RPID -iTCP -sTCP:LISTEN | grep -q '127.0.0.1:$PORT' && ! lsof -nP -a -p $RPID -iTCP -sTCP:LISTEN | grep -q '\\*:$PORT'"

# --- one slow caller (item 4): it sends a header line every 0.2 s, so no single read waits
# long, and is cut off by the 2-second overall deadline this receiver was started with.
python3 -I -B - "$PORT" > "$TMP/slow.out" 2>&1 <<'PY' &
import socket, sys, time
s = socket.create_connection(("127.0.0.1", int(sys.argv[1])))
s.settimeout(0.2)
t0 = time.monotonic()
s.sendall(b"POST /v1/metrics HTTP/1.1\r\nHost: x\r\n")
while time.monotonic() - t0 < 10:
    try:
        s.sendall(b"X-Slow: 1\r\n")
        if s.recv(1) == b"":
            break
    except socket.timeout:
        continue
    except OSError:
        break
print(f"{time.monotonic() - t0:.2f}")
PY
SLOW=$!
sleep 0.4
t0=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
code=$(post "$TMP/batch1.json" -H 'Content-Type: application/json')
t1=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
check "a slow caller does not hold up another request" bash -c "[ '$code' = 200 ] && perl -e 'exit(($t1 - $t0) < 1.0 ? 0 : 1)'"
wait "$SLOW"
held=$(cat "$TMP/slow.out")
check "a slow caller is cut off at the overall deadline, not per read" perl -e "exit(('$held' ne '' && '$held' >= 1.5 && '$held' < 4) ? 0 : 1)"

# --- control characters from a request never reach the error output (item 6)
python3 -I -B - "$PORT" <<'PY' >/dev/null 2>&1
import socket, sys
s = socket.create_connection(("127.0.0.1", int(sys.argv[1])))
s.sendall(b"P\x1b[31mST /v1/\x1b[2Jmetrics HTTP/1.1\r\nHost: x\r\n\r\n")
s.recv(4096)
PY
sleep 0.2
check "the refusal is logged" grep -q 'refused 501' "$TMP/r1.err"
check "control characters from a request are not written to the error output" bash -c "! LC_ALL=C grep -q \$'\\x1b' '$TMP/r1.err'"

# --- a symlink in place of the day's file is refused (item 7)
DAY="$USAGE/$(date -u +%Y-%m-%d)-metrics.jsonl"
mv "$DAY" "$TMP/day-aside.jsonl"
: > "$TMP/elsewhere.txt"
ln -s "$TMP/elsewhere.txt" "$DAY"
check "a symlink in place of the day's file: refused (500)" test "$(post "$TMP/batch1.json" -H 'Content-Type: application/json')" = 500
check "a symlink in place of the day's file: the file it points to is untouched" test ! -s "$TMP/elsewhere.txt"
rm "$DAY" && mv "$TMP/day-aside.jsonl" "$DAY"
check "each saved line is whole JSON (one write per line)" "$JQ" -e -s 'length == 3' "$DAY"

kill "$RPID" 2>/dev/null; wait "$RPID" 2>/dev/null
check "the key is never printed" bash -c "! grep -qF -- '$KEY' '$TMP/r1.out' '$TMP/r1.err'"

# --- a day's file stops growing at the cap (item 4), with one line on the error output
ZEROE_AGENTIC_DIR="$TMP/capped" start_receiver r2 --max-day-bytes 1000
URL="http://127.0.0.1:$PORT/v1/metrics"
KEY=$(cat "$TMP/capped/usage/receiver-key")
codes=""
for _ in 1 2 3 4 5 6 7 8; do codes="$codes $(post "$TMP/batch1.json" -H 'Content-Type: application/json')"; done
CAPPED=$(ls "$TMP"/capped/usage/*-metrics.jsonl | head -n 1)
taken=$(printf '%s\n' $codes | grep -c '^200$')
check "the day's file stops at the cap: saves until it passes, then refuses (507)" bash -c "printf '%s\n' '$codes' | grep -Eq '^( 200)+( 507){2,}\$'"
check "the day's file stops at the cap: nothing more is written" test "$(wc -l < "$CAPPED" | tr -d ' ')" = "$taken"
check "the day's file stops at the cap: it went past 1000 bytes by one batch at most" bash -c "s=\$(wc -c < '$CAPPED'); [ \$s -gt 1000 ] && [ \$((s - s / $taken)) -le 1000 ]"
check "the day's file stops at the cap: said once on the error output" test "$(grep -c 'no more batches are saved today' "$TMP/r2.err")" = 1
kill "$RPID" 2>/dev/null; wait "$RPID" 2>/dev/null

# --- the key file (QA N4): made whole through a temporary file; empty is replaced; short stops it
check "the key is made whole, and no temporary key file is left beside it" bash -c "[ -z \"\$(ls -A '$USAGE' '$TMP/capped/usage' | grep '^\\.receiver-key\\.')\" ] && [ \$(tr -d '\\n' < '$KEYFILE' | wc -c) -ge 40 ]"
mkdir -p "$TMP/emptykey/usage" && : > "$TMP/emptykey/usage/receiver-key" && chmod 600 "$TMP/emptykey/usage/receiver-key"
ZEROE_AGENTIC_DIR="$TMP/emptykey" start_receiver r3
URL="http://127.0.0.1:$PORT/v1/metrics"
check "an empty key file: the receiver still starts" test -n "$PORT"
check "an empty key file: a new key is written in its place" bash -c "[ \$(tr -d '\\n' < '$TMP/emptykey/usage/receiver-key' | wc -c) -ge 40 ]"
check "an empty key file: the new key file is private (600)" test "$(perms "$TMP/emptykey/usage/receiver-key")" = 600
check "an empty key file: it says it wrote a new key" grep -q 'was empty, so a new key was written to it' "$TMP/r3.err"
KEY=$(cat "$TMP/emptykey/usage/receiver-key")
check "an empty key file: the new key is the one it takes (200)" test "$(post "$TMP/batch1.json" -H 'Content-Type: application/json')" = 200
check "an empty key file: the new key is never printed" bash -c "! grep -qF -- '$KEY' '$TMP/r3.out' '$TMP/r3.err'"
kill "$RPID" 2>/dev/null; wait "$RPID" 2>/dev/null
mkdir -p "$TMP/shortkey/usage" && printf 'too-short\n' > "$TMP/shortkey/usage/receiver-key" && chmod 600 "$TMP/shortkey/usage/receiver-key"
# perl's alarm lasts through exec, so a receiver that wrongly kept running is stopped after 5 s.
ZEROE_AGENTIC_DIR="$TMP/shortkey" perl -e 'alarm 5; exec @ARGV' python3 -I -B "$RECEIVER" --port 0 > "$TMP/r5.out" 2> "$TMP/r5.err"; rc=$?
check "a key that is too short: the receiver stops (exit 1)" test "$rc" = 1
check "a key that is too short: the message says what to do" grep -q 'delete that file, start the receiver again, and put the new key in OTEL_EXPORTER_OTLP_HEADERS' "$TMP/r5.err"
check "a key that is too short: the file is left as it was" test "$(cat "$TMP/shortkey/usage/receiver-key")" = too-short

# --- open connections are capped (security note 2, QA N5). Two idle connections fill a cap of
# two; a third is refused at once; once they close, requests are taken again.
ZEROE_AGENTIC_DIR="$TMP/capopen" start_receiver r4 --max-open 2 --deadline 5
URL="http://127.0.0.1:$PORT/v1/metrics"
KEY=$(cat "$TMP/capopen/usage/receiver-key")
python3 -I -B - "$PORT" <<'PY' &
import socket, sys, time
held = [socket.create_connection(("127.0.0.1", int(sys.argv[1]))) for _ in range(2)]
time.sleep(3)
PY
HOLD=$!
# QA N1: wait until the receiver has taken both held connections (they show as its own open
# TCP connections), not a fixed time, so the next request is surely over the cap.
held=0
for _ in $(seq 1 50); do
  held=$(lsof -nP -a -p "$RPID" -iTCP -sTCP:ESTABLISHED 2>/dev/null | grep -c ESTABLISHED)
  [ "$held" -ge 2 ] && break
  sleep 0.1
done
check "over the cap: the receiver holds both idle connections before the test goes on" test "$held" -ge 2
t0=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
code=$(post "$TMP/batch1.json" -H 'Content-Type: application/json')
t1=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
check "over the cap of open connections: refused at once (503)" bash -c "[ '$code' = 503 ] && perl -e 'exit(($t1 - $t0) < 1.0 ? 0 : 1)'"
# A caller that sends its whole request, body and all, before it reads. If the receiver closed
# with that request unread, the caller would get a reset instead of the 503. The body is just
# under the 512 KiB cap: too big to sit in the socket's buffers, so it shows the reset on macOS.
check "over the cap: a caller that sends a whole request first still reads the 503, not a reset" python3 -I -B -c "
import socket, time
s = socket.create_connection(('127.0.0.1', $PORT))
body = b'{\"resourceMetrics\":[]}' + b' ' * 500000
s.sendall(b'POST /v1/metrics HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Type: application/json\r\n'
          b'Content-Length: %d\r\n\r\n' % len(body) + body)
time.sleep(0.3)
s.settimeout(2)
assert s.recv(100).startswith(b'HTTP/1.1 503')
"
wait "$HOLD"
sleep 0.3
check "over the cap: said on the error output" grep -q 'refused 503: more than 2 connections at once' "$TMP/r4.err"
check "once the held connections close, a request is taken again (200)" test "$(post "$TMP/batch1.json" -H 'Content-Type: application/json')" = 200
kill "$RPID" 2>/dev/null; wait "$RPID" 2>/dev/null
check "over the cap: no thread or timer is started for the refused connection" python3 -I -B -c "
import importlib.util as u, socket, threading
s = u.spec_from_file_location('r', '$RECEIVER'); m = u.module_from_spec(s); s.loader.exec_module(m)
assert m.MAX_OPEN == 8
m.Server.max_open = 1
srv = m.Server(('127.0.0.1', 0), m.Handler)
srv.slots.acquire()                       # the one slot is taken
a, b = socket.socketpair()
before = threading.active_count()
srv.process_request(a, ('127.0.0.1', 1))
assert threading.active_count() == before, 'a thread was started'
b.settimeout(1)
assert b.recv(100).startswith(b'HTTP/1.1 503'), 'no 503'
srv.slots.release(); srv.server_close()
" 2>/dev/null
else
  # The receiver cases are skipped. Save what the receiver would have kept of the first batch (the
  # three metrics the report uses), so the report cases below still run.
  saved "$("$JQ" -c 'del(.resourceMetrics[].scopeMetrics[].metrics[] | select(.name | test("lines_of_code")))' "$TMP/batch1.json")" > "$DAY"
fi

# --- the receiver's settings, and that it keeps every attribute the report reads
check "receiver: 15-second deadline and a 50 MB daily cap" python3 -I -B -c "
import importlib.util as u
s = u.spec_from_file_location('r', '$RECEIVER'); m = u.module_from_spec(s); s.loader.exec_module(m)
assert m.REQUEST_DEADLINE == 15 and m.MAX_DAY_BYTES == 50 * 1024 * 1024"
check "receiver keeps every metric and attribute the report reads" python3 -I -B -c "
import importlib.util as u
def load(p):
    s = u.spec_from_file_location('x', p); m = u.module_from_spec(s); s.loader.exec_module(m); return m
r, q = load('$RECEIVER'), load('$REPORT')
assert set(q.ATTRS_READ) <= set(r.KEEP_ATTRS), set(q.ATTRS_READ) - set(r.KEEP_ATTRS)
assert set(r.KEEP_METRICS) == {q.ACTIVE, q.TOKENS, q.COST}"

# ================= the report, from the register and the numbers

URL=""
REPO_A="$TMP/work/sample-app";   newrepo "$REPO_A" git@github.com:Example-Org/Sample-App.git
REPO_B="$TMP/work/old-line";     newrepo "$REPO_B" https://github.com/Example-Org/Old-Line.git
REPO_W="$TMP/work/waiting-demo"; newrepo "$REPO_W" git@github.com:example-org/waiting-demo.git

# Only the first batch, as the receiver saved it, stays; then more batches, saved as the receiver
# saves them.
head -n 1 "$DAY" > "$TMP/first.jsonl" && mv "$TMP/first.jsonl" "$DAY"
# sess-a: another half hour on 6 Dec, and 0.2 h in November.
# sess-w: waited six and a half hours at a prompt; Claude Code itself worked six minutes.
# sess-b: a cumulative stream (1800 then 3600 s): counts 3600 once.
{
  saved "$(batch \
    "$(metric $A s 1 "$(dp sess-a cli 1800 $T2)" "$(dp sess-w cli 360 $T2)" "$(dp sess-w user 30 $T2)")" \
    "$(metric $K tokens 1 "$(dp sess-w input 10 $T2 claude-opus-5-5)" "$(dp sess-w output 20 $T2 claude-opus-5-5)")")"
  saved "$(batch "$(metric $A s 1 "$(dp sess-a cli 720 $TN)")")"
  saved "$(batch \
    "$(metric $A s 2 "$(dp sess-b cli 1800 $T1 "" $S0)")" "$(metric $K tokens 2 "$(dp sess-b input 500 $T1 claude-opus-5-5 $S0)")")"
  saved "$(batch \
    "$(metric $A s 2 "$(dp sess-b cli 3600 $T2 "" $S0)")" "$(metric $K tokens 2 "$(dp sess-b input 700 $T2 claude-opus-5-5 $S0)")")"
} > "$USAGE/2026-12-06-extra-metrics.jsonl"

# The register. sess-b's lines are in the format from before PR #35: no project or client.
cat > "$ZEROE_AGENTIC_DIR/sessions.jsonl" <<REG
{"v":1,"ts":"2026-12-06T09:59:00Z","event":"start","session_id":"sess-a","cwd":"$REPO_A","transcript_path":"/x/a.jsonl","source":"startup","reason":null,"agent_type":null,"pid":"","pid_start":"","interactive":false,"entrypoint":"sdk-cli","flags":{"model":"claude-opus-5-5","effort":null,"permission_mode":null,"skip_permissions":true},"orca_terminal":"term_w1","orca_worktree":null}
{"v":1,"ts":"2026-12-06T05:30:00Z","event":"start","session_id":"sess-w","cwd":"$REPO_W","transcript_path":"/x/w.jsonl","source":"startup","reason":null,"agent_type":null,"pid":"","pid_start":"","interactive":false,"entrypoint":"sdk-cli","flags":{"model":null,"effort":null,"permission_mode":null,"skip_permissions":false},"orca_terminal":null,"orca_worktree":null}
{"v":1,"ts":"2026-12-06T09:00:00Z","event":"start","session_id":"sess-b","cwd":"$REPO_B","transcript_path":"/x/b.jsonl","source":"startup","reason":null,"agent_type":null,"pid":"","pid_start":"","interactive":true,"entrypoint":"cli","flags":{"model":null,"effort":null,"permission_mode":null,"skip_permissions":false},"orca_terminal":null,"orca_worktree":null}
{"v":1,"ts":"2026-12-06T12:00:00Z","event":"end","session_id":"sess-b","cwd":"$REPO_B","transcript_path":"/x/b.jsonl","source":null,"reason":"other","agent_type":null,"pid":"","pid_start":"","interactive":true,"entrypoint":"cli","flags":{"model":null,"effort":null,"permission_mode":null,"skip_permissions":false},"orca_terminal":null,"orca_worktree":null}
{"v":1,"ts":"2026-12-06T12:30:00Z","event":"end","session_id":"sess-a","cwd":"$REPO_A","transcript_path":"/x/a.jsonl","source":null,"reason":"other","agent_type":null,"pid":"","pid_start":"","interactive":false,"entrypoint":"sdk-cli","flags":{"model":"claude-opus-5-5","effort":null,"permission_mode":null,"skip_permissions":true},"orca_terminal":null,"orca_worktree":null,"project":"example-org/sample-app","client":"Example Client","machine":"Example Mac","branch":"worker-branch","model":"claude-opus-5-5"}
{"v":1,"ts":"2026-12-06T12:00:00Z","event":"end","session_id":"sess-w","cwd":"$REPO_W","transcript_path":"/x/w.jsonl","source":null,"reason":"other","agent_type":null,"pid":"","pid_start":"","interactive":false,"entrypoint":"sdk-cli","flags":{"model":null,"effort":null,"permission_mode":null,"skip_permissions":false},"orca_terminal":null,"orca_worktree":null,"project":"example-org/waiting-demo","client":null,"machine":"Example Mac","branch":"session-02-ex4-dst-view","model":null}
REG

out=$(report)
row_a='^example-org/sample-app +Example Client +2026-12 +1 +1\.00 +1,000 +2,000 +30,000 +4,000 +~1\.25 *$'
check "report: right hours and tokens for a project and month (from a trimmed batch)" has "$out" "$row_a"
check "report: a person's typing time (type user) is not counted" hasnt "$out" 'sample-app +Example Client +2026-12 +1 +2\.39'
check "report: each month gets its own row" has "$out" '^example-org/sample-app +Example Client +2026-11 +1 +0\.20 '
check "report: six and a half hours at a prompt add no active time" has "$out" '^example-org/waiting-demo +2026-12 +1 +0\.10 +10 +20 +0 +0 +n/a *$'
check "report: a register line from before PR #35 is still read" has "$out" '^example-org/old-line +2026-12 +1 +1\.00 +700 '
check "report: a cumulative stream counts once" hasnt "$out" 'old-line +2026-12 +1 +1\.50'
check "report: the dollar column is marked as an estimate" has "$out" 'Est\. \$ \(estimate\)'
check "report: the note says the estimate is not money spent" has "$out" 'ESTIMATE at list price.*not money spent'
check "report: a total row" has "$out" '^Total +3 +2\.30 +1,710 +2,020 +30,000 +4,000 +~1\.25 *$'
check "report: never says unsupported for supported numbers" hasnt "$out" 'UNSUPPORTED'
check "report: no invoice or billing words" hasnt "$out" '[Ii]nvoic|[Bb]ill'
check "report: no warnings on clean numbers" hasnt "$out" 'Warning|Skipped|More than one|could not be read'

out=$(report --project sample-app)
check "--project by name: only that project" bash -c "printf '%s\n' \"\$1\" | grep -q '^example-org/sample-app' && ! printf '%s\n' \"\$1\" | grep -Eq '^example-org/(old-line|waiting-demo)'" _ "$out"
out=$(report --project example-org/old-line --month 2026-12)
check "--project owner/name and --month together" has "$out" '^Total +1 +1\.00 +700 '
out=$(report --month 2026-11)
check "--month: only that month" has "$out" '^Total +1 +0\.20 '
out=$(report --month 2026-13)
check "--month: a bad month is refused" has "$out" 'YYYY-MM'

# --by-task: sess-a ran as an Orca worker (term_w1); sess-w is on a Ledger branch.
cat > "$ORCA_BIN" <<'STUB'
#!/bin/bash
case "$1 $2" in
  "orchestration run-list") echo '{"result":{"runs":[{"id":"run_a"}]}}' ;;
  "orchestration run-show") echo '{"result":{"run":{"id":"run_a","coordinator_handle":"term_coord"}}}' ;;
  "orchestration task-list") echo '{"result":{"tasks":[{"id":"task_a","status":"dispatched","title":"Sample task title","dispatchId":"ctx_a","assignee":"term_w1"}]}}' ;;
  "orchestration dispatch-show") echo '{"result":{"dispatch":{}}}' ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$ORCA_BIN"
out=$(report --by-task)
check "--by-task: an Orca worker's task title, from Orca's records" has "$out" 'sample-app +Example Client +2026-12 +Orca task: Sample task title +1 +1\.00 '
check "--by-task: a Ledger session from the branch name" has "$out" 'waiting-demo +2026-12 +Ledger session 02: ex4-dst-view +1 +0\.10 '
check "--by-task: a session with no task says so" has "$out" 'old-line +2026-12 +\(no task named\) '
check "--by-task: no Orca warning when Orca answers" hasnt "$out" 'could not be read'

# Orca cannot be read (item 14)
printf '#!/bin/bash\nexit 1\n' > "$ORCA_BIN"
out=$(report --by-task)
check "--by-task, Orca unreadable: says so above the table" before "$out" "Orca's records could not be read" '^Project +Client'
check "--by-task, Orca unreadable: the Ledger task is still named" has "$out" 'Ledger session 02: ex4-dst-view'

# ================= --project with two owners and the same repo name (item 1)

fresh() {  # fresh <name>: a new, empty register and usage folder for one scenario
  export ZEROE_AGENTIC_DIR="$TMP/$1"
  USAGE="$ZEROE_AGENTIC_DIR/usage"
  mkdir -p "$USAGE"
}
reg() {  # reg <event> <session> <cwd> [extra JSON fields]: one register line
  printf '{"v":1,"ts":"2026-12-06T12:00:00Z","event":"%s","session_id":"%s","cwd":"%s","flags":{}%s}\n' \
    "$1" "$2" "$3" "${4:+,$4}" >> "$ZEROE_AGENTIC_DIR/sessions.jsonl"
}
fresh owners
reg start sess-x "$TMP/gone/acme-web"
reg end   sess-x "$TMP/gone/acme-web" '"project":"acme-co/web","client":"Client A"'
reg start sess-y "$TMP/gone/other-web"
reg end   sess-y "$TMP/gone/other-web" '"project":"other-org/web","client":"Client B"'
reg start sess-z "$TMP/gone/web"        # no project on record and a folder that is gone: ?/web
saved "$(batch "$(metric $A s 1 "$(dp sess-x cli 3600 $T1)" "$(dp sess-y cli 1800 $T1)" "$(dp sess-z cli 360 $T1)")" \
               "$(metric $K tokens 1 "$(dp sess-x input 100 $T1)" "$(dp sess-y input 50 $T1)" "$(dp sess-z input 7 $T1)")")" \
  > "$USAGE/2026-12-06-metrics.jsonl"

out=$(report --project acme-co/web)
check "--project owner/name: that owner's row" has "$out" '^acme-co/web +Client A +2026-12 +1 +1\.00 +100 '
check "--project owner/name: another owner with the same name is left out" hasnt "$out" 'other-org/web|Client B'
check "--project owner/name: the Total is that owner's alone, not ?/web's or the other owner's" has "$out" '^Total +1 +1\.00 +100 '
check "--project owner/name: ?/web (owner not known) is not counted (decision 32)" hasnt "$out" '^\?/web'
check "--project owner/name: a line above the table counts the ?/web sessions left out" before "$out" '^1 session.s. under ./web have no known owner, so they are not in acme-co/web.s row or its Total' '^Project +Client'
out=$(report --project other-org/web)
check "--project the other owner: only its own row, not acme-co's" bash -c "printf '%s\n' \"\$1\" | grep -Eq '^other-org/web +Client B' && ! printf '%s\n' \"\$1\" | grep -q 'acme-co'" _ "$out"
out=$(report --project web)
check "--project bare name: says above the table that more than one owner matched" before "$out" "More than one project is named 'web'" '^Project +Client'
check "--project bare name: each owner on its own row" bash -c "printf '%s\n' \"\$1\" | grep -Eq '^acme-co/web ' && printf '%s\n' \"\$1\" | grep -Eq '^other-org/web '" _ "$out"
check "--project bare name: ?/web on its own row too" has "$out" '^\?/web +2026-12 +1 +0\.10 +7 '
out=$(report --project ACME-CO/WEB)
check "--project owner/name in capitals matches too" has "$out" '^acme-co/web +Client A'
# QA N3: half an owner/name. Nothing matches, and no line counts ?/web sessions as left out.
out=$(report --project /web); rc=$?
check "--project /web (no owner): runs, and says nothing about ?/web sessions left out" bash -c "[ $rc = 0 ] && ! printf '%s\n' \"\$1\" | grep -Eq 'no known owner|Traceback|/web.s row'" _ "$out"
out=$(report --project web/); rc=$?
check "--project web/ (no name): runs, and says nothing about sessions left out" bash -c "[ $rc = 0 ] && ! printf '%s\n' \"\$1\" | grep -Eq 'no known owner|Traceback'" _ "$out"

# One known owner and a ?/web of the same name (QA B1, decision 32). Before this round, ?/web
# was quietly counted under the only known 'web'.
fresh oneowner
reg start sess-x "$TMP/gone/acme-web"
reg end   sess-x "$TMP/gone/acme-web" '"project":"acme-co/web","client":"Client A"'
reg start sess-z "$TMP/gone/web"        # no project on record and a folder that is gone: ?/web
saved "$(batch "$(metric $A s 1 "$(dp sess-x cli 3600 $T1)" "$(dp sess-z cli 360 $T1)")" \
               "$(metric $K tokens 1 "$(dp sess-x input 100 $T1)" "$(dp sess-z input 7 $T1)")")" \
  > "$USAGE/2026-12-06-metrics.jsonl"
out=$(report)
check "one known owner: ?/web is not merged into acme-co/web (one acme-co/web row, its own numbers)" bash -c "[ \"\$(printf '%s\n' \"\$1\" | grep -c '^acme-co/web ')\" = 1 ] && printf '%s\n' \"\$1\" | grep -Eq '^acme-co/web +Client A +2026-12 +1 +1\.00 +100 '" _ "$out"
check "one known owner: ?/web keeps its own row" has "$out" '^\?/web +2026-12 +1 +0\.10 +7 '
check "one known owner: a line above the table names both rows" before "$out" '^Sessions under ./web have no known owner, and acme-co/web has the same name' '^Project +Client'
out=$(report --project acme-co/web)
check "one known owner, --project owner/name: ?/web is not counted" bash -c "printf '%s\n' \"\$1\" | grep -Eq '^Total +1 +1\.00 +100 ' && ! printf '%s\n' \"\$1\" | grep -q '^?/web'" _ "$out"
check "one known owner, --project owner/name: the line says how many and how to see them" before "$out" '^1 session.s. under ./web have no known owner.*--project web without an owner, or no --project, shows them' '^Project +Client'
out=$(report --project acme-co/web --month 2026-11)
check "--project owner/name and a month with nothing: no line about ?/web" hasnt "$out" 'no known owner'

# ================= sessions with no end line (item 12)

fresh startonly
reg start sess-s "$TMP/gone/start-only" '"project":"example-org/start-only","client":"Start Client","branch":"session-07-ex1-crash"'
reg start sess-e "$TMP/gone/ended" '"project":"example-org/start-name","client":"Old Client","branch":"main"'
reg end   sess-e "$TMP/gone/ended" '"project":"example-org/end-name","client":"End Client","branch":"main"'
# QA N1: an end line whose fields are null (the hook could not read the repo at the end) falls
# back to the start line, field by field.
reg start sess-n "$TMP/gone/null-end" '"project":"example-org/null-end","client":"Null Client","branch":"session-04-ex2-gone"'
reg end   sess-n "$TMP/gone/null-end" '"project":null,"client":null,"branch":null,"machine":"Example Mac"'
# QA N4: two end lines, the newest with nulls. Each field comes from the newest end line that
# has it, as main read it, and only then from the start line.
reg start sess-2 "$TMP/gone/two-ends" '"project":"example-org/two-start","client":"Start2 Client","branch":"main"'
reg end   sess-2 "$TMP/gone/two-ends" '"project":"example-org/first-end","client":"First Client","branch":"session-08-ex3-two"'
reg end   sess-2 "$TMP/gone/two-ends" '"project":null,"client":null,"branch":null,"machine":"Example Mac"'
saved "$(batch "$(metric $A s 1 "$(dp sess-s cli 600 $T1)" "$(dp sess-e cli 360 $T1)" "$(dp sess-n cli 720 $T1)" "$(dp sess-2 cli 900 $T1)")")" > "$USAGE/2026-12-06-metrics.jsonl"
out=$(report --by-task)
check "no end line: project, client and task come from the start line" has "$out" '^example-org/start-only +Start Client +2026-12 +Ledger session 07: ex1-crash +1 +0\.17 '
check "an end line, when there is one, wins over the start line" bash -c "printf '%s\n' \"\$1\" | grep -Eq '^example-org/end-name +End Client' && ! printf '%s\n' \"\$1\" | grep -q 'start-name'" _ "$out"
check "an end line whose project, client and branch are null: each comes from the start line" has "$out" '^example-org/null-end +Null Client +2026-12 +Ledger session 04: ex2-gone +1 +0\.20 '
check "two end lines, the newest with nulls: each field comes from the older end line, not the start line" bash -c "printf '%s\n' \"\$1\" | grep -Eq '^example-org/first-end +First Client +2026-12 +Ledger session 08: ex3-two +1 +0\.25 ' && ! printf '%s\n' \"\$1\" | grep -q 'two-start'" _ "$out"

# ================= bad numbers in saved batches (item 3)

fresh bad
reg end sess-ok "$TMP/gone/bad-demo" '"project":"example-org/bad-demo"'
P='{"key":"session.id","value":{"stringValue":"sess-ok"}},{"key":"type","value":{"stringValue":"cli"}}'
{
  printf '{"received":"x","batch":{"resourceMetrics":[{"resource":[1,2],"scopeMetrics":[{"metrics":[{"name":"%s","sum":{"aggregationTemporality":1,"dataPoints":[' "$A"
  printf '{"attributes":[%s],"timeUnixNano":"%s","asDouble":3600},' "$P" "$T1"            # the one good point
  printf '{"attributes":[%s],"timeUnixNano":"%s","asDouble":"NaN"},' "$P" "$T1"           # not finite
  printf '{"attributes":[%s],"timeUnixNano":"%s","asDouble":NaN},' "$P" "$T1"             # not finite, as a JSON literal
  printf '{"attributes":[%s],"timeUnixNano":"%s","asDouble":1e999},' "$P" "$T1"           # infinite
  printf '{"attributes":[%s],"timeUnixNano":"%s","asDouble":-500},' "$P" "$T1"            # negative
  printf '{"attributes":[%s],"timeUnixNano":"%s","asInt":"lots"},' "$P" "$T1"             # not a number
  printf '{"attributes":[%s],"timeUnixNano":"%s","asDouble":true},' "$P" "$T1"            # not a number
  printf '"a string, not a point"]}},'
  printf '"not a metric",{"name":"%s","sum":[1]}]},"not a scope"]},"not a resource"]}}\n' "$K"
  printf '{"received":"x","batch":{"resourceMetrics":[{"resource":{"attributes":"oops"},"scopeMetrics":"oops"}]}}\n'
  printf 'not json\n'
} > "$USAGE/2026-12-06-metrics.jsonl"
out=$(report); rc=$?
check "bad numbers: the report still runs" test "$rc" = 0
check "bad numbers: only the good point counts" has "$out" '^example-org/bad-demo +2026-12 +1 +1\.00 +0 +0 +0 +0 +n/a *$'
check "bad numbers: counted in one line under the table" bash -c "printf '%s\n' \"\$1\" | grep -c 'Skipped 13 bad' | grep -qx 1" _ "$out"
check "bad numbers: the count comes under the table" before "$out" '^Total ' 'Skipped 13 bad'

# ================= active time without its type attribute (item 15)

fresh notype
reg end sess-t "$TMP/gone/no-type" '"project":"example-org/no-type"'
saved "$(batch "$(metric $A s 1 "$(dp sess-t - 1800 $T1)")" "$(metric $K tokens 1 "$(dp sess-t input 40 $T1)")")" \
  > "$USAGE/2026-12-06-metrics.jsonl"
out=$(report)
check "tokens but no active time: a warning under the table" before "$out" '^Total ' 'Warning: 1 row.s. have tokens but no active time'

# ================= a session with no project at all (QA B1, third round)
# No register line and no vcs.* attributes, and no --project: the row is "(no project)", which
# has no "/". The notes above the table must not trip on it.
fresh noproject
saved "$(batch "$(metric $A s 1 "$(dp sess-q cli 1800 $T1)")" "$(metric $K tokens 1 "$(dp sess-q input 11 $T1)")")" \
  > "$USAGE/2026-12-06-metrics.jsonl"
out=$(report); rc=$?
check "no project: the report exits 0" test "$rc" = 0
check "no project: a (no project) row, and no traceback" bash -c "printf '%s\n' \"\$1\" | grep -Eq '^\(no project\) +2026-12 +1 +0\.50 +11 ' && ! printf '%s\n' \"\$1\" | grep -q Traceback" _ "$out"
# The same in a backfill: one log with no folder (cwd) on record, so no project.
mkdir -p "$TMP/noproject-logs/-x"
printf '{"type":"assistant","sessionId":"sess-q","timestamp":"2026-12-06T10:00:00Z","message":{"id":"q1","usage":{"input_tokens":3,"output_tokens":4}}}\n' \
  > "$TMP/noproject-logs/-x/sess-q.jsonl"
out=$(CLAUDE_PROJECTS_DIR="$TMP/noproject-logs" report --backfill-from-logs); rc=$?
check "no project, backfill: the report exits 0" test "$rc" = 0
check "no project, backfill: a (no project) row, and no traceback" bash -c "printf '%s\n' \"\$1\" | grep -Eq '^\(no project\) +2026-12 +1 +0\.00 +3 +4 ' && ! printf '%s\n' \"\$1\" | grep -q Traceback" _ "$out"

# ================= no __pycache__ is written beside the scripts (item 16)

mkdir -p "$TMP/tree/skills/usage-report" "$TMP/tree/skills/restore-sessions"
cp "$REPORT" "$TMP/tree/skills/usage-report/"
cp "$HERE/../restore-sessions/2026-12-06-restore-sessions.py" "$TMP/tree/skills/restore-sessions/"
# The one run without -B, on purpose: it checks that the report itself writes no __pycache__.
# It runs on copies in the temporary folder, so nothing lands in the repo either way.
python3 -I "$TMP/tree/skills/usage-report/2026-12-06-usage-report.py" > /dev/null 2>&1
check "the report writes no __pycache__ folder" test -z "$(find "$TMP/tree" -name __pycache__)"

# ================= the hook and the report read a remote the same way (item 17)

cat > "$TMP/remotes.txt" <<'URLS'
git@github.com:Example-Org/Sample-App.git|example-org/sample-app
https://github.com/acme/widgets.git/|acme/widgets
https://github.com/acme/widgets.git//|acme/widgets
https://github.com/acme/widgets///|acme/widgets
ssh://git@git.example.invalid:22/acme/widgets|acme/widgets
https://someone:EXAMPLE_TOKEN@git.example.invalid/acme//widgets.git|acme/widgets
https://gitlab.example.invalid/group/sub/project.git|sub/project
/Users/someone/repos/web|
/Users/someone/repos/web/|
../web|
./owner/web|
~/repos/web|
file:///srv/git/acme/web.git|
git.example.invalid:web.git|
git@git.example.invalid:../web|
https://git.example.invalid|
URLS
python3 -I -B -c "
import importlib.util as u, sys
s = u.spec_from_file_location('q', '$REPORT'); m = u.module_from_spec(s); s.loader.exec_module(m)
for line in open(sys.argv[1]).read().splitlines():
    print(m.project_from_remote(line.split('|')[0]) or '')
" "$TMP/remotes.txt" > "$TMP/remotes.py.out" 2>&1
i=0; agree=0; right=0
while IFS='|' read -r url want; do
  i=$((i + 1))
  R="$TMP/remotes/r$i"; newrepo "$R" "$url"
  got_py=$(sed -n "${i}p" "$TMP/remotes.py.out")
  "$JQ" -cn --arg c "$R" '{hook_event_name: "SessionEnd", session_id: "s-remote", cwd: $c, reason: "other"}' \
    | ZEROE_AGENTIC_DIR="$TMP/hookreg" "$HOOK"
  got_sh=$(tail -n 1 "$TMP/hookreg/sessions.jsonl" | "$JQ" -r '.project // ""')
  [ "$got_py" = "$got_sh" ] && agree=$((agree + 1)) || echo "  differs: $url  report=$got_py  hook=$got_sh"
  [ "$got_py" = "$want" ] && right=$((right + 1)) || echo "  unexpected: $url  gave '$got_py', want '$want'"
done < "$TMP/remotes.txt"
check "remotes: the hook and the report agree on all $i" test "$agree" = "$i"
check "remotes: trailing slashes stripped, local paths give no project ($right of $i right)" test "$right" = "$i"

# ================= --sizes: typical hours and tokens per task size (G4, KIT-239)
# A made-up run folder: ten finished M tasks (queue files name <item>/<slug>, sessions run on
# session-NN-<item>-<slug>; M1 has two sessions, a fix round), nine finished S tasks (one from
# the run's docs/tasks/, one matched only through state.json's worker record, the rest by a
# whole session branch), one task file with no size line, one Ledger session with no task file,
# an M not merged yet, an L matched by its Orca task title and not merged, and no finished L.

fresh sizes
RUN="$ZEROE_AGENTIC_DIR/coordinator/run_s"; QS="$RUN/queue/started"; SREPO="$TMP/sizes-repo"
mkdir -p "$QS" "$RUN/specs" "$SREPO/docs/tasks/demo"
qfile() {  # qfile <file> <title> <size or -> [branch]: one task file's header
  { echo "---"; echo "title: $2"; echo "files: a.md"; [ "$3" != "-" ] && echo "size: $3"
    [ -n "${4:-}" ] && echo "branch: $4"; echo "---"; echo "$2"; } > "$1"
}
MERGED=""; DPA=""; DPK=""
add_dp() {  # add_dp <session> <seconds> <input> <output>
  DPA="$DPA${DPA:+,}$(dp "$1" cli "$2" $T1)"
  DPK="$DPK${DPK:+,}$(dp "$1" input "$3" $T1),$(dp "$1" output "$4" $T1)"
}
merged() { MERGED="$MERGED${MERGED:+,}\"https://example.invalid/pr/$1\":{\"branch\":\"$1\",\"status\":\"merged\"}"; }
for k in 1 2 3 4 5 6 7 8 9 10; do
  qfile "$QS/m$(printf %02d $k).md" "M task $k" M "EX-$((100 + k))/m-task-$k"
  b="session-$((10 + k))-ex$((100 + k))-m-task-$k"; merged "$b"
  if [ "$k" = 1 ]; then
    reg end sess-m1a "$TMP/gone/sizes" "\"project\":\"example-org/sizes\",\"branch\":\"$b\""; add_dp sess-m1a 180 50 5
    reg end sess-m1b "$TMP/gone/sizes" "\"project\":\"example-org/sizes\",\"branch\":\"$b\""; add_dp sess-m1b 180 50 5
  else
    reg end "sess-m$k" "$TMP/gone/sizes" "\"project\":\"example-org/sizes\",\"branch\":\"$b\""; add_dp "sess-m$k" $((360 * k)) $((100 * k)) $((10 * k))
  fi
done
for k in 1 2 3 4 5 6 7 8 9; do
  b="session-$((40 + k))-ex$((200 + k))-s-task-$k"
  case $k in
    1) qfile "$SREPO/docs/tasks/demo/001-s-task-1.md" "S task 1" S "$b" ;;
    9) b="dev/s-task-9"; qfile "$QS/s09.md" "S task 9" S ;;
    *) qfile "$QS/s0$k.md" "S task $k" S "$b" ;;
  esac
  merged "$b"
  reg end "sess-s$k" "$TMP/gone/sizes" "\"project\":\"example-org/sizes\",\"branch\":\"$b\""; add_dp "sess-s$k" 600 10 1
done
qfile "$QS/x1.md" "No size task" - "EX-300/no-size"; merged session-60-ex300-no-size
reg end sess-x1 "$TMP/gone/sizes" '"project":"example-org/sizes","branch":"session-60-ex300-no-size"'; add_dp sess-x1 60 1 1
merged session-61-ex301-nothing
reg end sess-x2 "$TMP/gone/sizes" '"project":"example-org/sizes","branch":"session-61-ex301-nothing"'; add_dp sess-x2 60 1 1
qfile "$QS/x3.md" "M open task" M "EX-302/m-open"
reg end sess-x3 "$TMP/gone/sizes" '"project":"example-org/sizes","branch":"session-62-ex302-m-open"'; add_dp sess-x3 60 1 1
qfile "$QS/x4.md" "Title sized task" L
reg start sess-t "$TMP/gone/sizes" '"project":"example-org/sizes","orca_terminal":"term_t1"'; add_dp sess-t 60 1 1
reg end sess-h "$TMP/gone/sizes" '"project":"example-org/sizes","branch":"main"'; add_dp sess-h 9999 9999 9999   # no task: not counted
printf '{"repo_path":"%s","workers":{"ctx_s9":{"branch":"dev/s-task-9","spec_file":"%s/specs/s09.md","status":"released"}},"prs":{%s}}\n' \
  "$SREPO" "$RUN" "$MERGED" > "$RUN/state.json"
saved "$(batch "$(metric $A s 1 "$DPA")" "$(metric $K tokens 1 "$DPK")")" > "$USAGE/2026-12-06-metrics.jsonl"
cat > "$ORCA_BIN" <<'STUB'
#!/bin/bash
case "$1 $2" in
  "orchestration run-list") echo '{"result":{"runs":[{"id":"run_a"}]}}' ;;
  "orchestration run-show") echo '{"result":{"run":{"id":"run_a","coordinator_handle":"term_coord"}}}' ;;
  "orchestration task-list") echo '{"result":{"tasks":[{"id":"task_t","status":"dispatched","title":"Title sized task","dispatchId":"ctx_t","assignee":"term_t1"}]}}' ;;
  "orchestration dispatch-show") echo '{"result":{"dispatch":{}}}' ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$ORCA_BIN"
files_sum() { find "$RUN" "$SREPO" -type f | LC_ALL=C sort | xargs cat | cksum; }
before_sum=$(files_sum)
out=$(report --sizes); rc=$?
# M: per-task seconds 360, 720, ... 3600 (M1's two sessions add up to 360): median 1980 s = 0.55 h.
# Tokens per task 110 k (input 100 k + output 10 k): median (550 + 660) / 2 = 605.
check "--sizes: ten finished M tasks print the median hours and tokens" has "$out" '^M +10 +0\.55 +605$'
check "--sizes: nine finished S tasks print 'not enough tasks yet', never a number" has "$out" '^S +9 +not enough tasks yet +not enough tasks yet$'
check "--sizes: no finished L is not an error" bash -c "[ $rc = 0 ] && printf '%s\n' \"\$1\" | grep -Eq '^L +0 +not enough tasks yet +not enough tasks yet$'" _ "$out"
check "--sizes: a task with no size line and one with no task file are counted apart" has "$out" '^No size: 1 task.s. whose task file has no size line, and 1 task.s. that match no task file\.'
check "--sizes: tasks not merged (one by branch, one by Orca title) are counted apart" has "$out" '^2 task.s. with a size have no merged pull request on record yet'
check "--sizes: the section comes under the table" before "$out" '^Total ' '^Typical hours and tokens per task size$'
check "--sizes: says the figures are typical (median)" has "$out" 'Typical figures are the median per finished task'
check "--sizes: no invoice or billing words" hasnt "$out" '[Ii]nvoic|[Bb]ill'
check "--sizes: changes no task file or state" test "$before_sum" = "$(files_sum)"
out=$(report --sizes --month 2026-11)
check "--sizes: --month narrows the table, not the size figures" has "$out" '^M +10 +0\.55 +605$'
out=$(report --sizes --project other-org/nothing)
check "--sizes: --project leaves out other projects' tasks" has "$out" '^M +0 +not enough tasks yet'
out=$(report --by-task)
check "--by-task alone prints no size section" hasnt "$out" 'Typical hours and tokens per task size'

# ================= backfill from session logs (unsupported)

export ZEROE_AGENTIC_DIR="$TMP/zeroe"
REPO_L="$TMP/work/log-demo";  newrepo "$REPO_L" git@github.com:example-org/log-demo.git
REPO_L2="$TMP/work/log-demo2"; newrepo "$REPO_L2" git@github.com:other-org/log-demo.git
L="$CLAUDE_PROJECTS_DIR/-x-log-demo"; mkdir -p "$L/sess-l/subagents" "$CLAUDE_PROJECTS_DIR/-x-gone" "$CLAUDE_PROJECTS_DIR/-x-log-demo2"
e() {  # e <type> <time> <extra JSON fields>: one session-log entry for sess-l
  printf '{"type":"%s","sessionId":"sess-l","cwd":"%s","gitBranch":"session-05-ex9-thing","timestamp":"2026-12-06T%sZ",%s}\n' "$1" "$REPO_L" "$2" "$3"
}
u() { printf '"message":{"id":"%s","role":"assistant","usage":{"input_tokens":%s,"output_tokens":%s,"cache_read_input_tokens":%s,"cache_creation_input_tokens":%s}}' "$@"; }
noid() { printf '"message":{"role":"assistant","usage":{"input_tokens":%s,"output_tokens":1}}' "$1"; }
{
  e user 10:00:00 '"message":{"role":"user","content":"SECRET_PROMPT_TEXT please do the thing"}'
  e assistant 10:01:00 "$(u m1 100 50 1000 200)"
  e assistant 10:01:00 "$(u m1 100 50 1000 200)"
  e assistant 10:01:10 "$(noid 3)"
  e assistant 10:01:20 "$(noid 4)"
  printf '{not json\n'
  printf '[1,2]\n'
  e user 16:31:00 '"message":{"role":"user","content":[{"type":"tool_result","content":"SECRET_TOOL_OUTPUT"}]}'
  e assistant 16:33:00 "$(u m2 10 5 0 0)"
  e user 16:36:00 '"message":{"role":"user","content":"SECRET_PROMPT_TEXT next"}'
  e assistant 16:37:00 "$(u m3 1 1 0 0)"
  e assistant 16:37:30 '"message":"a string where an object belongs"'
} > "$L/sess-l.jsonl"
{
  e user 10:00:30 '"message":{"role":"user","content":"subagent task"}'
  e assistant 10:02:00 "$(u s1 5 5 0 0)"
} > "$L/sess-l/subagents/agent-1.jsonl"
printf '{"type":"assistant","sessionId":"sess-g","cwd":"%s/gone/other-folder","timestamp":"2026-12-06T10:00:00Z","message":{"id":"g1","usage":{"input_tokens":7,"output_tokens":7}}}\n' "$TMP" > "$CLAUDE_PROJECTS_DIR/-x-gone/sess-g.jsonl"
printf '{"type":"assistant","sessionId":"sess-l2","cwd":"%s","timestamp":"2026-12-06T10:00:00Z","message":{"id":"o1","usage":{"input_tokens":9,"output_tokens":9}}}\n' "$REPO_L2" > "$CLAUDE_PROJECTS_DIR/-x-log-demo2/sess-l2.jsonl"
# A session in a log-demo folder that has since been deleted: its owner is not known (QA B1).
mkdir -p "$CLAUDE_PROJECTS_DIR/-x-gone-log-demo"
printf '{"type":"assistant","sessionId":"sess-d","cwd":"%s/gone/log-demo","timestamp":"2026-12-06T10:00:00Z","message":{"id":"d1","usage":{"input_tokens":5,"output_tokens":5}}}\n' "$TMP" > "$CLAUDE_PROJECTS_DIR/-x-gone-log-demo/sess-d.jsonl"

out=$(report --backfill-from-logs)
check "backfill: says it is unsupported, at the top" bash -c "printf '%s\n' \"\$1\" | head -n 1 | grep -q 'UNSUPPORTED, FOR TESTING THE REPORT.S SHAPE ONLY'" _ "$out"
check "backfill: says it again at the bottom" bash -c "printf '%s\n' \"\$1\" | tail -n 1 | grep -q 'UNSUPPORTED'" _ "$out"
# active: 10:00-10:02 (main and subagent overlap, counted once) + 16:31-16:33 + 16:36-16:37
# = 120 + 120 + 60 = 300 s; the 6.5 h tool wait and the wait before a typed prompt are not counted.
# tokens: m1 once, the two entries with no id each counted (3 + 4 input, 1 + 1 output).
check "backfill: hours and tokens, waits and repeats left out" has "$out" '^example-org/log-demo +2026-12 +1 +0\.08 +123 +63 +1,000 +200 +n/a *$'
check "backfill: entries with no id are each counted, not merged" hasnt "$out" '^example-org/log-demo +2026-12 +1 +0\.08 +119 '
check "backfill: bad log lines are skipped and counted, never fatal" has "$out" '^Skipped 3 bad log line'
check "backfill: a folder that is gone still gets a name" has "$out" '^\?/other-folder +2026-12 +1 '
check "backfill: no prompt or tool text is printed" hasnt "$out" 'SECRET_'
check "backfill: no invoice or billing words" hasnt "$out" '[Ii]nvoic|[Bb]ill'
check "backfill: a deleted log-demo folder stays ?/log-demo, on its own row" has "$out" '^\?/log-demo +2026-12 +1 +0\.00 +5 +5 +0 +0 +n/a *$'
check "backfill: a line above the table names ?/log-demo and both known log-demo rows" before "$out" '^Sessions under ./log-demo have no known owner, and example-org/log-demo, other-org/log-demo have the same name' '^Project +Client'
out=$(report --backfill-from-logs --project log-demo)
check "backfill: --project keeps only that name" hasnt "$out" 'other-folder'
check "backfill: --project name shows ?/log-demo on its own row" has "$out" '^\?/log-demo +2026-12 +1 +0\.00 +5 '
out=$(report --backfill-from-logs --project example-org/log-demo)
check "backfill: --project owner/name leaves out another owner's repo of the same name" bash -c "printf '%s\n' \"\$1\" | grep -q '^example-org/log-demo' && ! printf '%s\n' \"\$1\" | grep -q 'other-org'" _ "$out"
check "backfill: --project owner/name does not count the deleted folder's ?/log-demo session" bash -c "printf '%s\n' \"\$1\" | grep -Eq '^Total +1 +0\.08 +123 +63 ' && ! printf '%s\n' \"\$1\" | grep -q '^?/log-demo'" _ "$out"
check "backfill: --project owner/name says how many ?/log-demo sessions it left out" before "$out" '^1 session.s. under ./log-demo have no known owner, so they are not in example-org/log-demo.s row' '^Project +Client'
out=$(report --backfill-from-logs --by-task --project log-demo)
check "backfill: --by-task reads the Ledger branch" has "$out" 'Ledger session 05: ex9-thing'

ROLL="$CODEX_HOME/sessions/2026/12/15"
mkdir -p "$ROLL"
cat > "$ROLL/rollout-count.jsonl" <<'JSON'
{"type":"session_meta","payload":{"id":"codex-demo","cwd":"/missing","git":{"repository_url":"https://github.com/example-org/demo.git","branch":"session-11-demo"}}}
{"type":"event_msg","timestamp":"2026-11-30T23:59:00Z","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":30}}}}
{"type":"event_msg","timestamp":"2026-12-01T00:00:00Z","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":72}}}}
{"type":"event_msg","timestamp":"2026-12-01T00:01:00Z","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":72}}}}
JSON
out=$(report --project example-org/demo --month 2026-12 --by-task)
check "Codex deltas count once across UTC months" has "$out" 'example-org/demo · 2026-12 · Ledger session 11: demo · 42 tokens'
# QA N3: every Python run above used -B, so this test wrote no bytecode beside the scripts.
check "this test wrote no .pyc file beside the scripts" test -z "$(pyc_beside)"

echo
if [ "$fails" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$fails check(s) wrong."; exit 1
