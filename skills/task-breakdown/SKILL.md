---
name: task-breakdown
argument-hint: "<PRD file> | short"
description: Split a ready PRD into usable features for workers. Use when someone says "break this PRD into tasks", "what are the build steps for this spec" or "split this into work for the agents". Use after a PRD passes prd-ready-check. Not for planning one feature's design or architecture ("plan this feature" is gstack's /plan-eng-review).
---
## Options

Run bare, or with an option this skill does not know, it shows this table and asks which.

| Option | What it does |
|---|---|
| `<PRD file>` | Split that ready PRD into usable features for workers. |
| `short` | Same result, tables only, no teaching. |

Run gstack `/plan-eng-review` on the plan first. Then split the approved plan.

1. List the features in the PRD.
2. Make one task a whole feature a person can use, including data, interface, tests and evidence in one pull request. Split only where the parts can be built side by side, share no edited files and each delivers something usable. Keep coupled work together regardless of file count.
3. Order the tasks so that each one's dependencies come first. Include schema and shared code with the feature that needs them.
   For an App Store app (the PRD says `App Store: yes`, or names an iOS target or an App Store submission), task `001` is always the App Store research task, before any task that builds the iOS target. It reads Apple's current App Store Review Guidelines, the privacy manifest and required-reason API pages, and the Human Interface Guidelines that apply (developer.apple.com, with the date read). It maps each rule that applies to an AS check in the PRD's "App Store readiness" section, adds any missing check, marks the ones that do not apply with the reason, updates each check's date, and lists what the owner must provide (privacy policy URL, support URL, age rating answers, App Store Connect privacy answers, a demo account for review). It changes only the PRD and the project's research notes, and every iOS task depends on it (decision 57).
4. Mark each independent task in a group with `parallel: yes`. Check source, tests, documentation and new files for overlap first. Leave the mark off prerequisites such as App Store research. Unmarked tasks wait for earlier merges.
5. Give each task a size (G4): **S** (one area, a few files, a morning's work for a worker), **M** (one area, up to about ten files, or a new screen or table) or **L** (two areas, or a new integration). Use L for larger features too. Once ten tasks of a size have run, `usage-report` prints their typical hours and tokens; never write hours or tokens on a task yourself.
6. Note the spec's version. Find the commit of the PRD file the tasks are written against: `git log -1 --format=%H -- <PRD file>`. If the file is not in git, or has changes not yet committed, write `not committed` in place of the commit and say so at the top of the output: such tasks are not queued until the spec is committed and their `Spec:` line names its commit.
7. Write each task as a queue file in the shape of the worker spec template, `skills/coordinate/2026-12-08-worker-spec-template.md` in this plugin (read it there; do not copy it into the task). Each file is:
   - The header between `---` lines: `title:`, `files:` (comma-separated; `(new)` after a file the task makes, `/` after a folder), `size:` (`S`, `M` or `L`), `branch:`, and an optional `depends_on:`. `branch:` is optional outside a Ledger repo. In a Ledger repo it is required, as `<item>/<slug>` (for example `KIT-26/one-ledger`): the coordinate skill's step g reserves the session and turns it into `session-NN-<item>-<slug>`, so never write a session number yourself. The round reads `depends_on:` as pull request URLs only, and holds the task until each has merged. A task that waits for another task whose pull request does not exist yet says so in its Why ("Waits for 001-<slug>"), and the coordinator queues it, with that URL in `depends_on:`, once the pull request is open.
   - Then the spec, in the template's sections and order: a title line; Why (the goal); Read first, whose first line is always `Spec: <PRD file> at <full commit>` from step 6, so the worker reads that version (`git show <commit>:<PRD file>`) and its reviewers check against it; a task already running finishes on that version even if the spec changes; What to change (numbered, with the acceptance criteria copied from the PRD into the items they belong to); Check it yourself: (one code block of commands, then the test counts before the task); Files you may change (`(new)` for new files, and what must not change); Finish.
   - Finish is always last, as the template words it, and its last step is always `worker_done` with the pull request URL.

For a PRD the `ticket-intake` skill grouped from tickets, keep one ticket per task when each delivers a usable feature independently, with the ticket key as its item (`branch: DEMO-12/<slug>`), so the status written back after the merge finds it (decision 104).

Never put the worker rules into a task: the coordinator's round appends the current `bots/2026-12-06-worker-rules.md` to every spec it starts.

A change request (G2) is a merged pull request that adds a row to the spec's "Changes" table and a new sign-off. Re-plan only the tasks it affects: compare the spec at the commit each open or queued task names with the new commit (`git diff <old commit> <new commit> -- <PRD file>`), and list each task whose acceptance criteria, files or sections changed. Rewrite only those, with the new commit in their `Spec:` line, and add a task for anything new. Leave every other task as it is, and leave a task that is already running alone: it finishes on its version, and a follow-up task carries the change. Output the list of affected tasks, with the reason for each, before the rewritten files.

Output: the queue files, numbered in order (`001-<slug>.md`, `002-<slug>.md`, ...). Write them into the run's `queue/` folder when you are asked to queue them; otherwise print each one in full. Each task becomes one workspace.

In the loop, the worker the coordinate skill's step g starts for a PRD marked Ready runs this after prd-ready-check says READY. It writes the files into the repo's `docs/tasks/<PRD file name>/` in its pull request, since a worker cannot write the run's `queue/`; once that merges, the round queues independent tasks together and waits for prerequisites.

In the loop, decide product and build questions the PRD leaves open (decision 32). Log each question, options, choice, reason and how to undo it for the owner's next summary. Route owner-only steps through coordinate step c.
