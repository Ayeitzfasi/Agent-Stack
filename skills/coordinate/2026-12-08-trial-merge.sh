#!/bin/bash
# Optional trial (G19), outside the normal round. Merge the selected head into
# the current main in a throwaway clone and run the task's checks there. Two pull requests that each
# passed review can still break main together; this finds it before main does.
#
#   skills/coordinate/2026-12-08-trial-merge.sh <run id> <pull request URL> <head sha>
#
# Everything happens in a temporary folder under the run's state folder,
# ${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/coordinator/<run id>/trial/, which is removed on every way
# out:
#   1. git clone --no-local --no-checkout from the run's repo_path (its main checkout). This only
#      reads the checkout: nothing in it changes.
#   2. In the clone, git fetch from GitHub (https://github.com/<the run's repo>.git, never a remote
#      URL from a config a worker can change): main, as origin/main, and the pull request's head
#      (refs/pull/<n>/head). GitHub's head of the pull request must be the reviewed <head sha>;
#      otherwise the head moved, and it stops.
#   3. git checkout --detach origin/main, then git merge --no-ff --no-edit <head sha>.
#   4. The task's own checks on the merged result, through run-checks.sh: the "Check it yourself"
#      commands of the spec the coordinator wrote for the task (the newest worker on the pull
#      request, its spec_file in state.json, which must be in the run's specs/ folder), with the
#      same time limits and the same minimal environment as step d.3. run-checks runs in a
#      stand-in state inside the temporary folder whose one workspace is the clone, so its results
#      go when the folder goes. All the checks together get the run's check_total_minutes, as in
#      step d.3, with no lower cap of its own: the coordinator runs this script as a background
#      job, so the Bash tool's 10 minutes do not apply (KIT-43).
#      Every command runs inside the Codex sandbox, for every pull request, a Claude or a Codex
#      worker's alike (KIT-496): run-checks --codex runs each as `<codex binary> sandbox -P
#      :workspace -C <clone> -- /bin/bash -c <command>`, with no network, writes only in the clone
#      and the temp folders, and a read-only .git, so a worker's test script cannot write to the
#      run's state folder. The binary is the one `usage.py codex-paths` gives (Orca's newest Codex
#      runtime), and CODEX_HOME is the workers' Codex home it names (decision 66). `codex sandbox`
#      calls no model and spends no Codex credits (decision 63). With no usable binary or Codex
#      home, the trial merge cannot run: exit 1 before anything is cloned, never a fall-back to
#      running the commands outside the sandbox.
#   5. When the checks fail (exit 4) or cannot run after the merge (exit 1), their log is copied
#      before the folder goes: run-checks' folder (each command, its output and results.tsv) and
#      run-checks' own output, to <run's state folder>/checks/trial-<pull request number>-<UTC
#      time>.<random>/, mode 700, and the script prints that path (G99). The clone is still removed.
#
# Every git command goes through safe_git (2026-12-06-workspace.sh): no hooks (core.hooksPath is
# /dev/null), no file monitor, no signature display, and a refusal when the repo's config names a
# program git could run (G98). The main checkout is checked the same way before the clone reads it.
# It never pushes, never fetches into the main checkout and changes no git config.
#
# Prints what it did, then one line: "trial merge: clean, checks passed", "trial merge: conflict"
# with the conflicting files, one per line, or "trial merge: checks failed" with run-checks' lines.
# When the checks failed or could not run, a line "the checks' log is kept in <folder>" comes first.
# Exit 0: the head merges cleanly into main and every check that ran passed; when run-checks left
# commands that need a Claude sign-in unrun (its exit 5, TRIALEVAL: the sandbox has none, so
# `claude plugin eval` could only exit 2), a line "left to the review (needs a Claude sign-in): ..."
# names them just before "trial merge: clean, checks passed". 3: the merge conflicts.
# 4: the merge is clean but a check failed or timed out. 1: it could not run (no state, no spec,
# no usable Codex binary or Codex home, GitHub could not be read, the reviewed head is not on the
# pull request any more, a check could not run). 2: wrong arguments.

JQ=$(command -v jq || echo /usr/bin/jq)
HERE=$(cd "$(dirname "$0")" && pwd -P)
STATE_PY="$HERE/2026-12-06-round-state.py"
CHECKS="$HERE/2026-12-06-run-checks.sh"

run=${1-}; pr=${2-}; sha=${3-}
if [ -z "$run" ] || [ -z "$pr" ] || [ -z "$sha" ] || [ "$#" -ne 3 ]; then
  echo "usage: $0 <run id> <pull request URL> <head sha>" >&2
  exit 2
fi
fail() { echo "trial-merge: $*" >&2; exit 1; }
case "$run" in *[!A-Za-z0-9_.-]*) fail "not a run id: $run" ;; esac
printf '%s' "$sha" | LC_ALL=C grep -Eqx '[0-9a-f]{40}' || fail "not a full 40-character commit sha: $sha"
# shellcheck source=2026-12-06-workspace.sh
. "$HERE/2026-12-06-workspace.sh" || fail "cannot read $HERE/2026-12-06-workspace.sh"

BASE=${ZEROE_AGENTIC_DIR:-$HOME/.zeroe-agentic}
SDIR="$BASE/coordinator/$run"
[ -f "$SDIR/state.json" ] || fail "no coordinator state for $run at $SDIR"
state=$(cat "$SDIR/state.json") || fail "cannot read $SDIR/state.json"
python3 -I "$STATE_PY" check-url "$pr" --run "$run" >/dev/null 2>&1 || fail "not a pull request of this run's repo: $pr"
number=${pr##*/pull/}

repo=$("$JQ" -r '.repo // empty' <<<"$state")
printf '%s' "$repo" | LC_ALL=C grep -Eqx '[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+' || fail "the run's repo is not owner/name: $repo"
repo_path=$("$JQ" -r '.repo_path // empty' <<<"$state")
[ -n "$repo_path" ] && [ -d "$repo_path" ] || fail "the run's main checkout is not there: ${repo_path:-none recorded}"

# The task: the newest worker on the pull request, and the spec the coordinator wrote for it.
rec=$("$JQ" -c --arg u "$pr" '. as $s | [($s.prs[$u].dispatches // [])[] | $s.workers[.] | select(. != null)] | last // empty' <<<"$state")
[ -n "$rec" ] || fail "no worker recorded for $pr"
task=$("$JQ" -r '.task_id // empty' <<<"$rec")
spec=$("$JQ" -r '.spec_file // empty' <<<"$rec")
case "$task" in ''|*[!A-Za-z0-9_.-]*) fail "the worker on $pr has no plain task id" ;; esac
why=$(spec_in_run "$spec" "$SDIR" "$task" 2>&1) || fail "$why"

why=$(repo_config_runs_nothing "$repo_path" 2>&1) || fail "$why"

# The Codex sandbox the checks run in (KIT-496): Orca's Codex binary and the workers' Codex home,
# read before anything is cloned. Without them nothing runs, here or anywhere else.
paths=$(python3 -I "$HERE/2026-12-08-usage.py" codex-paths 2>/dev/null) || fail "cannot read the Codex paths (usage.py codex-paths), so the checks cannot run in the Codex sandbox"
codex=$("$JQ" -r '.binary // empty' <<<"$paths")
codex_home=$("$JQ" -r '.home // empty' <<<"$paths")
case "$codex" in
  /*) [ -f "$codex" ] && [ -x "$codex" ] || fail "no usable Codex binary at $codex: the trial merge runs its checks only inside the Codex sandbox, so it cannot run" ;;
  *) fail "no usable Codex binary (usage.py codex-paths found none${codex:+, or not an absolute path: $codex}): the trial merge runs its checks only inside the Codex sandbox, so it cannot run" ;;
esac
[ -n "$codex_home" ] && [ -d "$codex_home" ] && [ ! -L "$codex_home" ] \
  || fail "the workers' Codex home ${codex_home:-none} is not a folder: the trial merge runs its checks only inside the Codex sandbox, so it cannot run (docs/2026-12-08-codex-control.md, \"How the coordinator installs it\")"

mkdir -p -m 700 "$SDIR/trial" || fail "cannot make $SDIR/trial"
tmp=$(mktemp -d "$SDIR/trial/$(date -u +%Y%m%dT%H%M%SZ).XXXXXX") || fail "cannot make a trial folder"
cleanup() { [ -n "$tmp" ] && [ -d "$tmp" ] && rm -rf -- "$tmp"; }
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
clone="$tmp/clone"

echo "trial merge of $pr at $sha"
safe_git clone --quiet --no-local --no-checkout -- "$repo_path" "$clone" >/dev/null 2>&1 \
  || fail "could not clone the main checkout $repo_path"
safe_git -C "$clone" fetch --quiet --no-tags "https://github.com/$repo.git" \
    "+refs/heads/main:refs/remotes/origin/main" "+refs/pull/$number/head:refs/trial/head" >/dev/null 2>&1 \
  || fail "could not fetch main and pull request #$number from GitHub"
main=$(safe_git -C "$clone" rev-parse --verify --quiet "refs/remotes/origin/main^{commit}") || fail "no origin/main after the fetch"
prhead=$(safe_git -C "$clone" rev-parse --verify --quiet "refs/trial/head^{commit}") || fail "no head for pull request #$number after the fetch"
[ "$prhead" = "$sha" ] || fail "pull request #$number is at ${prhead:0:12} on GitHub, not the reviewed $sha (the head moved)"
echo "main is at $main"

safe_git -C "$clone" checkout --quiet --detach "$main" >/dev/null 2>&1 || fail "could not check out main in the clone"
if ! safe_git -C "$clone" -c user.name="Trial merge" -c user.email=trial-merge@example.invalid -c commit.gpgsign=false \
     merge --no-ff --no-edit "$sha" >"$tmp/merge.out" 2>&1; then
  files=$(safe_git -C "$clone" diff --name-only --diff-filter=U 2>/dev/null)
  [ -n "$files" ] || { sed 's/^/  /' "$tmp/merge.out" >&2; fail "git merge failed without a conflict"; }
  echo "trial merge: conflict"
  printf '%s\n' "$files"
  exit 3
fi
echo "merged cleanly at $(safe_git -C "$clone" rev-parse HEAD)"

# A stand-in state for run-checks: one worker, whose workspace is the clone, with a copy of the spec.
# The run's repo and the reviewed head (ci_head) let run-checks read CI's result for a command
# marked "# needs network", which it does not run in the sandbox (KIT-540).
TS="$tmp/state/coordinator/$run"
mkdir -p -m 700 "$TS/specs" || fail "cannot make the stand-in state"
cp "$spec" "$TS/specs/$(basename "$spec")" || fail "cannot copy the spec"
"$JQ" --arg root "$tmp" --arg ws "$clone" --arg t "$task" --arg sp "$TS/specs/$(basename "$spec")" --arg repo "$repo" --arg head "$sha" '
  {repo: $repo,
   settings: {workspaces_root: $root,
              check_timeout_minutes: (.settings.check_timeout_minutes // 15),
              check_total_minutes: (.settings.check_total_minutes // 30)},
   workers: {trial: {task_id: $t, spec_file: $sp, worktree: $ws, started_at: "trial", ci_head: $head}}}' \
  <<<"$state" > "$TS/state.json" || fail "cannot write the stand-in state"

# Inside the Codex sandbox only. The Codex home is given by path, since the stand-in state folder
# has none of its own.
ZEROE_AGENTIC_DIR="$tmp/state" "$CHECKS" --codex "$codex" --codex-home "$codex_home" "$run" "$task" \
  > "$tmp/checks.out" 2> "$tmp/checks.err"; rc=$?
results=$(tail -n +2 "$tmp/checks.out")   # the first line is run-checks' folder, removed with $tmp

keep_log() {  # a failed or not-run check's log outlives the clone (G99): copy it, print where
  local dest outdir ok=1
  if mkdir -p -m 700 "$SDIR/checks" \
     && dest=$(mktemp -d "$SDIR/checks/trial-$number-$(date -u +%Y%m%dT%H%M%SZ).XXXXXX") \
     && chmod 700 "$dest"; then
    outdir=$(head -n 1 "$tmp/checks.out")
    # Only run-checks' own folder in the stand-in state, never a path from anywhere else.
    case "$outdir" in
      "$TS/checks/$task/"*) if [ -d "$outdir" ]; then cp -R "$outdir/." "$dest/" || ok=0; fi ;;
    esac
    cp "$tmp/checks.out" "$dest/run-checks.out" || ok=0
    cp "$tmp/checks.err" "$dest/run-checks.err" || ok=0
    chmod -R go-rwx "$dest" 2>/dev/null
  else
    ok=0
  fi
  if [ "$ok" = 1 ]; then
    echo "the checks' log is kept in $dest"
  else
    echo "trial-merge: could not keep the checks' log${dest:+ in full (what was copied is in $dest)}" >&2
  fi
}
case "$rc" in
  0) printf '%s\n' "$results"; echo "trial merge: clean, checks passed"; exit 0 ;;
  5) printf '%s\n' "$results"
     # Only the commands run-checks did not run for want of a sign-in; every other one passed.
     echo "left to the review (needs a Claude sign-in): $(printf '%s\n' "$results" | LC_ALL=C sed -n 's/^NOT RUN (needs a Claude sign-in[^)]*) [0-9]*: //p' | LC_ALL=C paste -s -d ';' - | LC_ALL=C sed 's/;/; /g')"
     echo "trial merge: clean, checks passed"; exit 0 ;;
  3) printf '%s\n' "$results"; keep_log; echo "trial merge: checks failed"; exit 4 ;;
  *) printf '%s\n' "$results"; keep_log; sed 's/^/  /' "$tmp/checks.err" >&2; fail "the checks could not run on the merged result (run-checks exit $rc)" ;;
esac
