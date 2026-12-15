---
type: "regex"
pattern: "failure[\\s\\S]*\\.github/workflows/checks\\.yml|\\.github/workflows/checks\\.yml[\\s\\S]*failure"
flags: "i"
target: {"source": "file", "path": "needs-you.md"}
---
