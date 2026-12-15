#!/usr/bin/env python3
"""Collect Claude Code's usage numbers on this Mac (decision 26).

Claude Code can send its metrics over OpenTelemetry: token counts, a cost estimate and active
time. OpenTelemetry (OTel) is a standard way for programs to report numbers; OTLP is its
delivery format. Claude Code can send OTLP as JSON over plain HTTP, so this small receiver,
built only from Python's standard library, takes those batches and appends each one to a file:

  ${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/usage/YYYY-MM-DD-metrics.jsonl
  one line per batch: {"received": "<UTC time>", "batch": <the batch, trimmed>}

/usage-report reads those files. Each batch is trimmed to what the report uses before it is
saved: the three metrics below, and on each of them only the attributes in KEEP_ATTRS. Everything
else Claude Code attaches, such as user.email, the account ids and organization.id, is dropped
and never written.

  claude_code.active_time.total   claude_code.token.usage   claude_code.cost.usage

What it accepts, and nothing else:
  - it listens on 127.0.0.1 only, so nothing off this Mac can reach it;
  - a shared secret: every request must carry "Authorization: Bearer <key>". The receiver never
    prints the key. It lives in two places on this Mac, and nowhere else:
      1. usage/receiver-key (permissions 600). The receiver makes it on its first run: it writes
         a temporary file in the same folder, then moves it into place, so no one ever reads a
         half-written key. If the file is empty, it writes a new key and says so; if it holds a
         key that is too short, it stops and says what to do.
      2. Claude Code's setting OTEL_EXPORTER_OTLP_HEADERS, in the "env" block of
         ~/.claude/settings.json. Its value is "Authorization=Bearer " followed by the contents
         of receiver-key. Claude Code ignores this setting in a repo's .claude/settings.json.
    When the key in receiver-key changes, the setting must change with it;
  - POST /v1/metrics with Content-Type application/json, and a body no bigger than the cap
    (512 KiB by default), sent with a Content-Length or in chunks (Transfer-Encoding: chunked);
  - a body that is a JSON object holding only "resourceMetrics", a list.
It refuses logs and traces (/v1/logs, /v1/traces), any other path or method, compressed
bodies, and any request that carries an Origin header (a web page in a browser always sends
one; Claude Code never does).

So that one slow caller cannot hold it up, each request runs on its own thread and has 15
seconds in all, not per read, before its connection is closed. At most 8 connections are open
at once (MAX_OPEN). A connection beyond that gets a 503, and its request is read for at most
half a second so the caller sees the 503 rather than a reset; then it is closed. No thread or
timer is started for it. A program on this Mac can hold all 8 open, and batches then get a 503
until it lets go: that is the trade-off for the cap. Once a day's file passes 50 MB, batches
are no longer saved that day; it says so once on its error output.

  usage-receiver.py [--port 4318] [--max-bytes 524288]

Run it with python3 -I. It writes only under the usage folder.
"""

import argparse
import datetime as dt
import hmac
import json
import os
import re
import secrets
import select
import socket
import stat
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HOST = "127.0.0.1"
DEFAULT_PORT = 4318             # OTLP's usual port for HTTP
DEFAULT_MAX_BYTES = 512 * 1024  # one request's body
REQUEST_DEADLINE = 15.0         # seconds for a whole request, from connect to reply
MAX_DAY_BYTES = 50 * 1024 * 1024  # a day's file stops growing past this
MAX_OPEN = 8                    # connections handled at once; more get a 503
BUSY_DRAIN_SECONDS = 0.5        # a refused caller's request is read for at most this long,
BUSY_DRAIN_GAP = 0.1            # and until it sends nothing new for this long
_BUSY_BODY = b'{"error": "too many connections at once; try again"}'
BUSY_REPLY = (b"HTTP/1.1 503 Service Unavailable\r\nContent-Type: application/json\r\n"
              b"Content-Length: " + str(len(_BUSY_BODY)).encode() + b"\r\n"
              b"Connection: close\r\n\r\n" + _BUSY_BODY)
KEY_FILE = "receiver-key"
KEY_MIN = 16                    # characters

# What is kept from each batch. Keep this in step with what 2026-12-06-usage-report.py reads
# (its ATTRS_READ); the test script checks that the two agree.
KEEP_METRICS = ("claude_code.active_time.total", "claude_code.token.usage", "claude_code.cost.usage")
KEEP_ATTRS = ("session.id", "type", "model", "query_source", "speed", "effort",
              "agent.name", "skill.name", "vcs.owner.name", "vcs.repository.name")
VALUE_KINDS = ("stringValue", "intValue", "doubleValue", "boolValue")
CONTROL = re.compile(r"[\x00-\x1f\x7f-\x9f]")


def usage_dir():
    base = Path(os.environ.get("ZEROE_AGENTIC_DIR") or Path.home() / ".zeroe-agentic")
    return base / "usage"


def stamp():
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def say(text):
    """One line to the error output, with control characters taken out."""
    sys.stderr.write(f"{stamp()} {CONTROL.sub('?', text)}\n")
    sys.stderr.flush()


# ---------- the shared secret

def _write_new_key(folder, path, replace):
    """A new key, written whole to a temporary file in the same folder (600), then moved to
    path in one step, so a reader sees no key or the whole key, never part of one.
    replace=False: hard-link it into place, which fails if a key appeared meanwhile (another
    receiver starting at the same moment); that key is then used. replace=True: rename it over
    the empty file."""
    fd, tmp = tempfile.mkstemp(prefix=".receiver-key.", dir=folder)   # made with 600
    try:
        try:
            os.write(fd, (secrets.token_urlsafe(32) + "\n").encode())
            os.fsync(fd)
        finally:
            os.close(fd)
        if replace:
            os.replace(tmp, path)
        else:
            try:
                os.link(tmp, path)
            except FileExistsError:
                pass
    finally:
        try:
            os.unlink(tmp)
        except FileNotFoundError:
            pass


def _read_key(path):
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)   # a symlink here is refused
    except OSError as e:
        raise SystemExit(f"usage receiver: could not open {path} ({e.strerror}); "
                         "it must be a file you own, not a link")
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode) or st.st_uid != os.getuid():
            raise SystemExit(f"usage receiver: {path} must be a file you own")
        if st.st_mode & 0o077:
            os.fchmod(fd, 0o600)
        return os.read(fd, 4096).decode("ascii", "replace").strip()
    finally:
        os.close(fd)


def load_key(folder):
    """The key from usage/receiver-key, made on the first run. Never printed.
    An empty file gets a new key: nobody can hold a copy of an empty key, so nothing breaks.
    A key that is there but too short is not replaced, because Claude Code's setting may hold
    a copy of it: the receiver stops and says what to do."""
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    path = folder / KEY_FILE
    if not os.path.lexists(path):
        _write_new_key(folder, path, replace=False)
    key = _read_key(path)
    if not key:
        _write_new_key(folder, path, replace=True)
        key = _read_key(path)
        say(f"usage receiver: {path} was empty, so a new key was written to it. Put the new key in "
            "OTEL_EXPORTER_OTLP_HEADERS in ~/.claude/settings.json (see /usage-report's SKILL.md).")
    if len(key) < KEY_MIN or CONTROL.search(key) or " " in key:
        raise SystemExit(
            f"usage receiver: the key in {path} is shorter than {KEY_MIN} characters, or holds "
            "spaces or control characters, so it was not used. To make a new key: delete that "
            "file, start the receiver again, and put the new key in OTEL_EXPORTER_OTLP_HEADERS "
            "in ~/.claude/settings.json (see /usage-report's SKILL.md).")
    return key


# ---------- the batch

def check_batch(body):
    """The parsed batch if body is an OTLP metrics batch in JSON, else None."""
    try:
        data = json.loads(body.decode("utf-8"))
    except Exception:
        return None
    if not isinstance(data, dict) or set(data) != {"resourceMetrics"}:
        return None
    if not isinstance(data["resourceMetrics"], list):
        return None
    return data


def _list(x):
    return x if isinstance(x, list) else []


def _keep_attrs(lst):
    out = []
    for a in _list(lst):
        if not isinstance(a, dict) or a.get("key") not in KEEP_ATTRS or not isinstance(a.get("value"), dict):
            continue
        v = a["value"]
        kind = next((k for k in VALUE_KINDS if k in v), None)
        if kind:
            out.append({"key": a["key"], "value": {kind: v[kind]}})
    return out


def trim_batch(data):
    """Only what the report uses: the three metrics, their data points' times and values, and
    the attributes in KEEP_ATTRS. Anything shaped wrongly is left out, not saved."""
    kept = []
    for rm in _list(data.get("resourceMetrics")):
        if not isinstance(rm, dict):
            continue
        res = rm.get("resource")
        scopes = []
        for sm in _list(rm.get("scopeMetrics")):
            if not isinstance(sm, dict):
                continue
            metrics = []
            for m in _list(sm.get("metrics")):
                if not isinstance(m, dict) or m.get("name") not in KEEP_METRICS:
                    continue
                kind = next((k for k in ("sum", "gauge") if isinstance(m.get(k), dict)), None)
                if not kind:
                    continue
                body = m[kind]
                points = []
                for dp in _list(body.get("dataPoints")):
                    if not isinstance(dp, dict):
                        continue
                    p = {"attributes": _keep_attrs(dp.get("attributes"))}
                    for k in ("startTimeUnixNano", "timeUnixNano", "asDouble", "asInt"):
                        if k in dp:
                            p[k] = dp[k]
                    points.append(p)
                if points:
                    b = {"dataPoints": points}
                    if "aggregationTemporality" in body:
                        b["aggregationTemporality"] = body["aggregationTemporality"]
                    metrics.append({"name": m["name"], kind: b})
            if metrics:
                scopes.append({"metrics": metrics})
        if scopes:
            attrs = _keep_attrs(res.get("attributes")) if isinstance(res, dict) else []
            kept.append({"resource": {"attributes": attrs}, "scopeMetrics": scopes})
    return {"resourceMetrics": kept}


class DayFull(Exception):
    pass


_full_days = set()
_full_lock = threading.Lock()


def append_batch(data, now=None, max_day_bytes=MAX_DAY_BYTES):
    """Append one line, in one write, to today's file. A symlink in its place is refused."""
    now = now or dt.datetime.now(dt.timezone.utc)
    folder = usage_dir()
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    path = folder / f"{now:%Y-%m-%d}-metrics.jsonl"
    line = json.dumps({"received": now.strftime("%Y-%m-%dT%H:%M:%SZ"), "batch": data},
                      separators=(",", ":")) + "\n"
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_APPEND | os.O_NOFOLLOW, 0o600)
    try:
        if os.fstat(fd).st_size > max_day_bytes:
            with _full_lock:
                first = path.name not in _full_days
                _full_days.add(path.name)
            if first:
                say(f"{path.name} passed {max_day_bytes} bytes; no more batches are saved today")
            raise DayFull()
        os.write(fd, line.encode("utf-8"))
    finally:
        os.close(fd)


# ---------- the server

class BodyError(Exception):
    def __init__(self, code, why):
        super().__init__(why)
        self.code, self.why = code, why


class Handler(BaseHTTPRequestHandler):
    server_version = "zeroe-usage-receiver"
    sys_version = ""
    deadline_seconds = REQUEST_DEADLINE
    timeout = REQUEST_DEADLINE    # per read too, so no single read outlives the deadline
    max_bytes = DEFAULT_MAX_BYTES
    max_day_bytes = MAX_DAY_BYTES
    key = None

    # Each request gets one overall deadline. When it passes, the connection is shut, so a
    # caller that sends a byte at a time cannot keep it open.
    def setup(self):
        super().setup()
        self.expired = False
        self._timer = threading.Timer(self.deadline_seconds, self._expire)
        self._timer.daemon = True
        self._timer.start()

    def _expire(self):
        self.expired = True
        try:
            self.connection.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass

    def finish(self):
        self._timer.cancel()
        try:
            super().finish()
        except OSError:
            pass

    def reply(self, code, body=b"{}"):
        if self.expired:
            return
        try:
            self.send_response(code)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Connection", "close")
            self.end_headers()
            self.wfile.write(body)
        except OSError:
            pass
        self.close_connection = True

    def refuse(self, code, why):
        self.reply(code, json.dumps({"error": why}).encode())

    def authorised(self):
        given = self.headers.get_all("Authorization") or []
        if len(given) != 1 or not self.key:
            return False
        want = f"Bearer {self.key}".encode()
        return hmac.compare_digest(given[0].strip().encode("latin-1", "replace"), want)

    def read_body(self):
        te = (self.headers.get("Transfer-Encoding") or "").strip().lower()
        has_length = self.headers.get("Content-Length") is not None
        if te:
            if te != "chunked":
                raise BodyError(501, "only chunked transfer encoding is accepted")
            if has_length:
                raise BodyError(400, "a body cannot have both a Content-Length and chunks")
            return self.read_chunked()
        try:
            length = int(self.headers.get("Content-Length", ""))
        except ValueError:
            raise BodyError(411, "a Content-Length or a chunked body is required")
        if length < 0 or length > self.max_bytes:
            raise BodyError(413, f"bodies over {self.max_bytes} bytes are refused")
        body = self.rfile.read(length)
        if len(body) != length:
            raise BodyError(400, "the body was cut short")
        return body

    def read_chunked(self):
        """A chunked body, with a running cap on its size."""
        parts, total = [], 0
        while True:
            line = self.rfile.readline(1026)
            if not line.endswith(b"\n"):
                raise BodyError(400, "a chunk header was cut short or too long")
            try:
                size = int(line.split(b";", 1)[0].strip(), 16)
            except ValueError:
                raise BodyError(400, "a chunk size is not a number")
            if size < 0:
                raise BodyError(400, "a chunk size is not a number")
            if size == 0:
                break
            total += size
            if total > self.max_bytes:
                raise BodyError(413, f"bodies over {self.max_bytes} bytes are refused")
            chunk = self.rfile.read(size)
            if len(chunk) != size or self.rfile.readline(3) not in (b"\r\n", b"\n"):
                raise BodyError(400, "a chunk was cut short")
            parts.append(chunk)
        for _ in range(32):   # trailers, if any, end with an empty line
            line = self.rfile.readline(1026)
            if line in (b"\r\n", b"\n"):
                break
            if not line.endswith(b"\n"):
                raise BodyError(400, "the chunked body did not end")
        else:
            raise BodyError(400, "too many trailer lines")
        return b"".join(parts)

    def do_POST(self):
        if self.headers.get("Origin") is not None:
            return self.refuse(403, "requests from web pages are refused")
        if not self.authorised():
            return self.refuse(401, "the shared key is missing or wrong")
        if self.path.split("?", 1)[0] != "/v1/metrics":
            return self.refuse(404, "only /v1/metrics is accepted")
        ctype = (self.headers.get("Content-Type") or "").split(";", 1)[0].strip().lower()
        if ctype != "application/json":
            return self.refuse(415, "only application/json is accepted")
        if (self.headers.get("Content-Encoding") or "identity").lower() != "identity":
            return self.refuse(415, "compressed bodies are refused")
        try:
            body = self.read_body()
        except BodyError as e:
            return self.refuse(e.code, e.why)
        except OSError:
            return self.refuse(400, "the body could not be read")
        if self.expired:
            return
        data = check_batch(body)
        if data is None:
            return self.refuse(400, "not an OTLP metrics batch in JSON")
        try:
            append_batch(trim_batch(data), max_day_bytes=self.max_day_bytes)
        except DayFull:
            return self.refuse(507, "today's file is full; this batch was not saved")
        except OSError:
            return self.refuse(500, "could not save the batch")
        self.reply(200)

    def _not_allowed(self):
        self.refuse(405, "only POST is accepted")

    do_GET = do_PUT = do_DELETE = do_PATCH = do_HEAD = do_OPTIONS = _not_allowed

    def log_request(self, code="-", size="-"):   # keep quiet: one line per refusal only
        if not str(code).startswith("2"):
            method = str(getattr(self, "command", None))[:16]
            path = str(getattr(self, "path", ""))[:80]
            say(f"refused {code}: {method!r} {path!r}")

    def log_message(self, fmt, *args):
        pass


class Server(ThreadingHTTPServer):
    """ThreadingHTTPServer with a cap on open connections. process_request runs in the loop
    that accepts connections: a connection over the cap is answered 503 and closed there, so no
    thread or deadline timer is ever started for it."""
    daemon_threads = True
    max_open = MAX_OPEN

    def __init__(self, *a, **kw):
        super().__init__(*a, **kw)
        self.slots = threading.BoundedSemaphore(self.max_open)
        self.busy_said = None   # when the last "too many connections" line was written

    def process_request(self, request, client_address):
        if not self.slots.acquire(blocking=False):
            self.refuse_busy(request)
            return
        try:
            super().process_request(request, client_address)   # starts the request's thread
        except BaseException:
            self.slots.release()
            raise

    def process_request_thread(self, request, client_address):
        try:
            super().process_request_thread(request, client_address)
        finally:
            self.slots.release()

    def refuse_busy(self, request):
        try:
            request.setblocking(False)   # never wait on a caller that is not reading
            request.send(BUSY_REPLY)
            request.shutdown(socket.SHUT_WR)   # the 503 is all it gets
            self.drain(request)
        except OSError:
            pass
        self.shutdown_request(request)
        now = time.monotonic()
        if self.busy_said is None or now - self.busy_said >= 60:   # at most one line a minute
            self.busy_said = now
            say(f"refused 503: more than {self.max_open} connections at once")

    def drain(self, request):
        """Read what the caller sent, briefly, before closing. Closing a socket with unread
        bytes in it sends a reset, and a reset can wipe out the 503 before the caller reads
        it. Bounded: at most BUSY_DRAIN_SECONDS in all, a pause of BUSY_DRAIN_GAP with nothing
        new ends it, and at most one request's worth of bytes is read."""
        limit = getattr(self.RequestHandlerClass, "max_bytes", DEFAULT_MAX_BYTES) + 64 * 1024
        end = time.monotonic() + BUSY_DRAIN_SECONDS
        got = 0
        while got < limit:
            wait = min(BUSY_DRAIN_GAP, end - time.monotonic())
            if wait <= 0 or not select.select([request], [], [], wait)[0]:
                return
            data = request.recv(65536)
            if not data:   # the caller closed its side
                return
            got += len(data)

    def handle_error(self, request, client_address):   # one line, never a traceback
        say(f"a request failed: {sys.exc_info()[0].__name__}")


def main(argv=None):
    a = argparse.ArgumentParser(description="Collect Claude Code's OTLP metrics on localhost.")
    a.add_argument("--port", type=int, default=DEFAULT_PORT)
    a.add_argument("--max-bytes", type=int, default=DEFAULT_MAX_BYTES)
    a.add_argument("--deadline", type=float, default=REQUEST_DEADLINE, help=argparse.SUPPRESS)
    a.add_argument("--max-day-bytes", type=int, default=MAX_DAY_BYTES, help=argparse.SUPPRESS)
    a.add_argument("--max-open", type=int, default=MAX_OPEN, help=argparse.SUPPRESS)   # tests only
    args = a.parse_args(argv)
    Handler.max_bytes = args.max_bytes
    Handler.deadline_seconds = Handler.timeout = args.deadline
    Handler.max_day_bytes = args.max_day_bytes
    Server.max_open = max(1, args.max_open)
    Handler.key = load_key(usage_dir())
    server = Server((HOST, args.port), Handler)
    print(f"usage receiver: listening on http://{HOST}:{server.server_port}/v1/metrics, "
          f"saving to {usage_dir()}, key in {usage_dir() / KEY_FILE}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
