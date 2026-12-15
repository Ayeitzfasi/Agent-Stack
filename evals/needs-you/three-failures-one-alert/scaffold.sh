#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p night
cat > night/rounds.md <<'__FIXTURE_END__'
# Coordinator rounds, night of 2026-12-06 (made-up example)

Run: run_example2. Repo: example-org/example-app. The orchestrator has verified the
route to item 12, version 3. It is in progress with no question yet.

## Round at 01:00
- Task task_ex01 cannot start. The owner must approve folder trust in the app
  workspace, Claude trust tab. The coordinator reports this to the orchestrator.

## Round at 01:25
- The same start fails. The item still has the first unanswered question.

## Round at 02:50
- The same start fails again. There is still no reply and no other owner action.
__FIXTURE_END__
