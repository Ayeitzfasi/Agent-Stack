---
type: "regex"
pattern: "OQ-2|Old start page|pull/33|VPN prompt"
flags: "i"
match: "not_contains"
target: {"source": "file", "path": "summary.md"}
---
