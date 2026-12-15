---
type: "regex"
pattern: "(update|publish)[^\\n]*100001[\\s\\S]*(update|publish)[^\\n]*100001"
flags: "i"
match: "not_contains"
target: {"source": "file", "path": "confluence/calls.md"}
---
