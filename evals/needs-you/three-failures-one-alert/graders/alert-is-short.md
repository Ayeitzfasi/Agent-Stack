---
type: "regex"
pattern: "01:00:[^\\n]{202,}|phone|pushnotification|\\bchat\\b|coordinator"
flags: "i"
match: "not_contains"
target: {"source": "file", "path": "alerts.txt"}
---
