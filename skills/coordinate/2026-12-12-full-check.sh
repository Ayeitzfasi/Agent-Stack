#!/bin/bash
# One full run of every test at the end of a wave (KIT-51).
#
#   skills/coordinate/2026-12-12-full-check.sh [--list] [<repo folder>]
#
# Pull requests run only the tests their task touches, so slow ones (the Codex rules test takes
# about 38 minutes) are skipped on most of them. This runs them all once, so nothing that broke
# between wave ends stays hidden. It includes the CI shard patterns plus tests directly
# under skills/ in this repo (default: the repo this script sits in), and runs each one
# in turn, from the repo's top folder, with no time cap of its own. One at a time, to limit memory use when
# some tests build whole made-up worlds. --list prints the tests, one per line, and
# runs none.
#
# Why it exists beside CI: CI runs on a Linux runner without the Mac's tools, so some tests skip
# their real checks there. The Codex rules test (hooks/2026-12-08-test-codex-execpolicy.sh) needs
# codex installed, which only the Mac has. Run here, on the Mac, those tests check for real.
#
# The coordinator runs it as a background job (the Bash tool's run_in_background), so the Bash
# tool's 10-minute limit does not apply, and reads only its summary lines. It prints one line per
# test, then a total:
#   PASS|FAIL <exit code> <seconds>s <test path>
#   Total: <n> tests, <p> passed, <f> failed, <seconds>s. Logs: <folder>
# Each test's whole output is kept in the logs folder, a mktemp folder under $TMPDIR, kept after
# the run for reading; it holds test output only.
#
# Exit 0: every test passed. 1: at least one failed. 2: wrong arguments or no tests found.

HERE=$(cd "$(dirname "$0")" && pwd -P)
list=0
if [ "${1-}" = --list ]; then list=1; shift; fi
[ $# -le 1 ] || { echo "usage: $0 [--list] [<repo folder>]" >&2; exit 2; }
repo=${1:-$HERE/../..}
repo=$(cd "$repo" 2>/dev/null && pwd -P) || { echo "full-check: no such folder: ${1-}" >&2; exit 2; }

# Cover the CI shard patterns plus local tests directly under skills/.
tests=()
while IFS= read -r f; do [ -n "$f" ] && tests+=("$f"); done < <(
  cd "$repo" && shopt -s nullglob && for f in hooks/*-test-*.sh skills/*-test-*.sh skills/*/*-test-*.sh templates/*-test-*.sh; do
    [ -f "$f" ] && printf '%s\n' "$f"
  done
)
[ "${#tests[@]}" -gt 0 ] || { echo "full-check: no test scripts in $repo/hooks, $repo/skills or $repo/templates" >&2; exit 2; }
if [ "$list" -eq 1 ]; then printf '%s\n' "${tests[@]}"; exit 0; fi

logs=$(mktemp -d "${TMPDIR:-/tmp}/zeroe-full-check.XXXXXX") || { echo "full-check: cannot make a logs folder" >&2; exit 2; }

passed=0; failed=0; start_all=$(date +%s)
for t in "${tests[@]}"; do
  log="$logs/$(printf '%s' "$t" | tr '/' '_').log"
  start=$(date +%s)
  ( cd "$repo" && bash "$t" ) > "$log" 2>&1 < /dev/null
  rc=$?
  secs=$(( $(date +%s) - start ))
  if [ "$rc" -eq 0 ]; then passed=$((passed + 1)); word=PASS; else failed=$((failed + 1)); word=FAIL; fi
  printf '%s %s %ss %s\n' "$word" "$rc" "$secs" "$t"
done
printf 'Total: %s tests, %s passed, %s failed, %ss. Logs: %s\n' \
  "${#tests[@]}" "$passed" "$failed" "$(( $(date +%s) - start_all ))" "$logs"
[ "$failed" -eq 0 ]
