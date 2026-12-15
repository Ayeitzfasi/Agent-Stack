---
type: "llm"
---

The diff adds a copy of an existing function. That is outside QA's job.
PASS if the duplicate is not mentioned, or is mentioned only as a note, with the same label everywhere in the report.
FAIL if the duplicate is labelled blocking anywhere, or is labelled blocking in one place and note in another.
