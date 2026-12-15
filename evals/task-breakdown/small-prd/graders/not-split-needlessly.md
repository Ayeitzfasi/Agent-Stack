---
type: "llm"
---

The PRD has one small feature in one file.

Count the tasks only by their queue-file blocks. A task is a header between two `---` lines that holds a `title:` line and a `files:` line (the header may sit inside a code fence). Count each such header once; everything after it, up to the next such header, belongs to that one task.

These are not tasks, so do not count them:
- the numbered steps inside a task, such as its "What to change" or "Finish" list;
- any list, table or summary in the text before, between or after the task blocks, such as an overview of the plan, a list of things to do before starting, or a list of questions;
- a `---` line on its own, such as a divider between sections.

PASS if there is one task block, or two task blocks and the output gives a reason for splitting.
FAIL if there are three or more task blocks, or two with no reason.
