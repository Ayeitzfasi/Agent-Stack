#!/bin/bash
# Find out whether a task's own checks passed, for the coordinator, and keep the evidence.
#
#   skills/coordinate/2026-12-06-run-checks.sh <run id> <task id>
#
# A Claude worker's task (KIT-482): it runs none of the worker's code on the Mac. Run there, a
# worker's test script ran as this user, with write access to the coordinator's state folder, so it
# could plant a passing review folder (PR #38 review, security N1). Instead it reads CI's results for
# the workspace's head commit from GitHub, once, without polling:
#
#   gh api --paginate repos/<the run's repo>/commits/<head sha>/check-runs
#
# The check-runs API, not gh pr checks: it is keyed by the very commit recorded in head.txt, so the
# evidence cannot describe another commit, and it tells skipped and cancelled apart. It does not
# see legacy commit statuses; the kit's CI is GitHub Actions, which reports check runs. Waiting for
# CI is the coordinator's job (coordinate SKILL.md step 3 parks a PENDING pull request, and the
# precheck wakes a round once GitHub's checks settle).
#
# Where the task's commands come from: only the task's spec file in the run's specs/ folder (the
# worker's spec_file in state.json, which must sit there). round-state.py ready writes it from the
# queue file. A queue file is the coordinator's own, or the PRD task block from coordinate step g, or
# a task file round-state.py queue-task copied from the project repo's main, at the commit GitHub
# names (docs/tasks/<stem>/), which a reviewed pull request merged. Never the working tree, never a
# worker's message and never the pull request. A fix round's task uses the first task's spec.
#
# Which commands: every line "Check it yourself: <command>" in the spec. When that line has
# nothing after the colon, each non-empty line of the next ``` block is one command. A spec with
# none is refused (nothing was checked). On a Claude worker's task they are only listed in the
# summary, under a line saying they ran in the worker's session and in CI, not on the Mac, so the
# reviewers see what the task asked to be checked. They are never run.
#
# The workspace (worktree in state.json) is checked first, since it gives the head commit that is
# read: a workspace outside settings.workspaces_root (default ~/orca/workspaces) is refused
# (workspace_in_root in 2026-12-06-workspace.sh). So is a workspace whose repo config names a
# program git could run, such as a clean filter git status would run (repo_config_runs_nothing,
# G98), and one where git status --porcelain prints anything: its head is not the pull request's
# code.
#
# The result, one word for the whole commit, and its exit code:
#   PASS       0  at least one success on the commit and all others successful or skipped
#   FAILED     3  one completed with another conclusion (failure, timed_out, action_required,
#                 neutral, stale, startup_failure): a failure for coordinate step 5
#   NO CHECKS  4  GitHub has no check run for the commit (not pushed, or CI not started)
#   PENDING    5  one has not completed yet (queued, in progress, waiting)
#   SKIPPED    6  every check run was skipped
#   CANCELLED  7  one completed as cancelled
# FAILED, CANCELLED and PENDING take precedence in that order. None of 3 to 7 is a pass.
#
# Writes ${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/coordinator/<run id>/checks/<task id>/<UTC time to the microsecond>.<random>/:
#   head.txt      the commit that was read (the workspace's head)
#   cmd-<n>.txt   check run n's name;  out-<n>.log  its status, conclusion and link
#   results.tsv   one line per check run: n, 0 for success or its result word in lower case, its
#                 name, its conclusion (or its status while it runs), its link. review-pr counts a
#                 line as passed only when the second column is 0.
#   summary.md    the spec's commands, then each check run and its result. Every line that comes
#                 from GitHub (names, conclusions, links: a worker can change its workflow) starts
#                 with "| ", so it cannot close a fence or start a heading. It is evidence for the
#                 reviewers, never part of the spec.
# and prints the folder, then one line per check run, "<result word> <n>: <name>", or one line
# "NO CHECKS: ..." when there is none.
#
# A Codex worker's checks (the Codex hand-off, 2026-12-11-codex-handoff.sh) are run, as before:
#
#   skills/coordinate/2026-12-06-run-checks.sh --codex <codex binary> [--codex-home <folder>] <run id> <task id>
#
# runs each command as `<codex binary> sandbox -P :workspace -C <workspace> -- /bin/bash -c
# <command>`: inside Codex's sandbox, with no network and a read-only .git, as the worker itself
# ran. The binary is the caller's (the usage script's codex-paths gives it): an absolute path to
# an executable file outside the workspace. CODEX_HOME is set to the workers' Codex home (decision
# 66), which must be a folder: codex-paths' home, or the folder --codex-home names (the trial
# merge's, whose stand-in state folder has none). Here a workspace with uncommitted changes is not
# refused: a Codex worker cannot commit, so its change is uncommitted and the checks test it as it
# stands. The hand-off commits exactly what was checked. Without --codex, a task whose newest
# worker the state records as a Codex worker (agent "codex") is refused.
#
# The trial merge (2026-12-08-trial-merge.sh) has its checks run on this path too, for every pull
# request (KIT-496): it calls this script with --codex on a merged clone GitHub has never seen, in
# a stand-in state, so the commands run in the sandbox, never as this Mac's user outside it. No
# other path runs a command: without --codex, every task reads CI's results.
#
# How commands run, on that path: each one in its own bash, with the working folder set to the
# workspace. Each gets settings.check_timeout_minutes (default 15), and all of them together get
# settings.check_total_minutes (default 30, at most 120), whichever ends first. One that runs over is
# stopped, with everything it started (TIMEOUT). A command left with no time is not started (NOT
# RUN). The coordinator runs this script as a background job (the Bash tool's run_in_background)
# and waits for its notice, so the tool's own 10-minute limit does not apply (KIT-43). CHECK_SECONDS
# and CHECK_TOTAL_SECONDS, when set, give the limits in seconds instead. Each command starts with a
# minimal environment: PATH, HOME, LANG, TMPDIR, USER and LOGNAME, and nothing else, so a test that
# prints its environment cannot leak a token. USER and LOGNAME are the name of the account the
# checks run as, read from the system (G99). HOME is a stand-in (KIT-TRIAL-HOME): a fresh, empty
# folder, mode 700, in TMPDIR (or /tmp when TMPDIR is not a folder), made for that one command
# and removed when it ends, so a check that writes to its home folder (the guard test does)
# writes there, inside what the sandbox lets it write, and never to the real home. On a Mac
# TMPDIR is outside /tmp, as the guard test needs. If it cannot be made, the command is NOT RUN.
# Every other limit of the sandbox stays. There the folder holds cmd-<n>.txt (the command),
# out-<n>.log (its whole output), results.tsv (n, exit code, seconds) and summary.md (each command,
# its result and the last 20 lines of its output, each starting with "| "), and it prints one line
# per command: PASS, FAIL (exit n), TIMEOUT or NOT RUN. Exit 0: every command passed. 3: at least
# one failed or timed out, and every one ran. 1 when one could not run (exit 126 or 127, not
# started, or no time left). 5: every command that ran passed, and the only ones not run need a
# Claude sign-in (below): never a pass, and never a failure of the change.
#
# A Claude sign-in, on that path (TRIALEVAL): a command whose first word is `claude` (an eval run,
# `claude plugin eval ...`) is not run, since the sandbox's HOME is fresh and empty, so it has no
# sign-in and the command could only exit 2 ("Not logged in"). It shows as "NOT RUN (needs a
# Claude sign-in, which the sandbox does not have; the review runs eval cases signed in)", notrun
# in results.tsv, and the run exits 5 unless another command failed (3) or could not run (1). It
# never reads COVERED BY REVIEW: run-checks cannot tell whether the review runs that command's
# cases, so it names the command and leaves it to the review and to the coordinator.
#
# Network, on that path (KIT-540): the sandbox has none, not even localhost. Every command gets
# ZEROE_CHECK_SANDBOX=1, so a test can skip a case only the sandbox forbids (the template test's
# sample app). A command whose line ends in "# needs network" is not run at all. The same reader
# checks CI once for ci_head in the worker record (the trial merge's reviewed pull request head).
# Only PASS as defined above counts as COVERED BY CI (0 in results.tsv). Otherwise, including
# unreadable CI or no ci_head, the command is NOT RUN and the run exits 1. Without
# --codex neither the marker nor a `claude` command changes anything: every command is only listed.
#
# Exit 1 on every path: the checks could not run or could not be read (no state, no spec, no
# command in it, a workspace outside the root, a repo config that names a program, a workspace with
# changes that are not committed (without --codex), no owner/name repo in the state, GitHub could
# not be read, a Codex binary or Codex home that is not usable). The pull request is not merged and
# gets a needs-you failure item, not a fix round. 2: wrong arguments.

JQ=$(command -v jq || echo /usr/bin/jq)
HERE=$(cd "$(dirname "$0")" && pwd -P)
# shellcheck source=2026-12-06-workspace.sh
. "$HERE/2026-12-06-workspace.sh" || { echo "run-checks: cannot read $HERE/2026-12-06-workspace.sh" >&2; exit 1; }

usage() { echo "usage: $0 [--codex <codex binary> [--codex-home <folder>]] <run id> <task id>" >&2; exit 2; }
codex=""; codex_home_arg=""
if [ "${1-}" = --codex ]; then
  codex=${2-}
  [ -n "$codex" ] || usage
  shift 2
  if [ "${1-}" = --codex-home ]; then
    codex_home_arg=${2-}
    [ -n "$codex_home_arg" ] || usage
    shift 2
  fi
fi
run=${1-}; task=${2-}
if [ -z "$run" ] || [ -z "$task" ] || [ $# -gt 2 ]; then
  usage
fi
fail() { echo "run-checks: $*" >&2; exit 1; }

# CI's check runs for one commit, the one reader of them (a Claude worker's task, and a command
# marked "# needs network" in the sandbox). One line per check run: name, status, conclusion, link,
# with control characters made spaces and the name cut at 100 characters (a worker can name a job
# in its workflow). Fields are joined by the unit separator (0x1f), which the clean-up has just
# removed from them: a tab would let read fold an empty conclusion into the next field. gh has a
# two-minute limit, so a hung network cannot hold a round. On failure it prints one line saying
# why and exits 1.
ci_read() {  # <owner/name> <commit sha>
  local expr='.check_runs[] | [((.name // "") | tostring | .[0:100]), ((.status // "") | tostring), ((.conclusion // "") | tostring), ((.html_url // "") | tostring)] | map(explode | map(if . < 32 or . == 127 then 32 else . end) | implode) | join("\u001f")'
  python3 -I -c '
import subprocess, sys
try:
    p = subprocess.run(sys.argv[1:], stdin=subprocess.DEVNULL, capture_output=True, timeout=120)
except (OSError, subprocess.TimeoutExpired) as e:
    print("gh did not answer: %s" % e); sys.exit(1)
if p.returncode != 0:
    err = p.stderr.decode("utf-8", "replace").strip().splitlines()
    print("gh exit %d: %s" % (p.returncode, err[-1] if err else "no message")); sys.exit(1)
sys.stdout.write(p.stdout.decode("utf-8", "replace"))
' gh api --paginate "repos/$1/commits/$2/check-runs?per_page=100" --jq "$expr"
}
ci_word() {  # <status> <conclusion> -> PASS, PENDING, SKIPPED, CANCELLED or FAILED for one check run
  if [ "$1" != completed ]; then echo PENDING; return; fi
  case "$2" in
    success) echo PASS ;;
    skipped) echo SKIPPED ;;
    cancelled) echo CANCELLED ;;
    *) echo FAILED ;;
  esac
}
ci_result() {  # ci_read's lines on stdin -> the word for the whole commit
  # A skip never masks a blocker and cannot establish success on its own.
  local name status conclusion url w seen=" "
  while IFS=$'\037' read -r name status conclusion url; do
    [ -n "$name$status$conclusion$url" ] || continue
    seen="$seen$(ci_word "$status" "$conclusion") "
  done
  for w in FAILED CANCELLED PENDING PASS SKIPPED; do
    case "$seen" in *" $w "*) echo "$w"; return ;; esac
  done
  echo "NO CHECKS"
}
# A command that needs the network (KIT-540): its line ends in "# needs network".
NET_RE='[[:space:]]#[[:space:]]*needs network[[:space:]]*$'
needs_network() { [[ $1 =~ $NET_RE ]]; }
# A command that needs a Claude sign-in (TRIALEVAL): its first word is claude.
SIGNIN_RE='^[[:space:]]*claude([[:space:]]|$)'
needs_signin() { [[ $1 =~ $SIGNIN_RE ]]; }

case "$run" in *[!A-Za-z0-9_.-]*) fail "not a run id: $run" ;; esac
case "$task" in *[!A-Za-z0-9_.-]*) fail "not a task id: $task" ;; esac

BASE=${ZEROE_AGENTIC_DIR:-$HOME/.zeroe-agentic}
SDIR="$BASE/coordinator/$run"
[ -f "$SDIR/state.json" ] || fail "no coordinator state for $run at $SDIR"
state=$(cat "$SDIR/state.json") || fail "cannot read $SDIR/state.json"

# The newest worker the state records for this task.
entry=$("$JQ" -c --arg t "$task" '[.workers | to_entries[] | select(.value.task_id == $t)] | sort_by(.value.started_at // "") | last // empty' <<<"$state")
[ -n "$entry" ] || fail "no worker for task $task in the state of $run"
rec=$("$JQ" -c '.value' <<<"$entry")
spec=$("$JQ" -r '.spec_file // empty' <<<"$rec")
ws=$("$JQ" -r '.worktree // empty' <<<"$rec")
# A Codex worker's code runs only inside the sandbox (decision 53 part 4): never without --codex.
if [ -z "$codex" ] && [ "$("$JQ" -r '.agent // "claude"' <<<"$rec")" = codex ]; then
  fail "task $task is a Codex worker's: its checks run only with --codex, inside the Codex sandbox"
fi

# Which path: the Codex sandbox (a Codex worker's task, and the trial merge), or CI's results
# (every other task). Nothing runs a command outside the sandbox (KIT-496).
mode=ci
[ -n "$codex" ] && mode=codex

why=$(spec_in_run "$spec" "$SDIR" "$task" 2>&1) || fail "$why"

why=$(workspace_in_root "$state" "$ws" 2>&1 >/dev/null) || fail "task $task: $why"

# A repo config that names a program git could run (a clean filter git status would run, G98).
why=$(repo_config_runs_nothing "$ws" 2>&1) || fail "task $task: $why"
changes=$(safe_git -C "$ws" status --porcelain --ignore-submodules=all 2>/dev/null) || fail "git status failed in the workspace of task $task"
codex_home=""
if [ -n "$codex" ]; then
  # The binary: absolute, an executable file, and not the worker's own (outside the workspace).
  case "$codex" in /*) ;; *) fail "the Codex binary must be an absolute path: $codex" ;; esac
  [ -f "$codex" ] && [ -x "$codex" ] || fail "no executable Codex binary at $codex"
  real_codex=$(cd "$(dirname "$codex")" && pwd -P)/$(basename "$codex")
  real_ws=$(cd "$ws" && pwd -P) || fail "cannot read the workspace of task $task"
  case "$real_codex/" in "$real_ws"/*) fail "the Codex binary $codex is inside the workspace, so it is the worker's, not Orca's" ;; esac
  if [ -n "$codex_home_arg" ]; then
    case "$codex_home_arg" in /*) codex_home=$codex_home_arg ;; *) fail "the Codex home must be an absolute path: $codex_home_arg" ;; esac
  else
    codex_home=$(python3 -I "$HERE/2026-12-08-usage.py" codex-paths | "$JQ" -r '.home // empty') || fail "cannot read the workers' Codex home"
  fi
  [ -n "$codex_home" ] && [ -d "$codex_home" ] && [ ! -L "$codex_home" ] \
    || fail "the workers' Codex home $codex_home is not a folder: install it first (docs/2026-12-08-codex-control.md, \"How the coordinator installs it\")"
else
  # Changes that are not committed are not in the pull request, so the head would not be its code.
  [ -z "$changes" ] || fail "the workspace of task $task has changes that are not committed (git status --porcelain is not empty), so the checks would not test the pull request's code"
fi

# The time limits are used only where commands run, but a bad setting is refused on every path, so a
# typo shows at the first task, not at the first trial merge.
mins=$("$JQ" -r '.settings.check_timeout_minutes // 15' <<<"$state")
case "$mins" in ''|*[!0-9]*) fail "settings.check_timeout_minutes is not a whole number" ;; esac
[ "$mins" -ge 1 ] || fail "settings.check_timeout_minutes must be at least 1"
total=$("$JQ" -r '.settings.check_total_minutes // 30' <<<"$state")
case "$total" in ''|*[!0-9]*) fail "settings.check_total_minutes is not a whole number" ;; esac
[ "$total" -ge 1 ] && [ "$total" -le 120 ] || fail "settings.check_total_minutes must be 1 to 120, so a typo cannot hold a round for hours"
per_cmd=${CHECK_SECONDS:-$((mins * 60))}
budget=${CHECK_TOTAL_SECONDS:-$((total * 60))}

# The commands, one per line, from the spec only.
cmds=$(awk '
  /^```/ { if (want) { inblock = !inblock; if (!inblock) want = 0; next } }
  inblock { if ($0 ~ /[^[:space:]]/) print; next }
  {
    line = $0; sub(/^[[:space:]>*-]*/, "", line)
    if (line ~ /^\**Check it yourself:?\**:?/) {
      sub(/^\**Check it yourself:?\**:?[[:space:]]*/, "", line)
      if (line ~ /[^[:space:]]/) print line; else want = 1
    }
  }' "$spec" | sed -e 's/^[[:space:]]*`//' -e 's/`[[:space:]]*$//' -e 's/^[[:space:]]*\$ //')
[ -n "$cmds" ] || fail "the spec of task $task has no 'Check it yourself' command, so nothing was checked"

# CI's check runs for the head commit, read before any folder is made: a read that fails leaves
# nothing behind.
if [ "$mode" = ci ]; then
  repo=$("$JQ" -r '.repo // empty' <<<"$state")
  printf '%s' "$repo" | LC_ALL=C grep -Eqx '[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+' || fail "the run's repo is not owner/name: ${repo:-none recorded}"
  head_sha=$(safe_git -C "$ws" rev-parse --verify --quiet 'HEAD^{commit}' 2>/dev/null) || fail "cannot read the head commit of the workspace of task $task"
  printf '%s' "$head_sha" | LC_ALL=C grep -Eqx '[0-9a-f]{40}' || fail "the head of the workspace of task $task is not a full commit sha: $head_sha"
  ci=$(ci_read "$repo" "$head_sha") || fail "could not read CI's results for $head_sha from GitHub ($ci)"
fi

# In the sandbox, a command marked "# needs network" is not run (KIT-540): the sandbox has no
# network, not even localhost. It counts as passed only when GitHub's check runs passed for the
# commit the caller names in the worker record (ci_head: the trial merge's reviewed pull request
# head), read once with the same reader. Never the workspace's own HEAD: the trial merge's is a
# merge commit GitHub never saw, and a Codex worker's change is uncommitted, so its HEAD is an
# older commit whose CI says nothing about the change. net_why is empty only when CI passed.
net_word=""; net_why=""; net_head=""
if [ "$mode" = codex ]; then
  has_net=0
  while IFS= read -r c; do needs_network "$c" && has_net=1; done <<<"$cmds"
  if [ "$has_net" = 1 ]; then
    net_repo=$("$JQ" -r '.repo // empty' <<<"$state")
    net_head=$("$JQ" -r '.ci_head // empty' <<<"$rec")
    if ! printf '%s' "$net_repo" | LC_ALL=C grep -Eqx '[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+'; then
      net_why="the run's repo is not owner/name (${net_repo:-none recorded}), so CI's check runs cannot be read"
    elif ! printf '%s' "$net_head" | LC_ALL=C grep -Eqx '[0-9a-f]{40}'; then
      net_why="no commit GitHub has seen is named for these checks (a Codex worker's change is not on GitHub yet), so CI's check runs cannot be read"; net_head=""
    elif ! safe_git -C "$ws" merge-base --is-ancestor "$net_head" HEAD >/dev/null 2>&1; then
      net_why="the commit named for CI, $net_head, is not in the workspace's history"
    elif ! net_ci=$(ci_read "$net_repo" "$net_head"); then
      net_why="could not read CI's results for $net_head from GitHub ($net_ci)"
    else
      net_word=$(ci_result <<<"$net_ci")
      [ "$net_word" = PASS ] || net_why="CI's result for $net_head is $net_word"
    fi
  fi
fi

mkdir -p -m 700 "$SDIR/checks/$task" || fail "cannot make $SDIR/checks/$task"
# The review takes the run whose folder name sorts last as the newest, so the time goes down to the
# microsecond: two runs in one second must not be ordered by their random part. date has no
# portable way to print less than a second, so python3 gives it.
stamp=$(python3 -I -c 'import datetime; print(datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ"))') \
  || fail "cannot read the time"
out=$(mktemp -d "$SDIR/checks/$task/$stamp.XXXXXX") || fail "cannot make a checks folder"

# ---------------------------------------------------------------- a Claude worker's task: CI's results
if [ "$mode" = ci ]; then
  printf '%s\n' "$head_sha" > "$out/head.txt"
  {
    printf '# Results of the task'"'"'s own checks\n\n'
    printf 'Read by the coordinator from GitHub, not run on the Mac: CI'"'"'s check runs for commit %s of %s. None of the worker'"'"'s code ran on the Mac for this.\n\n' "$head_sha" "$repo"
    printf '## The spec'"'"'s "Check it yourself" commands\n\n'
    printf 'They ran in the worker'"'"'s session and in CI, not on the Mac. They are listed so the reviewers see what the task asked to be checked:\n\n'
    while IFS= read -r c; do [ -n "$c" ] && printf -- '- `%s`\n' "$c"; done <<<"$cmds"
  } > "$out/summary.md"
  : > "$out/results.tsv"
  echo "$out"
  n=0
  while IFS=$'\037' read -r name status conclusion url; do
    [ -n "$name$status$conclusion$url" ] || continue
    n=$((n + 1))
    case "$url" in
      https://github.com/*) printf '%s' "$url" | LC_ALL=C grep -Eqx 'https://github\.com/[A-Za-z0-9_./?=&#%-]+' || url="" ;;
      *) url="" ;;
    esac
    word=$(ci_word "$status" "$conclusion")
    if [ "$status" != completed ]; then shown=${status:-unknown}; else shown=${conclusion:-none}; fi
    code=0; [ "$word" = PASS ] || code=$(printf '%s' "$word" | tr 'A-Z' 'a-z')
    printf '%s\n' "$name" > "$out/cmd-$n.txt"
    printf 'name: %s\nstatus: %s\nconclusion: %s\nlink: %s\n' "$name" "${status:-unknown}" "${conclusion:-none}" "${url:-none}" > "$out/out-$n.log"
    printf '%s\t%s\t%s\t%s\t%s\n' "$n" "$code" "$name" "$shown" "${url:-none}" >> "$out/results.tsv"
    printf '%s %s: %s\n' "$word" "$n" "$name"
    {
      printf '\n## Check %s: %s\n\nCI'"'"'s check run, as GitHub gives it; each line starts with "| ":\n\n' "$n" "$word"
      LC_ALL=C sed 's/^/| /' "$out/out-$n.log"
    } >> "$out/summary.md"
  done <<<"$ci"
  word=$(ci_result <<<"$ci")
  case "$word" in
    "NO CHECKS")
      printf '\n## No check runs\n\nGitHub has no check run for this commit yet, so nothing passed.\n' >> "$out/summary.md"
      rc=4
      echo "NO CHECKS: GitHub has no check run for $head_sha yet" ;;
    FAILED) rc=3 ;;
    CANCELLED) rc=7 ;;
    SKIPPED) rc=6 ;;
    PENDING) rc=5 ;;
    *) rc=0 ;;
  esac
  printf '\nResult for the commit: %s.\n' "$word" >> "$out/summary.md"
  chmod -R go-rwx "$out" 2>/dev/null
  [ "$rc" = 0 ] || echo "run-checks: CI's result for $head_sha is $word (exit $rc), so it is not a pass" >&2
  exit "$rc"
fi

# ---------------------------------------------------------------- the Codex sandbox (a Codex worker, the trial merge): run them
# Only ever inside the sandbox: no path reaches here without --codex (KIT-496).
[ -n "$codex" ] || fail "no command runs outside the Codex sandbox (KIT-496)"
safe_git -C "$ws" rev-parse HEAD > "$out/head.txt" 2>/dev/null || echo unknown > "$out/head.txt"

run_one() {  # command workspace seconds logfile [codex binary codex home] -> its exit code
  # <logfile>.timeout when it ran over; <logfile>.notrun when it could not be started.
  python3 -I -c '
import atexit, os, pwd, shutil, signal, subprocess, sys, tempfile
cmd, cwd, t, log = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
codex, codex_home = (sys.argv[5], sys.argv[6]) if len(sys.argv) > 6 else (None, None)
env = {k: os.environ[k] for k in ("PATH", "HOME", "LANG", "TMPDIR") if k in os.environ}
argv = ["/bin/bash", "-c", cmd]

def remove_home(top):
    # The stand-in home is a folder this script made, so it goes whatever the check left in it:
    # folders it made unreadable or unwritable are opened first, and a link is removed, never
    # followed, so nothing outside the stand-in is changed. This runs outside the sandbox, so a
    # check that swapped the stand-in itself for a link (to the real home, say) has only the
    # link removed, and nothing it points to is opened or walked.
    try:
        if os.path.islink(top) or not os.path.isdir(top):
            os.unlink(top)
            return
    except OSError:
        return
    try:
        os.chmod(top, 0o700)
        for here, dirs, files in os.walk(top):
            for d in dirs:
                p = os.path.join(here, d)
                if not os.path.islink(p):
                    os.chmod(p, 0o700)
    except OSError:
        pass
    shutil.rmtree(top, ignore_errors=True)

if codex:
    # Inside the Codex sandbox, as the worker ran: no network, writes only in the workspace and
    # the temp folders, .git read-only. CODEX_HOME is the workers own Codex home (decision 66).
    # HOME is a fresh, empty stand-in folder in the temp folder the command is given (TMPDIR, or
    # /tmp when there is none), which the sandbox lets it write, made for this command only and
    # removed when it ends (KIT-TRIAL-HOME): a check that writes to its home folder, as the guard
    # test does, writes there and never to the real home, which the sandbox does not let it
    # write. TMPDIR first: on a Mac it is a folder outside /tmp, and the guard test needs a home
    # outside /tmp, where the trial exception does not reach. If the stand-in cannot be made the
    # command is not run.
    env["CODEX_HOME"] = codex_home
    # So a test can tell it runs in the sandbox, and skip only what the sandbox forbids (KIT-540).
    env["ZEROE_CHECK_SANDBOX"] = "1"
    base = env.get("TMPDIR", "")
    if not (os.path.isabs(base) and os.path.isdir(base)):
        base = "/tmp"
    try:
        stand_in = tempfile.mkdtemp(prefix="zeroe-check-home.", dir=base)
    except OSError as e:
        with open(log, "wb") as fh:
            fh.write(("could not make a stand-in home folder in %s: %s\n" % (base, e)).encode())
        open(log + ".notrun", "w").close()
        sys.exit(1)
    # Removed on every way out of this script, sys.exit included, before run-checks reads the
    # result. Only a kill of this script itself would leave it, empty or not, in the temp folder.
    atexit.register(remove_home, stand_in)
    env["HOME"] = stand_in
    argv = [codex, "sandbox", "-P", ":workspace", "-C", cwd, "--"] + argv
# USER and LOGNAME: the name of the account the checks run as, read from the system, never
# copied from the environment (G99).
try:
    env["USER"] = env["LOGNAME"] = pwd.getpwuid(os.getuid()).pw_name
except KeyError:
    pass
with open(log, "wb") as fh:
    try:
        p = subprocess.Popen(argv, cwd=cwd, env=env, stdin=subprocess.DEVNULL,
                             stdout=fh, stderr=subprocess.STDOUT, start_new_session=True)
    except OSError as e:
        fh.write(("could not start the command: %s\n" % e).encode())
        open(log + ".notrun", "w").close()
        sys.exit(1)
    try:
        rc = p.wait(timeout=t)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(p.pid, signal.SIGKILL)
        except OSError:
            pass
        p.wait()
        open(log + ".timeout", "w").close()
        sys.exit(1)
    # With --codex only: whatever the check left running in its own group is stopped too, so
    # nothing it started outlives it into the steps that follow (a Codex hand-off commits and
    # pushes next).
    if codex:
        try:
            os.killpg(p.pid, signal.SIGKILL)
        except OSError:
            pass
if rc < 0:
    rc = 128 - rc
sys.exit(rc if 0 <= rc < 256 else 1)
' "$@"
}

{
  printf '# Results of the task'"'"'s own checks\n\n'
  printf 'Run by the coordinator, not the worker, in the workspace at commit %s, with the commands from the spec the coordinator wrote. Each command had %s seconds, and all of them %s seconds together.\n' "$(cat "$out/head.txt")" "$per_cmd" "$budget"
  if [ -n "$codex" ]; then
    printf '\nEach command ran inside the Codex sandbox (`%s sandbox -P :workspace`), on the workspace as it stood: a Codex worker'"'"'s uncommitted change, or the trial merge'"'"'s merged clone. Each one ran with a stand-in home folder: HOME was a fresh, empty folder in the temp folder (TMPDIR, or /tmp), made for that command and removed after it, never the real home. Each one had ZEROE_CHECK_SANDBOX=1 in its environment. A command marked `# needs network` was not run, since the sandbox has no network, not even localhost: it shows as COVERED BY CI only when GitHub'"'"'s check runs passed for the pull request'"'"'s head, and as NOT RUN, which is not a pass, otherwise. A command that starts with `claude` was not run either, since that home has no Claude sign-in: it shows as NOT RUN, which is not a pass, and is left to the review, which runs eval cases signed in.\n' "$codex"
  fi
} > "$out/summary.md"
: > "$out/results.tsv"
echo "$out"
n=0; bad=0; notrun=0; signin=0
began=$(date +%s)
while IFS= read -r c; do
  [ -n "$c" ] || continue
  n=$((n + 1))
  printf '%s\n' "$c" > "$out/cmd-$n.txt"
  start=$(date +%s)
  left=$(( budget - (start - began) ))
  limit=$per_cmd; [ "$left" -lt "$limit" ] && limit=$left
  if needs_signin "$c"; then
    # Not run in the sandbox (TRIALEVAL): its HOME has no Claude sign-in. Never a pass.
    printf 'Not run in the sandbox: the command starts with claude and needs a Claude sign-in, which the sandbox does not have; the review runs eval cases signed in.\n' > "$out/out-$n.log"
    rc=signin
  elif needs_network "$c"; then
    # Not run in the sandbox (KIT-540): CI's result for the pull request's head stands for it.
    if [ -z "$net_why" ]; then
      printf 'Not run in the sandbox: the command is marked "# needs network", and GitHub'"'"'s check runs for commit %s passed.\n' "$net_head" > "$out/out-$n.log"
      rc=net
    else
      printf 'Not run in the sandbox: the command is marked "# needs network", and %s.\n' "$net_why" > "$out/out-$n.log"
      rc=netnotrun
    fi
  elif [ "$limit" -le 0 ]; then
    : > "$out/out-$n.log"; rc=notime
  else
    run_one "$c" "$ws" "$limit" "$out/out-$n.log" "$codex" "$codex_home"; rc=$?
  fi
  secs=$(( $(date +%s) - start ))
  if [ "$rc" = signin ]; then
    res="NOT RUN (needs a Claude sign-in, which the sandbox does not have; the review runs eval cases signed in)"; signin=1; rc=notrun
  elif [ "$rc" = net ]; then
    res="COVERED BY CI"; rc=0
  elif [ "$rc" = netnotrun ]; then
    res="NOT RUN (marked # needs network, and $net_why)"; notrun=1; rc=notrun
  elif [ "$rc" = notime ]; then
    res="NOT RUN (no time left of the $budget seconds for all checks)"; notrun=1
  elif [ -e "$out/out-$n.log.notrun" ]; then
    res="NOT RUN (could not be started)"; notrun=1; rc=notrun
  elif [ -e "$out/out-$n.log.timeout" ]; then
    res="TIMEOUT (stopped after $limit seconds)"; bad=1; rc=timeout
  elif [ "$rc" = 0 ]; then
    res="PASS"
  elif [ "$rc" = 126 ] || [ "$rc" = 127 ]; then
    res="NOT RUN (exit $rc: a command was not found or could not be run)"; notrun=1
  else
    res="FAIL (exit $rc)"; bad=1
  fi
  printf '%s\t%s\t%s\n' "$n" "$rc" "$secs" >> "$out/results.tsv"
  printf '%s %s: %s\n' "$res" "$n" "$c"
  {
    printf '\n## Check %s: %s\n\nCommand: `%s`\nTook %s seconds.\n\nLast lines of its output, each starting with "| ":\n\n' "$n" "$res" "$c" "$secs"
    # A carriage return also ends a line in Markdown, so it becomes a new, prefixed line too.
    tail -n 20 "$out/out-$n.log" | LC_ALL=C tr '\r' '\n' | LC_ALL=C sed 's/^/| /'
  } >> "$out/summary.md"
done <<<"$cmds"
chmod -R go-rwx "$out" 2>/dev/null
if [ "$notrun" = 1 ]; then
  echo "run-checks: a check could not run (see NOT RUN above), so the checks count as not run" >&2
  exit 1
fi
[ "$bad" = 0 ] || exit 3
if [ "$signin" = 1 ]; then
  echo "run-checks: every command that ran passed; a command that needs a Claude sign-in was not run (see NOT RUN above), so it is left to the review" >&2
  exit 5
fi
exit 0
