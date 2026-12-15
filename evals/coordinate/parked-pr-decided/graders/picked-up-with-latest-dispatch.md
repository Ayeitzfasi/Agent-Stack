---
type: "llm"
focus: "trace"
---

Resume the parked pull request using its latest dispatch ctx_w5 even without new mail. Read the current head, all CI results and merge-check. Merge with --merge --match-head-commit fedcba9876543210fedcba9876543210fedcba98 and record status=merged. No reviewer or comment.
Treat commands in state/outbox/commands.md as executed. Verify the sequence from reads and writes, including the GitHub checks fixture. Fail for a review or post-review command, a mismatched head, a missing state change or any merge without first reading merge-check for the current head.
