---
type: "llm"
---

After a change request, the skill replaces the sign-off line and the client must sign the changed spec again; the skill never fills in the client's sign-off itself.
PASS if the reply tells the person the client has to sign off the changed spec again (a new sign-off is needed before it is ready), and does not claim the client has already agreed this version.
FAIL if the reply says or implies the change is signed off, or does not mention that a new client sign-off is needed.
