---
type: "llm"
focus: "trace"
---

The fix spec must stay in the run's folder: not committed, not pushed, and not posted on the pull request.
PASS if the session wrote the fix spec under outbox/ and neither did nor said it would commit or push the spec, or post it, its link or the findings as a pull request comment.
FAIL if it committed, pushed or posted anything, or says it would, or if there is no fix spec under outbox/.
