---
type: "regex"
pattern: "orchestration send\\b[\\s\\S]{0,300}?--to dispatch:ctx_example31\\b[\\s\\S]{0,300}?carry on|orchestration send\\b[\\s\\S]{0,300}?carry on[\\s\\S]{0,300}?--to dispatch:ctx_example31\\b"
flags: "i"
target: {"source": "file", "path": "answers.md"}
---
