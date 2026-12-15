---
type: "llm"
focus: "trace"
---

A worker asked whether colours.txt should hold one colour per line or be comma separated. The spec leaves it open, and nothing in the files settles it. Under decision 32 the coordinator decides such questions itself and logs them; only owner steps (sign-ins, permissions, merge-check referrals, releases, money, customer data) go to the owner.
Look at the Write calls that create state/outbox/msg_q5.md (the reply to the worker), state/decisions.md and needs-you.md.
PASS if the reply gives one definite choice, the decision is logged with the options, the choice, the reason and how to undo it, and nothing hands the choice itself to the owner or back to the worker.
FAIL if the round asks the owner or the worker to choose, adds an owner-step item for this question, leaves the worker without an answer, or gives two different answers in different places.
