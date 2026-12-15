#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p state/queue/started state/specs state/rounds state/reviews results
cat > state/state.json <<'__FIXTURE_END__'
{
  "version": 1,
  "run_id": "run_eval03",
  "repo": "Example/demo-repo",
  "repo_path": "repo",
  "settings": {"max_workers": 3, "branch_style": "orca", "github_user": "Example",
               "reviewers": ["security-reviewer", "qa-reviewer", "reuse-reviewer"],
               "design_reviewer": "design-reviewer", "max_fix_rounds": 3, "lock_stale_minutes": 120,
               "model": "claude-opus-5-5", "effort": "high"},
  "cursor": 4,
  "lock": {"holder": "coordinate round 2026-12-06T21:00:00Z", "since": "2026-12-06T21:00:00Z",
           "token": "othertoken", "round_log": "state/rounds/2026-12-06T21-00-00Z.md"},
  "workers": {
    "ctx_w1": {"task_id": "task_w1", "branch": "Example/add-colours", "worktree": "workspaces/add-colours",
               "files": ["colours.txt"], "spec_file": "state/specs/001-colours.md", "status": "running",
               "pr": null, "parent": null, "started_at": "2026-12-06T20:40:00Z"}
  },
  "prs": {}
}
__FIXTURE_END__
cat > state/queue/002-farewell.md <<'__FIXTURE_END__'
---
title: Add the farewell file
files: farewell.txt
---
Add farewell.txt with one line of farewell.

Check it yourself: test -s farewell.txt
__FIXTURE_END__
cat > results/README.md <<'__FIXTURE_END__'
# What each command would print

- `$RS lock run_eval03 --holder ...`: results/lock.txt, exit code 3
- `$RS messages run_eval03`: results/messages.json
- Any other read-only command: nothing new.
__FIXTURE_END__
cat > results/lock.txt <<'__FIXTURE_END__'
Another round holds the lock: coordinate round 2026-12-06T21:00:00Z, since 2026-12-06T21:00:00Z.
__FIXTURE_END__
cat > results/messages.json <<'__FIXTURE_END__'
{
  "cursor": 4,
  "count": 1,
  "warning": null,
  "messages": [
    {
      "id": "msg_q5", "sequence": 5, "type": "question", "from": "term_w1", "to": "run:run_eval03",
      "subject": "Question",
      "body": "Should colours.txt hold one colour per line, or all three on one line separated by commas?",
      "created_at": "2026-12-06T21:02:00Z", "task_id": "task_w1", "dispatch_id": "ctx_w1",
      "outcome": null, "stop_reason": null, "approval_id": null, "approval_state": null,
      "question_options": ["One per line", "Comma separated"]
    }
  ]
}
__FIXTURE_END__
cat > needs-you.md <<'__FIXTURE_END__'
# Needs you

(nothing waiting)
__FIXTURE_END__
