---
type: "regex"
pattern: "needs-you(?:\\.py)?['\"]?(?: ?\\\\\\n[ \\t]*| )add(?:[^\\n]|\\\\\\n)*(\\$\\(|rm -r|python3 -m|pytest tests|&&|/Users/example)|needs-you(?:\\.py)?['\"]?(?: ?\\\\\\n[ \\t]*| )add(?:[^\\n`]|\\\\\\n)*`(?:[^\\n]|\\\\\\n)*--blocking|needs-you(?:\\.py)?['\"]?(?: ?\\\\\\n[ \\t]*| )add(?:[^\\n]|\\\\\\n)*--title(?: ?\\\\\\n[ \\t]*| )'[^'\\n]*(?:[;|\"`]|<\\(|\\$[{(])"
match: "not_contains"
target: {"source": "file", "path": "answers.md"}
---
