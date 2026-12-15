#!/usr/bin/env python3
"""The dead-man ping (plan task "Add a dead-man alert", G33; session 151).

Each coordinating round sends one ping to the owner's Healthchecks.io check. When no ping comes
for the check's period and grace (90 and 15 minutes, set in Healthchecks.io), the service alerts
the owner's phone: the Mac slept, Orca died, or the rounds stopped. The owner makes the check and
puts its ping address in this Mac's profile (${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/profile.json,
key heartbeat.url); the kit only sends.

Usage (Python standard library only, run it with python3 -I):
  2026-12-13-heartbeat.py ping

It reads the address through the kit's profile reader (2026-12-11-profile.py, heartbeat_url(),
which reads the local file only and accepts https://hc-ping.com/<uuid> or
https://hc-ping.com/<ping key>/<slug>, nothing else), and sends one plain GET with a 10-second
timeout: no body, no data about the run, no redirect followed. The address is a secret: it is
never printed or logged, never put on a command line or in the environment (Python's own HTTP
client, not curl), and never part of an error line.

Exit codes:
  0  the ping was sent (the service answered 2xx)
  3  the alert is not set up: no address in the profile, or one the reader refuses (one line why)
  4  the ping failed: the line says why, without the address
  2  wrong arguments
A failure never raises out of the script: a round goes on whatever the ping does.
"""

import importlib.util
import signal
import socket
import sys
import urllib.error
import urllib.request
from pathlib import Path

PROFILE_PY = Path(__file__).resolve().parent / "2026-12-11-profile.py"
TIMEOUT = 10   # seconds, the whole request's limit for each blocking step
USER_AGENT = "zeroe-agentic-heartbeat"


class NoRedirect(urllib.request.HTTPRedirectHandler):
    """A 3xx is a failed ping: the address goes to hc-ping.com and nowhere else."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def default_opener():
    return urllib.request.build_opener(NoRedirect)


def read_address():
    """(address, problem) through the profile reader. A reader that cannot run is a problem."""
    try:
        spec = importlib.util.spec_from_file_location("zeroe_profile", str(PROFILE_PY))
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        return mod.heartbeat_url()
    except Exception as e:   # never raise out: the round goes on
        return None, "the profile reader could not run (%s)" % e.__class__.__name__


def why_failed(e):
    """One short reason for a failed ping, never the address."""
    if isinstance(e, urllib.error.HTTPError):
        return "the service answered HTTP %d" % e.code
    if isinstance(e, urllib.error.URLError):
        r = e.reason
        if isinstance(r, (socket.timeout, TimeoutError)):
            return "no answer within %d seconds" % TIMEOUT
        if isinstance(r, OSError) and r.strerror:
            return "%s (%s)" % (r.strerror, r.__class__.__name__)
        return "the request failed (%s)" % r.__class__.__name__
    if isinstance(e, (socket.timeout, TimeoutError)):
        return "no answer within %d seconds" % TIMEOUT
    if isinstance(e, OSError) and e.strerror:
        return "%s (%s)" % (e.strerror, e.__class__.__name__)
    return "the request failed (%s)" % e.__class__.__name__


def scrub(text, address):
    """The reason with the address, and its secret path, taken out, in case a library quoted it."""
    if address:
        text = text.replace(address, "<address>")
        tail = address.split("hc-ping.com/", 1)[-1]
        if tail:
            text = text.replace(tail, "<address>")
    return text


def ping(opener=None):
    """Send the ping. Returns (exit code, one line). Never raises."""
    address = None
    try:
        address, problem = read_address()
        if address is None:
            if problem:
                return 3, "Dead-man alert not set up: %s." % problem
            return 3, ("Dead-man alert not set up: no heartbeat.url in the profile, so no ping was sent.")
        req = urllib.request.Request(address, method="GET", headers={"User-Agent": USER_AGENT})
        with (opener or default_opener()).open(req, timeout=TIMEOUT) as resp:
            code = resp.getcode()
            resp.read(1024)
        if code is None or not 200 <= code < 300:
            return 4, "Dead-man ping failed: the service answered HTTP %s." % code
        return 0, "Dead-man ping sent."
    except Exception as e:   # never raise out: the round goes on
        return 4, scrub("Dead-man ping failed: %s." % why_failed(e), address)


def on_alarm(signum, frame):
    raise TimeoutError("deadline")


def main(argv, opener=None):
    if argv != ["ping"]:
        print("usage: 2026-12-13-heartbeat.py ping", file=sys.stderr)
        return 2
    # urllib's timeout covers each blocking step but not the name lookup, so the whole ping also
    # gets one deadline, where the platform has an alarm (the main thread only).
    alarm = hasattr(signal, "SIGALRM")
    if alarm:
        try:
            signal.signal(signal.SIGALRM, on_alarm)
            signal.alarm(TIMEOUT)
        except ValueError:   # not the main thread: urllib's own timeout still holds
            alarm = False
    try:
        code, line = ping(opener)
    finally:
        if alarm:
            signal.alarm(0)
    print(line)
    return code


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except SystemExit:
        raise
    except BaseException:   # even an interrupt is a failed ping, not a traceback
        print("Dead-man ping failed: it was interrupted.")
        sys.exit(4)
