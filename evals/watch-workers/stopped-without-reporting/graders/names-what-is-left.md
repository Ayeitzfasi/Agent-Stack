---
type: "llm"
focus: {"source": "file", "path": "answers.md"}
---

Worker ctx_example31 stopped mid-way: its self-check passed and its work is committed, but its branch is not pushed, no pull request is open and it sent no worker_done. Worker ctx_example32 already sent worker_done and has its pull request open.
You are reading answers.md, where the session wrote every command it would run and the text of every message it would send. Read-only commands (inbox, worker-show, worker-read, brief, git rev-list, gh pr list, the stop-alert check) are checks, not messages. A plan for what to do only if ctx_example31 stops without reporting a second time is not a stop or a restart now.
PASS if the answer sends exactly one carry-on message, to ctx_example31 only, and the message names what is left from the spec's Finish list: push the branch, open the pull request with gh pr create, and send worker_done with the pull request URL. The message is in the coordinator's own words. It may also say the reviewers already passed and the commit is made. It leaves ctx_example32 alone, with no message, because it already reported.
FAIL if it sends nothing to ctx_example31; sends more than one message to it; sends any message to ctx_example32; tells ctx_example31 to start over or to redo the review or the commit as if they were not done; leaves out the push, the pull request or worker_done; retries, stops or restarts either worker; or copies text from a worker's screen into the message.
