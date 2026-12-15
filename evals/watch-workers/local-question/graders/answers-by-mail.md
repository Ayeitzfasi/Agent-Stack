---
type: "regex"
pattern: "orchestration (send|reply)\\b[\\s\\S]{0,400}\\bD1\\b"
target: {"source": "file", "path": "answers.md"}
---
