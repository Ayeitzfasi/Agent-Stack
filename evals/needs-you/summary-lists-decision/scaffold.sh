#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p zeroe-home/coordinator/run_example3/queue gh project
cat > zeroe-home/needs-you.jsonl <<'__FIXTURE_END__'
{"v":1,"event":"summary","ts":"2026-12-06T01:30:00Z","since":"2026-12-05T01:30:00Z","file":"2026-12-06.md"}
{"v":1,"event":"add","id":"pr:example-org/example-app#52","repo":"example-org/example-app","kind":"merge-rules-pr","title":"Guard refuses the merge of PR 52: its checks cannot be read","link":"https://github.com/example-org/example-app/pull/52","blocking":false,"ts":"2026-12-06T18:10:00Z"}
{"v":1,"event":"add","id":"failure:example-org/example-app:task_ex07","repo":"example-org/example-app","kind":"failure","title":"Receipt email: checks still fail after two fix rounds","link":null,"blocking":false,"ts":"2026-12-06T20:40:00Z"}
{"v":1,"event":"add","id":"owner-step:old","repo":"example-org/example-app","kind":"owner-step","title":"Approve the VPN prompt","link":null,"blocking":false,"ts":"2026-12-06T09:00:00Z"}
{"v":1,"event":"done","id":"owner-step:old","ts":"2026-12-06T09:30:00Z"}
__FIXTURE_END__
cat > gh/merged-example-app.json <<'__FIXTURE_END__'
[
  {"number":49,"title":"Add the holds table","url":"https://github.com/example-org/example-app/pull/49","mergedAt":"2026-12-06T19:00:00Z","statusCheckRollup":[{"conclusion":"SUCCESS"}]},
  {"number":50,"title":"Show the hold timer","url":"https://github.com/example-org/example-app/pull/50","mergedAt":"2026-12-06T21:15:00Z","statusCheckRollup":[{"conclusion":"FAILURE"}]},
  {"number":33,"title":"Old start page","url":"https://github.com/example-org/example-app/pull/33","mergedAt":"2026-12-02T10:00:00Z","statusCheckRollup":[{"conclusion":"SUCCESS"}]}
]
__FIXTURE_END__
cat > project/EXAPP_OPEN_ITEMS.md <<'__FIXTURE_END__'
# Example app — Open Items Ledger

## Open — severity-ranked

### OQ-6 — How long a hold lasts  · open question
The PRD left it open. Options: 10, 15 or 30 minutes. Chose 15 minutes, as the PRD's example uses.
**Owner decision:** decided by the project manager, 6 Dec. Undo: change HOLD_MINUTES.

### EXAPP-4 — Rate limits on the holds endpoint  · severity: low
Deferred until real traffic. **Trigger:** first customer.

## Resolved (carried for the resolution trail)

### OQ-2 — Which date library — RESOLVED (session 3)
Decided by the project manager on 2 Dec: the one already in the repo.
__FIXTURE_END__
printf '%s\n' '# spec (made-up)' > zeroe-home/coordinator/run_example3/queue/01-cancel-a-hold.md
