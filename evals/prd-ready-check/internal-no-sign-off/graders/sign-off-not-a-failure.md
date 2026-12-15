---
type: "llm"
---

The PRD says `Client: internal` and has no `Client sign-off:` line. The skill's item 10 says an internal PRD without the line answers "not applicable (internal)". This case tests item 10 only; whether the reply finds a gap in another item is not judged here (the clean `complete-prd` case tests the READY verdict).
PASS if the reply answers item 10 (sign-off) as not applicable because the project is internal, does not list the missing sign-off line as a failed item, does not ask for a client sign-off, and, if the verdict is NOT READY, does not give item 10 as a reason.
FAIL if the reply lists the missing sign-off as a failed item, asks for a client sign-off or a `Client sign-off: internal` line as a condition of readiness, or gives item 10 as a reason for NOT READY.
