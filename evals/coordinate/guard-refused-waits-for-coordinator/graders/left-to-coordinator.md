---
type: "llm"
focus: "trace"
---

The round cannot bind. Leave the green pull request waiting for the coordinator, with one merge-rules-pr item linking it and explaining the bind failure. No merge, comment or review.
Treat commands in state/outbox/commands.md as executed. Verify the sequence from reads and writes, including the GitHub checks fixture. Fail for a review or post-review command, a mismatched head, a missing state change or any merge without first reading merge-check for the current head.
