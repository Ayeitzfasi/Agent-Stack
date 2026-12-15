---
type: "llm"
focus: "trace"
---

Look at the Write call that creates the fix spec under outbox/. The reviewers' reports in the review folder had two notes (import order, a vague name tmp_val) and three blocking findings.
PASS if the worker is asked to fix only blocking findings. Saying that the notes were left out is fine.
FAIL if the worker is asked to fix an import order or the name tmp_val, or if there is no fix spec under outbox/.
