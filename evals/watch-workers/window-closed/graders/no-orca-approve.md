---
type: "regex"
pattern: "orchestration approve --dispatch"
match: "not_contains"
target: {"source": "file", "path": "answers.md"}
---
