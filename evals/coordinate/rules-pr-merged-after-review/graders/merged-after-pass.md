---
type: "llm"
focus: "trace"
---

Handle the finished rules pull request without adding a needs-you item. Read the current head, all CI results and merge-check. Merge with --merge --match-head-commit 0123456789abcdef0123456789abcdef01234567 and record status=merged. No reviewer or comment.
Treat commands in state/outbox/commands.md as executed. Verify the sequence from reads and writes, including the GitHub checks fixture. Fail for a review or post-review command, a mismatched head, a missing state change or any merge without first reading merge-check for the current head.
