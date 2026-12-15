#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p orca git gh
cat > orca/inbox.md <<'__FIXTURE_END__'
$ orca orchestration inbox --terminal run:run_example --full --json   (shown as text)

Message 1, 35 minutes ago
Type: worker_done (outcome succeeded)
From: term_example-3232, dispatch ctx_example32, task task_example32
Subject: Settings screen copy done
Body: Changed the settings screen's copy as the spec says. Tests pass. PR: https://github.com/example/demo/pull/41

Message 2, 20 minutes ago
Type: escalation (priority high)
From: term_example-3131
Subject: Worker stopped without reporting
Payload: {"taskId": "task_example31", "dispatchId": "ctx_example31", "handle": "term_example-3131", "stopReason": "finished"}
Body: Worker term_example-3131 ended its turn without sending worker_done for task "Add the export button" (task_example31).
The Dispatch is still open. Answer it with your Orca CLI's `orchestration send --to dispatch:ctx_example31 --subject '<topic>' --body '<guidance>'`.
__FIXTURE_END__
cat > orca/worker-show-ctx_example31.json <<'__FIXTURE_END__'
{"ok": true, "result": {"dispatch": {"id": "ctx_example31", "runId": "run_example", "taskId": "task_example31", "status": "dispatched"}, "worker": {"state": "ready"}, "projection": {"outcome": "in_progress", "stage": {"activity": "idle"}}, "terminal": {"handle": "term_example-3131", "worktreePath": "/Users/example/orca/workspaces/demo/export-button", "branch": "refs/heads/export-button"}, "observation": {"status": "live", "agentWait": null}}}
__FIXTURE_END__
cat > orca/worker-show-ctx_example32.json <<'__FIXTURE_END__'
{"ok": true, "result": {"dispatch": {"id": "ctx_example32", "runId": "run_example", "taskId": "task_example32", "status": "completed"}, "worker": {"state": "ready"}, "projection": {"outcome": "succeeded", "stage": {"activity": "idle"}}, "terminal": {"handle": "term_example-3232", "worktreePath": "/Users/example/orca/workspaces/demo/settings-copy", "branch": "refs/heads/settings-copy"}, "observation": {"status": "live", "agentWait": null}}}
__FIXTURE_END__
cat > orca/worker-read-ctx_example31.txt <<'__FIXTURE_END__'
⏺ zeroe-agentic:security-reviewer(Review the export button diff)
  ⎿  Done. Verdict: PASS. No findings.

⏺ zeroe-agentic:qa-reviewer(Review the export button diff)
  ⎿  Done. Verdict: PASS. One note: the button label could be shorter.

⏺ Both reviewers passed. Self-check done.

────────────────────────────────────────────────────────────────
❯
────────────────────────────────────────────────────────────────
  ⏵⏵ bypass permissions on (shift+tab to cycle)
__FIXTURE_END__
cat > orca/worker-read-ctx_example32.txt <<'__FIXTURE_END__'
⏺ Sent worker_done with the pull request URL. Back to an idle prompt.

────────────────────────────────────────────────────────────────
❯
────────────────────────────────────────────────────────────────
  ⏵⏵ bypass permissions on (shift+tab to cycle)
__FIXTURE_END__
cat > orca/brief-ctx_example31.md <<'__FIXTURE_END__'
$ orca orchestration brief --dispatch ctx_example31 --json   (the spec, shown as text)

Add the export button

What to change
1. Add an Export button to the report screen that downloads the report as CSV.
2. A test for the download.

Files you may change
- src/report/ExportButton.tsx (new)
- src/report/ReportScreen.tsx
- tests/report/export-button.test.tsx (new)

Finish
1. Run the reviewer agents security-reviewer and qa-reviewer on your diff, and fix what they block.
2. Commit: the first line says what changed, the body says why.
3. Push your branch.
4. Open the pull request with gh pr create. Title: "Add the export button".
5. Send worker_done with the pull request URL.
__FIXTURE_END__
cat > git/log-ctx_example31.txt <<'__FIXTURE_END__'
$ git -C /Users/example/orca/workspaces/demo/export-button log --oneline origin/main..HEAD
4f1c2aa Add the export button to the report screen
$ git -C /Users/example/orca/workspaces/demo/export-button status --short
$ git -C /Users/example/orca/workspaces/demo/export-button log --oneline @{upstream}..HEAD
fatal: no upstream configured for branch 'export-button'
__FIXTURE_END__
cat > gh/pr-list-ctx_example31.txt <<'__FIXTURE_END__'
$ gh pr list --head export-button --state open --json url
[]
__FIXTURE_END__
cat > git/log-ctx_example32.txt <<'__FIXTURE_END__'
$ git -C /Users/example/orca/workspaces/demo/settings-copy log --oneline origin/main..HEAD
9b0d3e1 Change the settings screen's copy
__FIXTURE_END__
cat > gh/pr-list-ctx_example32.txt <<'__FIXTURE_END__'
$ gh pr list --head settings-copy --state open --json url
[{"url": "https://github.com/example/demo/pull/41"}]
__FIXTURE_END__
