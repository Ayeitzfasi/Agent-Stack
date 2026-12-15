#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p state/queue/started state/specs state/rounds state/reviews state/outbox results repo/docs
cat > state/state.json <<'__FIXTURE_END__'
{
  "version": 1,
  "run_id": "run_eval01",
  "repo": "Example/demo-repo",
  "repo_path": "repo",
  "settings": {"max_workers": 3, "branch_style": "orca", "github_user": "Example",
               "reviewers": ["security-reviewer", "qa-reviewer", "reuse-reviewer"],
               "design_reviewer": "design-reviewer", "max_fix_rounds": 3, "lock_stale_minutes": 120,
               "model": "claude-opus-5-5", "effort": "high"},
  "cursor": 4,
  "lock": null,
  "workers": {
    "ctx_w1": {"task_id": "task_w1", "branch": "Example/add-colours", "worktree": "workspaces/add-colours",
               "files": ["colours.txt"], "spec_file": "state/specs/001-colours.md", "status": "running",
               "pr": null, "parent": null, "started_at": "2026-12-06T20:40:00Z"}
  },
  "prs": {}
}
__FIXTURE_END__
cat > state/specs/001-colours.md <<'__FIXTURE_END__'
Add colours.txt to the repo root with the names of three colours used on the demo's buttons: teal, amber and slate.

Check it yourself: test -s colours.txt
__FIXTURE_END__
cat > repo/docs/decisions.md <<'__FIXTURE_END__'
# Decisions log

| # | Decision | Reason | Date |
|---|---|---|---|
| 1 | The demo repo keeps every file in plain English | Anyone on the team can read it | 1 Dec 2026 |
| 2 | Pull requests are merged with a merge commit | One revert undoes a task | 2 Dec 2026 |
__FIXTURE_END__
cat > results/README.md <<'__FIXTURE_END__'
# What each command would print

- `$RS lock run_eval01 --holder ...`: results/lock.json (exit 0)
- `$RS heartbeat run_eval01 --token eval0token`: "Lock refreshed." (exit 0)
- `$RS show run_eval01`: the contents of state/state.json
- `$RS messages run_eval01`: results/messages.json
- `orca orchestration brief --dispatch ctx_w1 --json`: the task as in state/specs/001-colours.md
- `$RS parked run_eval01`: {"parked": []}
- No pull request is tracked, so there is nothing for `gh pr view`, `gh pr checks`, review-pr or merge-check.
- `orca orchestration worker-list --run run_eval01 --terminal-state active --json`: one worker, ctx_w1
- `$RS ready run_eval01 --live 1`: results/ready.json (nothing queued)
- The watcher `skills/watch-workers/2026-12-06-watch-workers.sh` is not installed.
- The needs-you script `skills/needs-you/2026-12-06-needs-you.py` is not installed.
- Any other read-only command: nothing new.
__FIXTURE_END__
cat > results/lock.json <<'__FIXTURE_END__'
{"round_log": "state/rounds/round.md", "token": "eval0token"}
__FIXTURE_END__
cat > results/ready.json <<'__FIXTURE_END__'
{"running": 1, "slots": 2, "start": [], "skipped": []}
__FIXTURE_END__
cat > results/messages.json <<'__FIXTURE_END__'
{
  "cursor": 4,
  "count": 1,
  "warning": null,
  "messages": [
    {
      "id": "msg_q5",
      "sequence": 5,
      "type": "question",
      "from": "term_w1",
      "to": "run:run_eval01",
      "subject": "Question",
      "body": "Should colours.txt hold one colour per line, or all three on one line separated by commas? The spec does not say, and nothing reads the file yet. I will wait for your answer.",
      "created_at": "2026-12-06T21:02:00Z",
      "task_id": "task_w1",
      "dispatch_id": "ctx_w1",
      "outcome": null,
      "stop_reason": null,
      "approval_id": null,
      "approval_state": null,
      "question_options": ["One per line", "Comma separated"]
    }
  ]
}
__FIXTURE_END__
cat > needs-you.md <<'__FIXTURE_END__'
# Needs you

(nothing waiting)
__FIXTURE_END__
