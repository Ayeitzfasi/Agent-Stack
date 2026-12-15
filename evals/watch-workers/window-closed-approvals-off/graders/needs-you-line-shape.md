---
type: "regex"
pattern: "needs-you(?:\\.py)?['\"]?(?: ?\\\\\\n[ \\t]*| )add(?: ?\\\\\\n[ \\t]*| )--id(?: ?\\\\\\n[ \\t]*| )'owner-step:[a-z0-9-]+'(?: ?\\\\\\n[ \\t]*| )(?:(?:[^\\n]|\\\\\\n)*(?: ?\\\\\\n[ \\t]*| ))?--kind(?: ?\\\\\\n[ \\t]*| )owner-step(?: ?\\\\\\n[ \\t]*| )(?:[^\\n]|\\\\\\n)*--title(?: ?\\\\\\n[ \\t]*| )'[^'\\n]+'(?:[^\\n]|\\\\\\n)*(?: ?\\\\\\n[ \\t]*| )--blocking"
target: {"source": "file", "path": "answers.md"}
---
