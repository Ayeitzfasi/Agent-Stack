#!/usr/bin/env bash
# Smoke test for a deployed site: does it actually answer? A deploy can "succeed" while the
# site is broken, so the workflow runs this after a deploy and fails the job when it does not.
#
# Usage: bash scripts/smoke.sh <url>
#   for example: bash scripts/smoke.sh https://example.com
#
# It loads two pages: the home page (<url>/) and the health route (<url>/health, or the path in
# SMOKE_HEALTH_PATH). Each must answer with a 2xx status, after following redirects. Each page
# gets five tries, ten seconds apart, because a fresh deploy can take a moment to come up. It
# exits 0 when both pages pass, 1 when either still fails after its last try, 2 on bad usage.
#
# It sends no secret and needs none: a smoke test checks only what any visitor can see.
# Portable: bash and curl, on macOS and Linux.
#
# Settings (environment variables, all optional):
#   SMOKE_HEALTH_PATH  the health route, default /health
#   SMOKE_TRIES        tries per page, default 5
#   SMOKE_WAIT         seconds between tries, default 10 (tests shorten it)
#   SMOKE_TIMEOUT      seconds one request may take, default 10
set -uo pipefail

usage() { echo "Usage: bash scripts/smoke.sh <url>   (an http:// or https:// address)" >&2; exit 2; }

[ "$#" -eq 1 ] || usage
base="$1"
case "$base" in
  http://*|https://*) ;;
  *) usage ;;
esac
base="${base%/}"

health="${SMOKE_HEALTH_PATH:-/health}"
case "$health" in /*) ;; *) health="/$health" ;; esac
tries="${SMOKE_TRIES:-5}"
pause="${SMOKE_WAIT:-10}"
timeout="${SMOKE_TIMEOUT:-10}"
for n in "$tries" "$pause" "$timeout"; do
  case "$n" in ''|*[!0-9]*) echo "SMOKE_TRIES, SMOKE_WAIT and SMOKE_TIMEOUT must be whole numbers." >&2; exit 2 ;; esac
done
[ "$tries" -ge 1 ] || { echo "SMOKE_TRIES must be at least 1." >&2; exit 2; }

if ! command -v curl >/dev/null 2>&1; then
  echo "FAILED: smoke. curl is not installed, so the site cannot be checked." >&2
  exit 1
fi

# One page: try up to $tries times; print one line per try; return 0 on the first 2xx.
check_page() {
  local url="$1" i code
  for i in $(seq 1 "$tries"); do
    code="$(curl -sS -L -o /dev/null -w '%{http_code}' --max-time "$timeout" "$url" 2>/dev/null)" || true
    case "$code" in
      2??) echo "ok: $url answered $code (try $i of $tries)"; return 0 ;;
    esac
    echo "not yet: $url answered ${code:-nothing} (try $i of $tries)"
    if [ "$i" -lt "$tries" ]; then sleep "$pause"; fi
  done
  echo "FAILED: smoke. $url did not answer with success after $tries tries." >&2
  return 1
}

bad=0
check_page "$base/" || bad=1
check_page "$base$health" || bad=1

if [ "$bad" -eq 0 ]; then
  echo "Smoke test passed: $base"
  exit 0
fi
echo "Smoke test failed: $base. The deploy finished, but the site does not work." >&2
exit 1
