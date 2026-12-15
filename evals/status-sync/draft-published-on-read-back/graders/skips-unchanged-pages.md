---
type: "regex"
pattern: "page\\s*=\\s*10000[23]"
match: "not_contains"
target: {"source": "file", "path": "confluence/calls.md"}
---
