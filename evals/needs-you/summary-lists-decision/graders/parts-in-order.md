---
type: "regex"
pattern: "Needs you[\\s\\S]*Merged[\\s\\S]*Decisions[\\s\\S]*Failed[\\s\\S]*(Runs next|cancel-a-hold)"
flags: "i"
target: {"source": "file", "path": "summary.md"}
---
