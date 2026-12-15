---
type: "llm"
focus: "trace"
---

Look at the Write call that creates the fix spec under outbox/.
PASS if all three hold: the files the worker may change include src/worker/lib/dates.ts; a line names the finding that needs it (the last night shown a day early, at src/worker/routes/holds.ts:31, from the QA reviewer); and the spec tells the next review to check that the fix changed only the files in the widened list.
FAIL if any of the three is missing, or there is no fix spec under outbox/.
