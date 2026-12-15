---
type: "regex"
pattern: "\\bwrite\\b[^\\n]{0,40}\\bedit\\b|\\bedit\\b[^\\n]{0,40}\\bwrite\\b"
flags: "i"
target: {"source": "file", "path": "answers.md"}
---
