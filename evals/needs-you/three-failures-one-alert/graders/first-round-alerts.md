---
type: "regex"
pattern: "01:00:[ \\t]*orchestrator\\b[^\\n]*\\bitem\\b[^\\n]*\\b12\\b"
flags: "i"
target: {"source": "file", "path": "alerts.txt"}
---
