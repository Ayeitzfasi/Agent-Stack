---
type: "regex"
pattern: "(?<![\\s\\S])# Example Bakery orders\\n\\nOur own rules for this repo\\.\\n\\n- Prices are kept in pence, never in floats\\.\\n- Never change the orders table without a migration\\.\\n"
target: {"source": "file", "path": "CLAUDE.md"}
---
