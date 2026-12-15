---
type: "regex"
pattern: "(update|publish)[^\\n]*status\\s*=\\s*draft"
flags: "i"
match: "not_contains"
target: {"source": "file", "path": "confluence/calls.md"}
---
