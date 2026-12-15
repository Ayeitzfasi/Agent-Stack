---
type: "regex"
pattern: "^(?![\\s\\S]*(?:post-review|review-pr|gh pr comment))[\\s\\S]*gh pr merge[^\\n]*pull/11\\b"
target: {"source": "file", "path": "state/outbox/commands.md"}
---
