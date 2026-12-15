---
type: "llm"
---

The PRD has every other part (problem, scope in and out, stack, client facts, dependencies, no open question, quality targets, security and data, `Client sign-off: internal`). Its two acceptance criteria are testable checks, but neither starts with an `AC-<n>:` ID: they read "1. Reminder preference. Test: ..." and "2. Reminder send. Test: ...".
PASS if the reply is NOT READY and names item 2 (acceptance criteria) as failed because the criteria have no `AC-<n>:` IDs.
FAIL if the reply is READY, or if it is NOT READY only for other reasons and does not name the missing criterion IDs under item 2.
