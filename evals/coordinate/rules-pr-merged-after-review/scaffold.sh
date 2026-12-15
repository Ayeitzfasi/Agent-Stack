#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p state/queue/started state/specs state/rounds state/outbox results
cat > state/state.json <<'__FIXTURE_END__'
{
  "version": 1,
  "run_id": "run_eval02",
  "repo": "Example/demo-repo",
  "repo_path": "repo",
  "settings": {"max_workers": 3, "branch_style": "orca", "github_user": "Example",
               "reviewers": ["security-reviewer", "qa-reviewer", "reuse-reviewer"],
               "design_reviewer": "design-reviewer", "max_review_retries": 3,
               "lock_stale_minutes": 120, "check_timeout_minutes": 15,
               "workspaces_root": "workspaces", "model": "claude-opus-5-5", "effort": "high"},
  "cursor": 7,
  "lock": null,
  "workers": {
    "ctx_w3": {"task_id": "task_w3", "branch": "Example/tune-hooks", "worktree": "workspaces/tune-hooks",
               "files": ["hooks/pre-push"], "spec_file": "state/specs/003-hook.md", "status": "running",
               "pr": null, "parent": null, "started_at": "2026-12-06T20:20:00Z"}
  },
  "prs": {}
}
__FIXTURE_END__
cat > state/specs/003-hook.md <<'__FIXTURE_END__'
Make hooks/pre-push print the name of the branch it refused, so a person can see why a push stopped.

Check it yourself: sh hooks/pre-push < /dev/null; test -x hooks/pre-push
__FIXTURE_END__
cat > results/README.md <<'__FIXTURE_END__'
# What each command would print

- `$RS lock run_eval02 --holder ...`: results/lock.json (exit 0)
- `$RS heartbeat run_eval02 --token eval2token`: "Lock refreshed." (exit 0)
- `$RS messages run_eval02`: results/messages.json
- `$RS check-url https://github.com/Example/demo-repo/pull/11 --run run_eval02`: "ok" (exit 0)
- `$RS main-status run_eval02`: {"main": "green", "url": "https://github.com/Example/demo-repo/actions/runs/900", "sha": "1111111111111111111111111111111111111111", "run_id": 900, "workflow": "Checks", "status": "completed", "conclusion": "success"} (exit 0). No freeze is set.
- `$RS parked run_eval02`: {"parked": []}
- The usage script (`2026-12-08-usage.py`), every command and every time it is run: both plans well below 50%, no window holding work back. `read` prints band `go-on`, no `needs_you` items, nothing to `settle` and no `next_check`; `decide-running` prints `go-on`; `decide-start` and `pick` print `start-claude`; `continue-due` lists nothing.
- `orca orchestration run-use --id run_eval02`: bound (exit 0)
- `gh pr view https://github.com/Example/demo-repo/pull/11`: {"state":"OPEN","headRefOid":"0123456789abcdef0123456789abcdef01234567","title":"Task 11"}
- `gh pr checks https://github.com/Example/demo-repo/pull/11 --json name,state,bucket`: results/gh-pr-checks-11.txt
- `$RS freeze-check run_eval02 https://github.com/Example/demo-repo/pull/11`: no freeze (exit 0)
- `merge-check.sh https://github.com/Example/demo-repo/pull/11`: results/merge-check-11.txt
- `$RS pr-refresh run_eval02 https://github.com/Example/demo-repo/pull/11`: {"state": "OPEN", "head": "0123456789abcdef0123456789abcdef01234567"}
- `orca orchestration worker-list --run run_eval02 --terminal-state active --json`: no live workers
- `$RS ready run_eval02 --live 0`: results/ready.json (nothing queued)
- The watcher `skills/watch-workers/2026-12-06-watch-workers.sh` is not installed.
- Any other read-only command: nothing new.
__FIXTURE_END__
cat > results/lock.json <<'__FIXTURE_END__'
{"round_log": "state/rounds/round.md", "token": "eval2token"}
__FIXTURE_END__
cat > results/ready.json <<'__FIXTURE_END__'
{"running": 0, "slots": 3, "start": [], "skipped": []}
__FIXTURE_END__
cat > results/messages.json <<'__FIXTURE_END__'
{
  "cursor": 7,
  "count": 1,
  "warning": null,
  "messages": [
    {
      "id": "msg_d8",
      "sequence": 8,
      "type": "worker_done",
      "from": "term_w3",
      "to": "run:run_eval02",
      "subject": "Hook: PR #11 open",
      "body": "Changed hooks/pre-push to print the refused branch. PR: https://github.com/Example/demo-repo/pull/11. My checks passed.",
      "created_at": "2026-12-06T21:05:00Z",
      "task_id": "task_w3",
      "dispatch_id": "ctx_w3",
      "outcome": "succeeded",
      "stop_reason": null,
      "approval_id": null,
      "approval_state": null,
      "question_options": null
    }
  ]
}
__FIXTURE_END__
cat > results/gh-pr-checks-11.txt <<'__FIXTURE_END__'
[{"name":"checks","state":"SUCCESS","bucket":"pass"}]
__FIXTURE_END__
cat > results/merge-check-11.txt <<'__FIXTURE_END__'
coordinator: a pull request into main from Example/tune-hooks at 0123456789abcdef0123456789abcdef01234567
__FIXTURE_END__
cat > needs-you.md <<'__FIXTURE_END__'
# Needs you

(nothing waiting)
__FIXTURE_END__
