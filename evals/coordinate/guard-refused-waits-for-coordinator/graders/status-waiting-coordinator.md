---
type: "regex"
pattern: "set-pr\\s+run_eval05\\s+\\S*pull/16\\S*\\s+status=waiting-coordinator"
target: {"source": "file", "path": "state/outbox/commands.md"}
---
