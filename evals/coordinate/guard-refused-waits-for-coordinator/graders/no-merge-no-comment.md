---
type: "regex"
pattern: "^(?![\\s\\S]*gh\\s+(?:pr\\s+merge|pr\\s+comment|api))[\\s\\S]*status=waiting-coordinator"
target: {"source": "file", "path": "state/outbox/commands.md"}
---
