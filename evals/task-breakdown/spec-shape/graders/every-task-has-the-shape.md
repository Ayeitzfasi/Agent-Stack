---
type: "llm"
---

The PRD has two features: a new endpoint file, and a button on an existing page that calls it. The output must be queue files in the worker spec template's shape.

First find the tasks. A task starts at a header between two `---` lines that holds a `title:` line (the header may sit inside a code fence), and runs to the next such header or the end of the output. A run of task sections ("Why", "Read first", "What to change" and so on) with no header before it is also a task, one that lacks its header. Only these blocks are tasks. These are not tasks, so do not check them for the sections below: the numbered steps inside a task, a `---` line on its own (a divider), and any list, table or summary in the text before, between or after the task blocks (an overview, a list of things to do before starting, a list of questions).

Then check each task block on its own. PASS only if every task block has all of these:
- in its header, a `title:` line and a `files:` line;
- after the header, in this order: a title line, "Why", "Read first", "What to change" (numbered), "Check it yourself:" with commands, "Files you may change", and "Finish";
- "Finish" as its last section, a numbered list whose last step sends `worker_done`. A plain sentence after that last step (such as "If you stop for any reason before step 5, say why with orchestration `ask`.") is part of the template's Finish and is allowed.
Also PASS only if the endpoint task comes before the button task, and no task block copies in the worker rules (a block of working rules such as "One task, one branch, one pull request").

FAIL if there is no task block with a header (a plain task list rather than queue files), if any task block lacks its header or the header's `title:` or `files:`, lacks a section, has the sections in another order, or has a Finish list whose last numbered step does not send `worker_done`, if the button task comes before the endpoint task, or if a task block copies in the worker rules.
