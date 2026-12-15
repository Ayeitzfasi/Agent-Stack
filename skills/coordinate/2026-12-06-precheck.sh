#!/bin/bash
# Does a coordinating round have work? A cheap check with no model call, for the Orca
# automation's --precheck, so an empty round costs nothing.
#
#   skills/coordinate/2026-12-06-precheck.sh <run id>
#
# It reads usage first (decision 53's bands): the state helper's precheck runs the usage script,
# 2026-12-08-usage.py, before anything else. What it chose (usage_precheck in the state helper):
#   - "a queued task and a free worker slot" is a reason only when the band allows a start of at
#     least one such task (decide-start, as the round runs it);
#   - a failed or empty usage read gives a reason once while anything waits that a good read could
#     start: a queued task or a usage-stopped worker due to restart. The round raises
#     its one needs-you item and starts nothing. After that it gives none until a read succeeds and
#     fails again; the other reasons below still wake rounds as before. With nothing waiting, a
#     failed read gives no reason;
#   - a running worker whose decide-running action is not "go on" (wait in place, hand over to
#     Codex, worker-stop) gives a reason when that set of actions changes, once;
#   - Claude's extra usage that could be spent gives a reason once a day, for its needs-you item.
#   What it said last is kept in usage-precheck.json in the run's state folder (the files the
#   precheck writes are listed below).
#
# Exit 0, with one line per reason, when there is:
#   - a new message for the run (newer than the cursor in state.json);
#   - a pull request the state tracks whose state or head commit changed, or whose checks finished;
#   - a legacy review-failed pull request ready to recheck against CI;
#   - a queued task and a free worker slot, when the usage band allows its start and the start gate
#     does too (KIT-147, the state helper's start_gate): not while the run is paused, at the
#     owner's Mac-wide cap, or below the free-memory floor; stderr says which;
#   - main red (its newest checks run on a push failed) and merges not frozen, or main green again
#     while a main-red freeze holds; a frozen pull request once no freeze holds (G20). If gh cannot
#     read main's runs, that gives no reason, and a line on stderr says so;
#   - a running worker past settings.max_task_hours or settings.task_token_budget, or with no
#     change on screen or in git for settings.idle_minutes, that needs its status question; or one
#     asked that showed no progress since, that needs a stop (2026-12-12-stuck-workers.py check,
#     run in the state helper's precheck). A worker paused at a usage limit, held on a prompt or
#     run by Codex is never one. If the check fails, a line on stderr says why and the rest runs;
#   - in a run of the kit's own repo (round-state.py is-kit), an installed kit behind its install
#     source's branch (2026-12-13-kit-version.py check; main until the kit's prod exists), once
#     per new source head, as "kit behind its install source: <the check's line>". The head last
#     reported is kept in kit-version-precheck.json in the run's state folder. A check that cannot
#     read either side gives a line on stderr and no reason. It is asked unless a round holds the
#     lock or the run has no state;
#   - a held prompt, if the watch-workers script is installed;
#   - a morning summary due, if the needs-you script is installed.
# Exit 1 when there is none, when another round holds the lock, or when the run has no state.
#
# The lock rule is the state helper's, the same one `lock` uses: a lock is held while its start
# or its latest heartbeat is within lock_stale_minutes. A stale lock does not stop the check:
# the watcher and needs-you are still asked, and the next round takes the lock over.
#
# It only reads: orca orchestration inbox, orca account list --json, memory_pressure -Q (or
# /proc/meminfo), every run's state.json and the review lock, gh pr view, gh pr checks,
# gh run list, the watcher's --once and needs-you's due, orca orchestration worker-show and
# worker-read, the kit's manifest and its source branch's head commit on GitHub (gh api), and
# writes only usage-precheck.json, stuck-workers.json and kit-version-precheck.json. It
# only notices a red main; the round sets and lifts the freeze.
#
# Before a Codex start, the round runs the other form:
#
#   skills/coordinate/2026-12-06-precheck.sh --codex-start <workspace>
#
# It refuses a workspace holding a `.codex` folder or file, at any depth and in any case: Codex
# reads a project's .codex/config.toml, which could loosen the sandbox or switch off the rules
# file (docs/2026-12-08-codex-control.md, "How the coordinator installs it"). Exit 0 when the
# workspace has none, 1 with one line naming each one found, 2 for a missing or unreadable
# workspace. It only reads.

HERE=$(cd "$(dirname "$0")" && pwd -P)
ROOT=${CLAUDE_PLUGIN_ROOT:-$(cd "$HERE/../.." && pwd -P)}
STATE_PY="$HERE/2026-12-06-round-state.py"
WATCH="$ROOT/skills/watch-workers/2026-12-06-watch-workers.sh"
NEEDS_YOU="$ROOT/skills/needs-you/2026-12-06-needs-you.py"

if [ "${1-}" = --codex-start ]; then
  ws=${2-}
  if [ -z "$ws" ] || [ ! -d "$ws" ] || [ -L "$ws" ]; then
    echo "usage: $0 --codex-start <workspace>: no such workspace folder: $ws" >&2
    exit 2
  fi
  found=$(find "$ws" -path "$ws/.git" -prune -o -iname .codex -print 2>/dev/null) \
    || { echo "precheck: the workspace $ws could not be read, so the Codex start is refused" >&2; exit 2; }
  if [ -n "$found" ]; then
    printf '%s\n' "$found" | while IFS= read -r f; do echo "precheck: a Codex worker may not start in a workspace holding $f"; done
    exit 1
  fi
  exit 0
fi

run=${1-}
if [ -z "$run" ]; then
  echo "usage: $0 <run id>" >&2
  exit 2
fi

python3 -I "$STATE_PY" precheck "$run"
rc=$?

# 0: reasons found. 1: nothing found, and the lock is free or stale, so the kit check, the watcher
# and needs-you are worth asking. 3: a round holds the lock. 2: the run has no state. Anything
# else: the helper failed. Skip.
case "$rc" in 0|1) ;; *) exit 1 ;; esac

# Is the installed kit behind its install source? Only in a run of the kit's own repo (is-kit, as
# the coordinate skill's step d.4 asks). The source branch is main until the kit's prod exists;
# then KIT_SOURCE_BRANCH becomes prod. A "kit behind" line is a reason once per new source head:
# the head last reported is kept in kit-version-precheck.json in the run's state folder. A check
# that cannot read either side says so on stderr and gives no reason.
KIT_SOURCE_BRANCH=main
kit_reason=0
if python3 -I "$STATE_PY" is-kit "$run" >/dev/null 2>&1; then
  kit_repo=$(python3 -I "$STATE_PY" get "$run" repo 2>/dev/null)
  kit_out=$(python3 -I "$HERE/2026-12-13-kit-version.py" check --repo "$kit_repo" --branch "$KIT_SOURCE_BRANCH" 2>&1)
  kit_rc=$?
  kit_line=$(printf '%s\n' "$kit_out" | tail -n 1)
  case "$kit_rc" in
    0) ;;
    4)
      head12=${kit_line##* at }
      mark="${ZEROE_AGENTIC_DIR:-$HOME/.zeroe-agentic}/coordinator/$run/kit-version-precheck.json"
      last=""
      [ -f "$mark" ] && [ ! -L "$mark" ] && last=$(sed -n 's/.*"reported_head": *"\([0-9a-f]\{12\}\)".*/\1/p' "$mark" | head -n 1)
      if printf '%s' "$head12" | grep -Eqx '[0-9a-f]{12}' && [ "$head12" != "$last" ]; then
        echo "kit behind its install source: $kit_line"
        kit_reason=1
        if [ ! -L "$mark" ]; then
          printf '{"reported_head": "%s"}\n' "$head12" > "$mark.tmp.$$" && mv -f "$mark.tmp.$$" "$mark"
        fi
      fi ;;
    *) echo "precheck: the kit version was not checked: $kit_line" >&2 ;;
  esac
fi
[ "$rc" = 0 ] && exit 0
[ "$kit_reason" = 1 ] && exit 0

if [ -x "$WATCH" ]; then
  file=$(python3 -I "$STATE_PY" dispatch-file "$run" 2>/dev/null)
  if [ -n "$file" ] && [ -s "$file" ]; then
    held=$("$WATCH" --once --dispatch-file "$file" 2>/dev/null | grep -c '^{')
    if [ "${held:-0}" -gt 0 ]; then
      echo "$held held prompt(s) found by the watcher"
      exit 0
    fi
  fi
fi
if [ -f "$NEEDS_YOU" ] && python3 -I "$NEEDS_YOU" due >/dev/null 2>&1; then
  echo "the morning summary is due"
  exit 0
fi
exit 1
