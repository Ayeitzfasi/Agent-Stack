#!/bin/bash
# Stop hook for the zeroe-agentic plugin (decisions 18 and 44, plan task "Add jscpd to the kit").
# Keeps an Orca worker from finishing while its branch adds a copy of existing code. It runs the
# project's own duplicate-code command, `npm run dupcheck` (jscpd 5.4.3, pinned in the starter
# template's package.json), the same command the worker rule names and the template's CI runs.
#
# It blocks only when all of these hold:
#  - the session is an Orca worker: ORCA_TERMINAL_HANDLE is set and Orca's worker list shows a
#    worker on that terminal that is not released, the same test the guard uses. A coordinator,
#    a person's own session or a session Orca did not start is never blocked;
#  - the folder is a git repo on a branch other than main or prod;
#  - its top folder's package.json has a "dupcheck" script, so this kit's repo and projects not
#    on Node are left alone;
#  - Claude Code has not already sent this stop back once (stop_hook_active), so it cannot loop;
#  - and `npm run dupcheck` exits non-zero. Its output becomes the reason.
# It fails open: when jq, Node, npm, the pinned jscpd (node_modules/.bin/jscpd) or origin/main is
# missing, or Orca cannot say who the session is, the session finishes with a one-line note that
# the check did not run. CI runs the same check on the pull request, so nothing merges unchecked.
# It reads no code itself and sends nothing anywhere; jscpd's own settings are the project's
# .jscpd.json.
# Test: hooks/2026-12-12-test-dupcheck-stop.sh

input=$(cat 2>/dev/null) || input=""

JQ=/usr/bin/jq
[ -x "$JQ" ] || JQ=$(command -v jq 2>/dev/null) || exit 0

# Finish with a one-line note shown to the person; never blocks.
note() {
  "$JQ" -cn --arg m "Duplicate-code check not run: $1" '{systemMessage: $m}'
  exit 0
}

[ "$("$JQ" -r '.stop_hook_active // false' <<<"$input" 2>/dev/null)" = true ] && exit 0

cwd=$("$JQ" -r '.cwd // empty' <<<"$input" 2>/dev/null)
[ -n "$cwd" ] && [ -d "$cwd" ] || cwd=$PWD
command -v git >/dev/null 2>&1 || exit 0
top=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null) || exit 0
pkg="$top/package.json"
[ -f "$pkg" ] && [ ! -L "$pkg" ] || exit 0
"$JQ" -e '(.scripts.dupcheck | type) == "string" and (.scripts.dupcheck | length) > 0' "$pkg" >/dev/null 2>&1 || exit 0

branch=$(git -C "$top" symbolic-ref --short -q HEAD 2>/dev/null) || exit 0
case "$branch" in main | prod | "") exit 0 ;; esac

# Is this session an Orca worker? ORCA_CLI_BIN_DIR first, as the guard does: Orca sets it, and
# PATH holds folders an agent can write to.
handle=${ORCA_TERMINAL_HANDLE:-}
[ -n "$handle" ] || exit 0
if [ -n "${ORCA_CLI_BIN_DIR:-}" ] && [ -x "$ORCA_CLI_BIN_DIR/orca" ]; then
  orca_bin=$ORCA_CLI_BIN_DIR/orca
else
  orca_bin=$(command -v orca 2>/dev/null) || note "Orca's command was not found, so this hook cannot tell whether this session is a worker. Run npm run dupcheck yourself."
fi
state=unknown cursor="" page=0
while [ "$page" -lt 20 ]; do
  page=$((page + 1))
  args=(orchestration worker-list --environment local --json --limit 100)
  [ -n "$cursor" ] && args+=(--cursor "$cursor")
  out=$("$orca_bin" "${args[@]}" 2>/dev/null) || break
  ans=$("$JQ" -r --arg h "$handle" '
    if type == "object" and .ok == true and (.result.workers | type) == "array" then
      (if [.result.workers[] | select(type == "object" and .terminal == $h and .terminalState != "released")] | length > 0
       then "yes" else "no" end) + " " + ((.result.nextCursor // "") | tostring)
    else "bad" end' <<<"$out" 2>/dev/null) || ans=bad
  read -r kind cursor <<<"$ans"
  case "$kind" in
    yes) state=yes; break ;;
    no) if [ -z "$cursor" ]; then state=no; break; fi ;;
    *) break ;;
  esac
done
case "$state" in
  yes) ;;
  no) exit 0 ;;
  *) note "Orca could not say whether this session is a worker. Run npm run dupcheck yourself." ;;
esac

command -v node >/dev/null 2>&1 || note "Node is not installed on this Mac. CI runs the check on the pull request."
command -v npm >/dev/null 2>&1 || note "npm is not installed on this Mac. CI runs the check on the pull request."
[ -x "$top/node_modules/.bin/jscpd" ] || note "jscpd is not installed in this project. Run npm ci (or bash scripts/setup.sh), then npm run dupcheck."
git -C "$top" rev-parse --verify -q origin/main >/dev/null 2>&1 || note "origin/main is not here to compare with. Run git fetch origin main, then npm run dupcheck."

out=$(cd "$top" && npm run --silent dupcheck 2>&1)
rc=$?
[ "$rc" -eq 0 ] && exit 0
[ "${#out}" -gt 4000 ] && out="...${out: -4000}"
"$JQ" -cn --arg r "The duplicate-code check (npm run dupcheck) failed with exit code $rc: this branch adds a copy of existing code, or the check could not run. Reuse the existing code. If a copy must stay, wrap it in jscpd:ignore-start and jscpd:ignore-end comments with the reason and list it in the pull request description. Then run npm run dupcheck again. Its output:
$out" '{decision: "block", reason: $r}'
exit 0
