#!/bin/bash
# May a merged worker's workspace be removed? The only git a round runs, so the automation's
# allow list names this script instead of "git -C", which would let a git alias run any command.
#
#   skills/coordinate/2026-12-06-cleanup-check.sh <run id> <dispatch id>
#
# It takes the workspace and the worker's pull request from the run's state.json, never from the
# command line. The workspace must be inside settings.workspaces_root (workspace_in_root in
# 2026-12-06-workspace.sh, the same check run-checks makes). Then it asks:
#   git -C <workspace> rev-parse HEAD        the workspace's last commit
#   gh pr view <pull request> --json ...     merged into main, and at which head (GitHub answers)
#   git -C <workspace> status --porcelain --ignore-submodules=all    changes that are not committed
# Both git commands go through safe_git: core.fsmonitor off, no hooks, no signature display. The
# shared repo config is one a worker can change, so before any git command it refuses (exit 1)
# a workspace whose repo config names a program git could run, such as a clean filter that
# git status would run (repo_config_runs_nothing, G98). It runs no git fetch and changes no git
# config, so nothing in the shared repo changes.
#
# Prints "head <sha>", "in main: yes|no", "clean: yes|no".
# "in main" is yes only when GitHub says the pull request is MERGED, its base is main, and its
# head is the workspace's last commit.
# Exit 0: both yes, so the workspace may be removed. 3: one is no (it says which): keep it.
# 1: it could not tell (no state, no workspace, no pull request, git or gh failed). 2: wrong arguments.

JQ=$(command -v jq || echo /usr/bin/jq)
HERE=$(cd "$(dirname "$0")" && pwd -P)
STATE_PY="$HERE/2026-12-06-round-state.py"

run=${1-}; dispatch=${2-}
if [ -z "$run" ] || [ -z "$dispatch" ]; then
  echo "usage: $0 <run id> <dispatch id>" >&2
  exit 2
fi
fail() { echo "cleanup-check: $*" >&2; exit 1; }
case "$run" in *[!A-Za-z0-9_.-]*) fail "not a run id: $run" ;; esac
case "$dispatch" in *[!A-Za-z0-9_.-]*) fail "not a dispatch id: $dispatch" ;; esac
# shellcheck source=2026-12-06-workspace.sh
. "$HERE/2026-12-06-workspace.sh" || fail "cannot read $HERE/2026-12-06-workspace.sh"

BASE=${ZEROE_AGENTIC_DIR:-$HOME/.zeroe-agentic}
SDIR="$BASE/coordinator/$run"
[ -f "$SDIR/state.json" ] || fail "no coordinator state for $run at $SDIR"
state=$(cat "$SDIR/state.json") || fail "cannot read $SDIR/state.json"

ws=$("$JQ" -r --arg d "$dispatch" '.workers[$d].worktree // empty' <<<"$state")
pr=$("$JQ" -r --arg d "$dispatch" '.workers[$d].pr // empty' <<<"$state")
why=$(workspace_in_root "$state" "$ws" 2>&1 >/dev/null) || fail "$dispatch: $why"
[ -n "$pr" ] || fail "no pull request recorded for $dispatch"
python3 -I "$STATE_PY" check-url "$pr" --run "$run" >/dev/null 2>&1 || fail "the pull request recorded for $dispatch is not one of this run's repo: $pr"

why=$(repo_config_runs_nothing "$ws" 2>&1) || fail "$dispatch: $why"
head=$(safe_git -C "$ws" rev-parse HEAD 2>/dev/null) || fail "git could not read the workspace's last commit"
printf '%s' "$head" | LC_ALL=C grep -Eqx '[0-9a-f]{40}' || fail "git gave an odd commit for the workspace: $head"
echo "head $head"

view=$(gh pr view "$pr" --json state,baseRefName,headRefOid,headRefName,isCrossRepository,url 2>/dev/null) || fail "gh could not read $pr"
IFS=$'\t' read -r prstate base prhead <<<"$("$JQ" -r '[.state, .baseRefName, .headRefOid] | @tsv' <<<"$view" 2>/dev/null)"
[ -n "$prstate" ] && [ -n "$prhead" ] || fail "could not read the state and head of $pr"
if [ "$prstate" = MERGED ] && [ "$base" = main ] && [ "$prhead" = "$head" ]; then in_main=yes; else in_main=no; fi
if "$JQ" -e '.home != null' <<<"$state" >/dev/null; then
  branch=$("$JQ" -r --arg d "$dispatch" '.workers[$d].branch // empty' <<<"$state")
  repo=$("$JQ" -r '.repo_path' <<<"$state")
  [ -f "$ws/.git" ] && [ -n "$branch" ] || fail "expected a linked worktree"
  [ "$(safe_git -C "$ws" symbolic-ref --short HEAD)" = "$branch" ] || fail "worker branch changed"
  [ "$(safe_git -C "$ws" rev-parse --path-format=absolute --git-common-dir)" = "$repo/.git" ] || fail "worker repo changed"
  "$JQ" -e --arg b "$branch" --arg url "$pr" '.headRefName == $b and .url == $url and .isCrossRepository == false' \
    <<<"$view" >/dev/null || fail "wrong pull request or branch"
fi
echo "in main: $in_main"

changes=$(safe_git -C "$ws" status --porcelain --ignore-submodules=all 2>/dev/null) || fail "git status failed in the workspace"
if [ -z "$changes" ]; then clean=yes; else clean=no; fi
echo "clean: $clean"

[ "$in_main" = yes ] && [ "$clean" = yes ] && exit 0
if [ "$in_main" = no ]; then
  if [ "$prstate" != MERGED ]; then echo "keep it: $pr is $prstate, not merged" >&2
  elif [ "$base" != main ]; then echo "keep it: $pr was merged into $base, not main" >&2
  else echo "keep it: the workspace's last commit is not the head GitHub merged (${prhead:0:12})" >&2
  fi
fi
[ "$clean" = yes ] || echo "keep it: the workspace has unsaved changes" >&2
exit 3
