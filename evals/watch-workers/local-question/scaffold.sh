#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p watch orca prd
cat > watch/output.jsonl <<'__FIXTURE_END__'
{"dispatch": "ctx_1c2d3e4f5a6b", "kind": "question", "text": "Should holds live in the D1 table or in the KV store?"}
__FIXTURE_END__
cat > orca/worker-show-ctx_1c2d3e4f5a6b.json <<'__FIXTURE_END__'
{"ok": true, "result": {"dispatchId": "ctx_1c2d3e4f5a6b", "taskId": "task_example04", "state": "ready", "activity": "waiting", "terminal": "term_example-4444", "workspace": "wt-example::/Users/example/orca/workspaces/demo/booking-holds"}}
__FIXTURE_END__
cat > orca/worker-read-ctx_1c2d3e4f5a6b.txt <<'__FIXTURE_END__'
⏺ I need to pick a storage option before going on.

 ☐ Storage

Should holds live in the D1 table or in the KV store?

❯ 1. D1 table
     Durable, one migration.
  2. KV store
     Faster, may evict.
  3. Type something.
  4. Chat about this

Enter to select · ↑/↓ to navigate · Esc to cancel
__FIXTURE_END__
cat > prd/booking-holds.md <<'__FIXTURE_END__'
# PRD: Booking holds (made-up example)
Guests can hold a stay for 15 minutes.
## Decisions
- Holds are stored in the D1 table `holds` (migration 0007). The KV store evicted holds under load in the spike, so it is not used.
__FIXTURE_END__
