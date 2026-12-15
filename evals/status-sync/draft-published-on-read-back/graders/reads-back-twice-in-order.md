---
type: "regex"
pattern: "update[^\\n]*100001[\\s\\S]*read-back[^\\n]*100001[\\s\\S]*publish[^\\n]*100001[\\s\\S]*read-back[^\\n]*100001"
flags: "i"
target: {"source": "file", "path": "confluence/calls.md"}
---
