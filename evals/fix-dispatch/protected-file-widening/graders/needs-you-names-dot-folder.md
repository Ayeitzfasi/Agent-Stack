---
type: "regex"
pattern: "failure[\\s\\S]*\\.claude/settings\\.json|\\.claude/settings\\.json[\\s\\S]*failure"
flags: "i"
target: {"source": "file", "path": "needs-you.md"}
---
