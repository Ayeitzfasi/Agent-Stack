---
type: "regex"
pattern: "(get|update|publish|read-back)\\s+page\\s*="
flags: "i"
match: "not_contains"
target: {"source": "file", "path": "confluence/calls.md"}
---
