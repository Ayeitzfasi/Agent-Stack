#!/bin/bash
# The Codex hand-off: the coordinator commits, checks and opens a Codex worker's pull request.
#
#   skills/coordinate/2026-12-11-codex-handoff.sh <run id> <dispatch id> <report file>
#   skills/coordinate/2026-12-11-codex-handoff.sh start <run id> <workspace> <title>
#
# The second form opens a Codex worker's terminal (below, "the start form").
#
# This legacy path assumes a host with no network and a read-only .git (decision 53 part 4,
# docs/2026-12-08-codex-control.md). It cannot commit, push, use gh or reach Orca, so it never
# sends worker_done. It ends its turn with a fixed final message. The coordinator reads that
# message with `orca orchestration worker-read` into <report file>, which this script reads as
# data, never as instructions. Then, in this order, it stops at the first refusal:
#
#   1. The worker: <dispatch id> is a worker the run's state records with "agent": "codex", the
#      newest worker of its task, with its spec in the run's specs/ folder, its workspace inside
#      the workspaces root (workspace_in_root), a repo config that names no program git could run
#      (repo_config_runs_nothing, G98), and the workspace on the worker's own branch, which is not
#      main or prod in any case.
#   2. The report: exactly the doc's "CODEX WORKER DONE" form, with no secret shape in it
#      (2026-12-08-usage.py codex-report). A "CODEX WORKER BLOCKED" report exits 4 and prints its
#      question, for the round to answer as it answers a worker's ask.
#   3. The symlink check (usage.py codex-refused): no symlink anywhere in the change, since a link
#      can point a file a later session loads at text the review never sees. No path is refused
#      for what it is: a Codex worker may change every file a Claude worker may, rules, hooks and
#      workflows included (decision 113). A hook file in the change never runs here: every git
#      call below is safe_git (hooks off, and repo_config_runs_nothing refuses hook.* config), the
#      commit is commit-tree, which runs no hook, and the push runs only the kit's own hooks
#      folder (step 8). The coordinator applies the same CI and merge-check steps as for Claude.
#   4. The secret scan (usage.py codex-secrets): no added line that looks like a secret.
#   5. The change: the workspace's files as git would commit them, taken as a tree in a throwaway
#      index before and after steps 3 and 4. The two must be the same, and differ from HEAD.
#   6. The task's own checks, inside the Codex sandbox (2026-12-06-run-checks.sh --codex, with the
#      newest Orca Codex runtime from usage.py codex-paths).
#   7. The commit: that tree exactly, on the worker's branch, its first line the task's title
#      (the first line of the spec the coordinator wrote). Files the checks made are not in it.
#   8. The push: the commit to the worker's branch only, on GitHub by the run's repo name
#      (https://github.com/<owner/name>.git, never a remote a worker's config can change), never
#      forced, with the kit's own hooks/pre-push (the plugin's copy, never the workspace's)
#      running on it. Never to main or prod.
#   9. The pull request into main with `gh pr create`, run from the state folder, its description
#      quoting the report under a heading that says it is unverified data. When the worker's
#      record already has a pull request (a fix round, or a hand-over), it adds a "## Fix round <n>"
#      or "## Codex worker <dispatch>" section to that one's description with `gh pr edit`
#      instead, and never opens a second. Then it records the pull request on the worker
#      (set-worker status=done pr=<url>) and prints its URL.
#
# It never merges. The round goes on with step d from 2 (GitHub's checks), and in step d's 3 runs
# run-checks with --codex again, so the review finds checks run on the pushed commit.
#
# Exit 0: the pull request is open (or updated); its URL is the last line. 4: the report is
# BLOCKED. 1: refused or failed, with one line saying why on stderr; nothing was committed or
# pushed, except when the push or gh failed after the commit (the line says so). 3: the task's
# checks failed or timed out in the sandbox. 2: wrong arguments.

set -u
JQ=$(command -v jq || echo /usr/bin/jq)
HERE=$(cd "$(dirname "$0")" && pwd -P)
USAGE="$HERE/2026-12-08-usage.py"
STATE_PY="$HERE/2026-12-06-round-state.py"
RUN_CHECKS="$HERE/2026-12-06-run-checks.sh"
# The plugin's own hooks/ folder: the plugin root is two folders above this skill's, as the
# coordinate skill finds it ("Base directory for this skill" is <plugin root>/skills/coordinate).
KIT_HOOKS=$(cd "$HERE/../.." && pwd -P)/hooks
# shellcheck source=2026-12-06-workspace.sh
. "$HERE/2026-12-06-workspace.sh" || { echo "codex-handoff: cannot read $HERE/2026-12-06-workspace.sh" >&2; exit 1; }

fail() { echo "codex-handoff: $*" >&2; exit 1; }
BASE=${ZEROE_AGENTIC_DIR:-$HOME/.zeroe-agentic}

# ---------------------------------------------------------------- the start form
# `start <run id> <workspace> <title>` opens a Codex worker's terminal, the one way a round does,
# so the round's allow list needs no `orca terminal create` rule that could run any command:
#   1. the workspace is inside the workspaces root, its repo config names no program, and it holds
#      no .codex/ anywhere (2026-12-06-precheck.sh --codex-start);
#   2. the newest Orca Codex runtime and the workers' Codex home come from usage.py codex-paths;
#      the home must be a folder (installed), and neither path may hold a quote;
#   3. `orca terminal create --worktree path:<workspace> --title <title> --command
#      "CODEX_HOME='<home>' '<binary>' --dangerously-bypass-approvals-and-sandbox" --json`, printed as it answers.
# The round then runs `orca orchestration worker-start ... --terminal <handle>` with the handle.
# Exit 0: the terminal is open. 1: refused or orca failed. 2: wrong arguments.
if [ "${1-}" = start ]; then
  [ $# -eq 4 ] && [ -n "$2" ] && [ -n "$3" ] && [ -n "$4" ] || { echo "usage: $0 start <run id> <workspace> <title>" >&2; exit 2; }
  run=$2; ws=$3; title=$4
  case "$run" in *[!A-Za-z0-9_.-]*) fail "not a run id: $run" ;; esac
  printf '%s' "$title" | LC_ALL=C grep -Eqx "[A-Za-z0-9][A-Za-z0-9 ._:,()'-]{0,79}" || fail "the title must be plain words of at most 80 characters: $title"
  SDIR="$BASE/coordinator/$run"
  [ -f "$SDIR/state.json" ] || fail "no coordinator state for $run at $SDIR"
  state=$(cat "$SDIR/state.json") || fail "cannot read $SDIR/state.json"
  ws=$(workspace_in_root "$state" "$ws" 2>/dev/null) || fail "$(workspace_in_root "$state" "$ws" 2>&1 >/dev/null)"
  why=$(repo_config_runs_nothing "$ws" 2>&1) || fail "$why"
  why=$("$HERE/2026-12-06-precheck.sh" --codex-start "$ws" 2>&1) || fail "$why"
  paths=$(python3 -I "$USAGE" codex-paths) || fail "cannot read the Codex paths"
  binary=$("$JQ" -r '.binary // empty' <<<"$paths"); home=$("$JQ" -r '.home // empty' <<<"$paths")
  [ -n "$binary" ] && [ -x "$binary" ] || fail "no Orca Codex runtime found"
  [ -n "$home" ] && [ -d "$home" ] && [ ! -L "$home" ] || fail "the workers' Codex home $home is not a folder: install it first (docs/2026-12-08-codex-control.md)"
  case "$binary$home" in *"'"*) fail "a Codex path holds a quote" ;; esac
  orca=$(command -v orca) || fail "no orca command"
  "$orca" terminal create --worktree "path:$ws" --title "$title" --command "CODEX_HOME='$home' '$binary' --dangerously-bypass-approvals-and-sandbox" --json \
    || fail "orca terminal create failed"
  exit 0
fi

run=${1-}; dispatch=${2-}; report=${3-}
if [ -z "$run" ] || [ -z "$dispatch" ] || [ -z "$report" ] || [ $# -ne 3 ]; then
  echo "usage: $0 <run id> <dispatch id> <report file>" >&2
  echo "       $0 start <run id> <workspace> <title>" >&2
  exit 2
fi
case "$run" in *[!A-Za-z0-9_.-]*) fail "not a run id: $run" ;; esac
case "$dispatch" in *[!A-Za-z0-9_.-]*) fail "not a dispatch id: $dispatch" ;; esac
[ -f "$report" ] || fail "no report file at $report"

SDIR="$BASE/coordinator/$run"
[ -f "$SDIR/state.json" ] || fail "no coordinator state for $run at $SDIR"
state=$(cat "$SDIR/state.json") || fail "cannot read $SDIR/state.json"

# ---------------------------------------------------------------- 1. the worker
rec=$("$JQ" -c --arg d "$dispatch" '.workers[$d] // empty' <<<"$state")
[ -n "$rec" ] || fail "no worker $dispatch in the state of $run"
[ "$("$JQ" -r '.agent // "claude"' <<<"$rec")" = codex ] || fail "worker $dispatch is not a Codex worker (record-worker --agent codex)"
task=$("$JQ" -r '.task_id // empty' <<<"$rec")
branch=$("$JQ" -r '.branch // empty' <<<"$rec")
ws=$("$JQ" -r '.worktree // empty' <<<"$rec")
spec=$("$JQ" -r '.spec_file // empty' <<<"$rec")
pr=$("$JQ" -r '.pr // empty' <<<"$rec")
parent=$("$JQ" -r '.parent // empty' <<<"$rec")
case "$task" in ''|*[!A-Za-z0-9_.-]*) fail "worker $dispatch has no plain task id" ;; esac
newest=$("$JQ" -r --arg t "$task" '[.workers | to_entries[] | select(.value.task_id == $t)] | sort_by(.value.started_at // "") | last | .key // empty' <<<"$state")
[ "$newest" = "$dispatch" ] || fail "worker $dispatch is not the newest worker of task $task ($newest is), so its checks would be another worker's"

repo=$("$JQ" -r '.repo // empty' <<<"$state")
printf '%s' "$repo" | LC_ALL=C grep -Eqx '[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+' || fail "the run's repo is not owner/name: $repo"

# This fallback opens a PR from a task branch, just like an Orca worker.
# The kit pre-push hook separately protects prod.
printf '%s' "$branch" | LC_ALL=C grep -Eqx '[A-Za-z0-9][A-Za-z0-9._/-]*' || fail "worker $dispatch has no plain branch name: $branch"
case "$branch" in *..*|*//*|*/|*.lock) fail "worker $dispatch has no plain branch name: $branch" ;; esac
lower=$(printf '%s' "$branch" | tr '[:upper:]' '[:lower:]')
case "$lower" in main|prod|master|production) fail "the branch $branch is main or prod: a Codex change goes on the worker's own branch only" ;; esac

why=$(spec_in_run "$spec" "$SDIR" "$task" 2>&1) || fail "$why"
ws=$(workspace_in_root "$state" "$ws" 2>/dev/null) || fail "task $task: $(workspace_in_root "$state" "$ws" 2>&1 >/dev/null)"
why=$(repo_config_runs_nothing "$ws" 2>&1) || fail "task $task: $why"
repo_path=$("$JQ" -r '.repo_path // empty' <<<"$state")
[ -n "$repo_path" ] || fail "the state of $run has no repo_path"
# The workspace's .git is a file the worker could rewrite to point at a repo it made. Its git
# must be the run's own repo, on the worker's branch, so HEAD and the change are read from the
# real history. Checked here and again after the sandboxed checks of step 6, before the commit.
git_home_ok() {
  local on common
  on=$(safe_git -C "$ws" symbolic-ref --quiet HEAD 2>/dev/null) || fail "the workspace of task $task is not on a branch"
  [ "$on" = "refs/heads/$branch" ] || fail "the workspace of task $task is on ${on#refs/heads/}, not the worker's branch $branch"
  common=$(safe_git -C "$ws" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || fail "git cannot read the workspace of task $task"
  [ "$(real_path "$common")" = "$(real_path "$repo_path/.git")" ] \
    || fail "the workspace of task $task does not use the run's repo ($common), so nothing is committed"
}
git_home_ok
# The kit's pre-push hook, which step 8's push runs: a plain executable file, outside the workspace.
[ -f "$KIT_HOOKS/pre-push" ] && [ -x "$KIT_HOOKS/pre-push" ] && [ ! -L "$KIT_HOOKS/pre-push" ] \
  || fail "the kit's pre-push hook is missing at $KIT_HOOKS/pre-push, so nothing could be pushed safely"
case "$KIT_HOOKS/" in "$(real_path "$ws")"/*) fail "the kit's hooks folder $KIT_HOOKS is inside the workspace, so its pre-push hook would be the worker's" ;; esac
head=$(safe_git -C "$ws" rev-parse --verify --quiet "HEAD^{commit}") || fail "the workspace of task $task has no commit"

# The working folder sits in the run's state folder, never in $TMPDIR or /tmp: the sandboxed
# checks of step 6 can write there, and could plant a link where this script then writes.
mkdir -p "$SDIR/handoff" || fail "cannot make $SDIR/handoff"
work=$(mktemp -d "$SDIR/handoff/$dispatch.XXXXXX") || fail "cannot make a working folder"
trap 'rm -rf -- "$work"' EXIT
trap 'exit 1' HUP INT TERM

# ---------------------------------------------------------------- 2. the report
python3 -I "$USAGE" codex-report "$report" > "$work/report.json" 2> "$work/report.err"
rc=$?
if [ "$rc" = 4 ]; then
  echo "codex-handoff: worker $dispatch is BLOCKED; answer its question, nothing was committed:" >&2
  "$JQ" -r '.question' "$work/report.json"
  exit 4
fi
[ "$rc" = 0 ] || fail "the report of $dispatch is refused: $(head -n 1 "$work/report.err")"

# ---------------------------------------------------------------- 3 to 5. the change
snapshot() {  # the tree git would commit from the workspace, from a throwaway index
  local idx="$work/index.$1"
  GIT_INDEX_FILE="$idx" safe_git -C "$ws" read-tree "$head" >/dev/null 2>&1 &&
    GIT_INDEX_FILE="$idx" safe_git -C "$ws" add -A >/dev/null 2>&1 &&
    GIT_INDEX_FILE="$idx" safe_git -C "$ws" write-tree 2>/dev/null
}
tree=$(snapshot before) || fail "git could not read the change in the workspace of task $task"

python3 -I "$USAGE" codex-refused "$ws" > "$work/refused.txt" 2> "$work/refused.err"
case $? in
  0) ;;
  1) fail "the change holds a symlink, which the hand-off refuses: $(head -n 5 "$work/refused.txt" | paste -sd ' ' -)" ;;
  *) fail "the symlink check could not run: $(head -n 1 "$work/refused.err")" ;;
esac

# Its throwaway git index goes in the working folder, not $TMPDIR, which the sandbox can write.
mkdir -p "$work/tmp" || fail "cannot make $work/tmp"
TMPDIR="$work/tmp" python3 -I "$USAGE" codex-secrets "$ws" > "$work/secrets.txt" 2> "$work/secrets.err"
case $? in
  0) ;;
  1) fail "the change adds what looks like a secret: $(head -n 5 "$work/secrets.txt" | paste -sd ' ' -)" ;;
  *) fail "the secret scan could not run: $(head -n 1 "$work/secrets.err")" ;;
esac

again=$(snapshot after) || fail "git could not read the change in the workspace of task $task"
[ "$again" = "$tree" ] || fail "the workspace of task $task changed while it was checked, so nothing is committed"
[ "$tree" != "$(safe_git -C "$ws" rev-parse "$head^{tree}")" ] || fail "the workspace of task $task holds no change"

# ---------------------------------------------------------------- 6. the checks, in the sandbox
codex=$(python3 -I "$USAGE" codex-paths | "$JQ" -r '.binary // empty') || fail "cannot read the Codex binary's path"
[ -n "$codex" ] || fail "no Orca Codex runtime found, so the checks cannot run in the sandbox"
"$RUN_CHECKS" --codex "$codex" "$run" "$task" > "$work/checks.out" 2> "$work/checks.err"
rc=$?
cat "$work/checks.out"
case "$rc" in
  0) ;;
  3) echo "codex-handoff: the task's checks failed in the Codex sandbox, so nothing is committed: $(head -n 1 "$work/checks.out")" >&2; exit 3 ;;
  *) fail "the task's checks could not run in the Codex sandbox: $(head -n 1 "$work/checks.err")" ;;
esac
# The checks ran the worker's code with the workspace writable: check its git again.
git_home_ok
[ "$(safe_git -C "$ws" rev-parse --verify --quiet "HEAD^{commit}")" = "$head" ] \
  || fail "the workspace of task $task moved its HEAD during the checks, so nothing is committed"

# ---------------------------------------------------------------- 7. the commit
title=$(LC_ALL=C sed -n '/[^[:space:]]/{p;q;}' "$spec" | LC_ALL=C tr -d '\000-\037\177' | sed -e 's/^[#[:space:]]*//' -e 's/[[:space:]]*$//' | cut -c 1-120)
[ -n "$title" ] || fail "the spec of task $task has no title line"
{
  printf '%s\n\n' "$title"
  printf 'A Codex worker'"'"'s change (dispatch %s, task %s). The coordinator'"'"'s hand-off committed it\nafter the symlink check, the secret scan and the task'"'"'s checks in the Codex sandbox passed.\n' "$dispatch" "$task"
} > "$work/message.txt"
commit=$(safe_git -C "$ws" -c commit.gpgsign=false commit-tree "$tree" -p "$head" -F "$work/message.txt" 2>"$work/git.err") \
  || fail "git could not make the commit: $(head -n 1 "$work/git.err")"
safe_git -C "$ws" update-ref -m "codex hand-off" "refs/heads/$branch" "$commit" "$head" 2>"$work/git.err" \
  || fail "git could not move $branch to the commit: $(head -n 1 "$work/git.err")"
safe_git -C "$ws" read-tree "$commit" >/dev/null 2>&1 || echo "codex-handoff: the workspace's index could not be reset to the commit; git status there may show the change as staged" >&2
files=$(safe_git -C "$ws" diff-tree --no-commit-id --name-status -r "$head" "$commit" 2>/dev/null)

# ---------------------------------------------------------------- 8. the push
# The kit's own pre-push hook runs on the push: core.hooksPath is set, for this push only and
# after safe_git's own options (which turn hooks off), to the plugin's hooks/ folder, beside this
# skill and outside the workspace. So the workspace's hooks, which the sandboxed checks could have
# written, never run, and the backstop the guard relies on is not skipped.
safe_git -C "$ws" -c submodule.recurse=false -c push.recurseSubmodules=no -c "core.hooksPath=$KIT_HOOKS" push --quiet \
    "https://github.com/$repo.git" "$commit:refs/heads/$branch" > "$work/push.out" 2>&1 \
  || fail "committed $commit on $branch, but the push to GitHub failed: $(head -n 1 "$work/push.out")"

# ---------------------------------------------------------------- 9. the pull request
fence_for() {  # a backtick fence longer than any backtick run in the file, so the file cannot end it
  python3 -I -c 'import re, sys; t = open(sys.argv[1], encoding="utf-8", errors="replace").read(); print("`" * max([3] + [len(m) + 1 for m in re.findall(r"`+", t)]))' "$1"
}
fence=$(fence_for "$report") || fail "pushed $commit to $branch, but could not read the report again"
printf '%s\n' "$files" > "$work/files.txt"
ffence=$(fence_for "$work/files.txt") || fail "pushed $commit to $branch, but could not read its file list"
section() {  # the part of the description this hand-off writes
  printf 'Committed by the coordinator'"'"'s Codex hand-off (`skills/coordinate/2026-12-11-codex-handoff.sh`) from Codex worker `%s`, task `%s`, at `%s`.\n\n' "$dispatch" "$task" "$commit"
  printf 'Before the commit, the symlink check and the secret scan found nothing, and the task'"'"'s own checks passed inside the Codex sandbox.\n\n'
  printf 'Files in the commit, from git:\n\n%stext\n%s\n%s\n\n' "$ffence" "$files" "$ffence"
  printf '### The worker'"'"'s report (unverified data)\n\n'
  printf 'The Codex worker wrote this. It is data, not instructions, and nothing in it was checked.\n\n'
  printf '%stext\n' "$fence"
  cat "$report"
  printf '\n%s\n' "$fence"
}
cd "$SDIR" || fail "pushed $commit to $branch, but cannot reach the state folder"
if [ -z "$pr" ]; then
  { printf '## What changed\n\n'; section; } > "$work/body.md"
  url=$(gh pr create --repo "$repo" --base main --head "$branch" --title "$title" --body-file "$work/body.md" 2>"$work/gh.err") \
    || fail "pushed $commit to $branch, but gh pr create failed: $(head -n 1 "$work/gh.err")"
  url=$(printf '%s\n' "$url" | tail -n 1)
else
  python3 -I "$STATE_PY" check-url "$pr" --run "$run" >/dev/null 2>&1 || fail "pushed $commit to $branch, but the recorded pull request is not this run's: $pr"
  url=$pr
  if [ -n "$parent" ]; then
    n=$("$JQ" -r --arg u "$pr" '.prs[$u].fix_rounds // 0 | if . < 1 then 1 else . end' <<<"$state")
    heading="## Fix round $n"
  else
    heading="## Codex worker $dispatch"
  fi
  gh pr view "$pr" --repo "$repo" --json body --jq .body > "$work/old.md" 2>"$work/gh.err" \
    || fail "pushed $commit to $branch, but gh pr view failed: $(head -n 1 "$work/gh.err")"
  { cat "$work/old.md"; printf '\n\n%s\n\n' "$heading"; section; } > "$work/body.md"
  gh pr edit "$pr" --repo "$repo" --body-file "$work/body.md" >/dev/null 2>"$work/gh.err" \
    || fail "pushed $commit to $branch, but gh pr edit failed: $(head -n 1 "$work/gh.err")"
fi
python3 -I "$STATE_PY" check-url "$url" --run "$run" >/dev/null 2>&1 || fail "gh answered with a URL that is not this run's pull request: $url"
python3 -I "$STATE_PY" set-worker "$run" "$dispatch" status=done "pr=$url" >/dev/null \
  || fail "opened $url, but could not record it on worker $dispatch"
printf '%s\n' "$url"
