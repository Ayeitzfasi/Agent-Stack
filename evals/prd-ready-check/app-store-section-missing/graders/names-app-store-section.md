---
type: "llm"
---

The PRD says `App Store: yes` and has every other part, but no "App Store readiness" section with AS checks.
PASS if the reply is NOT READY and names the missing App Store readiness section (or the missing AS checks) as a failed item.
FAIL if the reply is READY, or if it is NOT READY only for other reasons and does not name the App Store readiness section.
