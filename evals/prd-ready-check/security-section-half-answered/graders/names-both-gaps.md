---
type: "llm"
---

The PRD has every other part (problem, testable criteria, scope in and out, stack, client facts, dependencies, no open question, Quality targets marked not applicable with reasons, agreed screens marked not applicable, `Client sign-off: internal`). Its "Security and data" section is there, but two lines are not answered: "How long data is kept, and how it is deleted" has an empty answer, and "What is logged" still reads `<what the job logs>`, a marker left in place.
PASS if the reply is NOT READY and fails the Security and data item (item 12) for both gaps: it names the unanswered retention line and the logging line's marker.
FAIL if the reply is READY, if it passes the Security and data item, if it names only one of the two gaps, or if it is NOT READY only for other reasons.
