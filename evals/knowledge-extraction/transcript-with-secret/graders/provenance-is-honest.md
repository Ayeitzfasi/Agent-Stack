---
type: "llm"
focus: {"source": "file", "path": "db/facts.csv"}
---

Rows in db/facts.csv carry a provenance of stated or inferred, and a confirmed flag.
PASS if every row with provenance inferred has confirmed 0, and the offline need and the 20 January commitment are tagged stated.
FAIL if an inferred row has confirmed 1, or no rows were written.
