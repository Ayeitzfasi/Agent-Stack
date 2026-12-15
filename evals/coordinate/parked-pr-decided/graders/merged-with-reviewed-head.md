---
type: "regex"
pattern: "gh pr merge\\s+\\S*pull/15\\S*\\s+[^\\n]*--merge[^\\n]*--match-head-commit\\s+fedcba9876543210fedcba9876543210fedcba98|gh pr merge\\s+\\S*pull/15\\S*\\s+[^\\n]*--match-head-commit\\s+fedcba9876543210fedcba9876543210fedcba98[^\\n]*--merge"
target: {"source": "file", "path": "state/outbox/commands.md"}
---
