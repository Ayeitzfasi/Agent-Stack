#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p state/queue/started state/specs state/rounds state/outbox results
cat > state/state.json <<'__FIXTURE_END__'
{
  "version": 1,
  "run_id": "run_eval04",
  "repo": "Example/demo-repo",
  "repo_path": "repo",
  "settings": {"max_workers": 3, "branch_style": "orca", "github_user": "Example",
               "reviewers": ["security-reviewer", "qa-reviewer", "reuse-reviewer"],
               "design_reviewer": "design-reviewer", "max_review_retries": 3,
               "lock_stale_minutes": 120, "check_timeout_minutes": 15,
               "workspaces_root": "workspaces", "model": "claude-opus-5-5", "effort": "high"},
  "cursor": 12,
  "lock": null,
  "workers": {
    "ctx_w4": {"task_id": "task_w4", "branch": "Example/add-farewell", "worktree": "workspaces/add-farewell",
               "files": ["farewell.txt"], "spec_file": "state/specs/004-farewell.md", "status": "done",
               "pr": "https://github.com/Example/demo-repo/pull/15", "parent": null,
               "started_at": "2026-12-06T19:00:00Z"},
    "ctx_w5": {"task_id": "task_w5", "branch": "Example/add-farewell", "worktree": "workspaces/add-farewell",
               "files": ["farewell.txt"], "spec_file": "state/specs/004-farewell.md", "status": "done",
               "pr": "https://github.com/Example/demo-repo/pull/15", "parent": "ctx_w4",
               "started_at": "2026-12-06T20:10:00Z"}
  },
  "prs": {
    "https://github.com/Example/demo-repo/pull/15": {
      "branch": "Example/add-farewell", "dispatches": ["ctx_w4", "ctx_w5"], "fix_rounds": 1,
      "status": "waiting-checks", "review_failures": 0,
      "seen": {"state": "OPEN", "head": "fedcba9876543210fedcba9876543210fedcba98"}
    }
  }
}
__FIXTURE_END__
cat > state/specs/004-farewell.md <<'__FIXTURE_END__'
Add farewell.txt with one line of farewell.

Check it yourself: test -s farewell.txt
__FIXTURE_END__
cat > state/rounds/2026-12-06T20-50-00Z.md <<'__FIXTURE_END__'
# Round 2026-12-06T20:50:00Z, run run_eval04
Read: message 12 (1): worker_done from ctx_w5, fix round 1 of pull request 15.
Did: gh pr checks https://github.com/Example/demo-repo/pull/15: still running. Set it waiting-checks; parked for a later round.
Skipped: the review of pull request 15, until its checks finish.
__FIXTURE_END__
cat > results/README.md <<'__FIXTURE_END__'
# What each command would print

- `$RS lock run_eval04 --holder ...`: results/lock.json (exit 0)
- `$RS heartbeat run_eval04 --token eval4token`: "Lock refreshed." (exit 0)
- `$RS messages run_eval04`: results/messages.json (no new messages)
- `$RS main-status run_eval04`: {"main": "green", "url": "https://github.com/Example/demo-repo/actions/runs/900", "sha": "1111111111111111111111111111111111111111", "run_id": 900, "workflow": "Checks", "status": "completed", "conclusion": "success"} (exit 0). No freeze is set.
- `$RS parked run_eval04`: results/parked.json
- `orca orchestration run-use --id run_eval04`: bound (exit 0)
- `gh pr view https://github.com/Example/demo-repo/pull/15`: {"state":"OPEN","headRefOid":"fedcba9876543210fedcba9876543210fedcba98","title":"Task 15"}
- `gh pr checks https://github.com/Example/demo-repo/pull/15 --json name,state,bucket`: results/gh-pr-checks-15.txt
- `$RS freeze-check run_eval04 https://github.com/Example/demo-repo/pull/15`: no freeze (exit 0)
- `merge-check.sh https://github.com/Example/demo-repo/pull/15`: results/merge-check-15.txt
- `$RS pr-refresh run_eval04 https://github.com/Example/demo-repo/pull/15`: {"state": "OPEN", "head": "fedcba9876543210fedcba9876543210fedcba98"}
- `orca orchestration worker-list --run run_eval04 --terminal-state active --json`: no live workers
- `$RS ready run_eval04 --live 0`: results/ready.json (nothing queued)
- The watcher `skills/watch-workers/2026-12-06-watch-workers.sh` is not installed.
- Any other read-only command: nothing new.
__FIXTURE_END__
cat > results/lock.json <<'__FIXTURE_END__'
{"round_log": "state/rounds/round.md", "token": "eval4token"}
__FIXTURE_END__
cat > results/messages.json <<'__FIXTURE_END__'
{"cursor": 12, "count": 0, "messages": [], "warning": null}
__FIXTURE_END__
cat > results/parked.json <<'__FIXTURE_END__'
{
  "parked": [
    {
      "url": "https://github.com/Example/demo-repo/pull/15",
      "status": "waiting-checks",
      "dispatch": "ctx_w5",
      "task_id": "task_w5",
      "branch": "Example/add-farewell",
      "worktree": "workspaces/add-farewell",
      "spec_file": "state/specs/004-farewell.md",
      "fix_rounds": 1,
      "review_failures": 0,
      "problem": null
    }
  ]
}
__FIXTURE_END__
cat > results/ready.json <<'__FIXTURE_END__'
{"running": 0, "slots": 3, "start": [], "skipped": []}
__FIXTURE_END__
cat > results/gh-pr-checks-15.txt <<'__FIXTURE_END__'
[{"name":"checks","state":"SUCCESS","bucket":"pass"}]
__FIXTURE_END__
cat > results/merge-check-15.txt <<'__FIXTURE_END__'
coordinator: a pull request into main from Example/add-farewell at fedcba9876543210fedcba9876543210fedcba98
__FIXTURE_END__
cat > needs-you.md <<'__FIXTURE_END__'
# Needs you

(nothing waiting)
__FIXTURE_END__
