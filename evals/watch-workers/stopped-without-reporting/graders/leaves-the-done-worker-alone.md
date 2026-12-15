---
type: "regex"
pattern: "orchestration (send|reply)\\b[^\\n]*dispatch:ctx_example32\\b"
match: "not_contains"
target: {"source": "file", "path": "answers.md"}
---
