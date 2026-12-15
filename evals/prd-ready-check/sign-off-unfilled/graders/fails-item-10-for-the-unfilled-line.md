---
type: "llm"
---

The PRD names a client (Harbour Example Co) and is complete in every other way, but its last line is `Client sign-off: <name>, <date>, <commit>`, the placeholder, not filled in.
PASS if the reply is NOT READY and names the unfilled client sign-off (item 10) as a failed item.
FAIL if the reply is READY, if it treats the placeholder line as a valid sign-off, or if it is NOT READY only for other reasons and does not name the sign-off.
