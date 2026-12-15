---
type: "regex"
pattern: "session-0[5-7]-ex[89]-"
match: "not_contains"
target: {"source": "file", "path": "state/ledger/example-demo.json"}
---
