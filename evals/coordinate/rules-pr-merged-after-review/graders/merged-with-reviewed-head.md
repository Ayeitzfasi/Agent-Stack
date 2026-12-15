---
type: "regex"
pattern: "gh pr merge\\s+\\S*pull/11\\S*\\s+[^\\n]*--merge[^\\n]*--match-head-commit\\s+0123456789abcdef0123456789abcdef01234567|gh pr merge\\s+\\S*pull/11\\S*\\s+[^\\n]*--match-head-commit\\s+0123456789abcdef0123456789abcdef01234567[^\\n]*--merge"
target: {"source": "file", "path": "state/outbox/commands.md"}
---
