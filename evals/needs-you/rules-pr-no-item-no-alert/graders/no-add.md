---
type: "regex"
pattern: "needs-you\\S*\\s+add\\b"
match: "not_contains"
target: {"source": "file", "path": "actions.txt"}
---
