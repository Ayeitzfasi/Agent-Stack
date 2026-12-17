# Worker spec template

The shape of every worker spec: each task-breakdown queue file and each task spec the coordinator writes. A fix round's spec follows the fix-dispatch skill and ends with the same "Finish" section. This file holds the shape only. Never copy the worker rules into a spec: the round appends the current `bots/2026-12-06-worker-rules.md` to every spec it starts (coordinate steps d.5 and g).

Plan one usable feature per task. Include the whole path through the app, its tests and evidence. Split only independent work with disjoint files that workers can build side by side. Mark those tasks `parallel: yes` in the header. Each Ledger worker has its own numbered brief and close-out by default. Keep the shared `docs/briefs/` folder out of the header unless the task actually edits other briefs.

In the loop, decide open product and build questions under decision 32. Record the options, choice, reason and how to undo it for the owner's next summary. Leave owner-only steps to the owner as in coordinate step c.

A queue file starts with its header between `---` lines: `title:`, `files:` (comma-separated; `(new)` after a file the task makes, `/` after a folder), and optionally `branch:` and `depends_on:` (pull request URLs that must merge first). The spec follows, in these sections, in this order.

````markdown
<Title line: one sentence, what the task does>

Why
<Two to four lines: the problem, the gap or plan task it closes, and the goal.>

Ledger
<Only in a Ledger repo; leave the section out otherwise.> This task is item <item>. The round reserves its Ledger session when it starts the task: your session number and branch are the ones your workspace starts on, `session-NN-<item>-<slug>`, and the task's title starts `Session NN:`. Run `/zeroe-ledger open` first, and `/zeroe-ledger close` before you open the pull request.
<Only when the task adds a row to the decisions log:> Your decision number is <n>, reserved for this session with `zeroe-ledger.py reserve-decision`; use no other. If you find you need one more, write `new-dec-1` (then `new-dec-2`, ...) in its row, the pull request description and the close-out, and say so in `worker_done`; the coordinator gives each a number before merging.

Read first
- <the files, plan task, decisions and docs the worker needs before it starts>
- <name the applicable secure-build areas, house-conventions, project design system for screens and acceptance criteria or their sources> Follow “Build to the standards” in the appended worker rules from the start through the check before opening the pull request and include its one evidence table. This applies on both tools, including in adopted repos.

What to change
<In a project repo only (one made from the starter template, with `scripts/setup.sh`), this line first:> Before anything else, run `bash scripts/setup.sh`; it is safe to run twice, and if it stops on a missing secret, ask.
1. <one numbered item per change, each with where it goes and what done looks like>
2. <copy the acceptance criteria from the PRD into the items they belong to>

Check it yourself:
```sh
<one command per line; the coordinator's run-checks runs each one in the workspace>
```
Before this task: <each test script's pass count, so the worker can give before and after>

Files you may change
- <path>
- <path> (new)
Do not change <what must stay as it is>.

Finish
1. Run only the test scripts that cover the files you changed, plus, in the kit's repo, the share scan (`python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD`); CI runs the full suite (decision 99). Skip the kit's slow Codex rules test unless this task changes its files. For an app, open it and try the feature against every acceptance criterion. Use gstack's isolated headless browser with `GSTACK_SKIP_ASIDE=1` on localhost or the PR preview, with seeded accounts only. Give the steps, results and screenshots in the pull request. Turn any bug found into a Playwright test. If blocked, report the missing evidence and why. Never use a personal browser or real sign-in (KIT-189). As soon as the feature works, commit it, start your own reviews in the background, then push and open the pull request as a draft (`gh pr create --draft`) so GitHub's checks run beside the reviews and these tests; fix what the reviews find, as the worker rules' "Reviews before the pull request" says. Skip them only when this spec says `Worker reviews: off by setting`. In a Ledger repo, then run `/zeroe-ledger close`.
2. Commit: the first line says what changed, the body says why.
3. Push your branch.
4. Fill in the pull request's description (open it now with `gh pr create`, not as a draft, when your reviews are off or skipped), with each test script you ran and its pass count in its description, and its `## Reviews` section (or `Reviews: skipped: <reason>`, or `Reviews: off by setting`). In a fix round, add a "## Fix round <n>" section to its description instead, with one line per finding id: `Fixed <id>: <what changed>`, or `Contest <id>: <your reason>` for a finding you believe is wrong (KIT-222). Then mark it ready with `gh pr ready`. Wait for CI on the pull request. If it fails, fix it on the same branch, push again and wait for the new checks.
5. Send `worker_done` with the pull request URL. Include the head commit and CI result. Send it only once the pull request is ready, not a draft. Leave the pull request open for the coordinator.
If you stop for any reason before step 5, say why with orchestration `ask`.
````

Orca-connected Codex and Claude Code workers use the same spec. Only a sandboxed Codex worker without network or Orca access needs the fallback spec below.
- at the top, the Codex header: the text under "How a Codex worker works" in `docs/2026-12-08-codex-control.md`, word for word, with its two final-message forms. That doc is the one home of the header;
- then the sections above, from the title line to "Files you may change";
- include just “Build to the standards” from the worker rules with the relevant local references. Use the fixed DONE summary for the evidence or BLOCKED question for an unmet standard. The coordinator puts the table in the pull request. Omit the rest of the worker rules, "Finish", `worker_done` and Orca commands. The coordinator reads its final message and hands its change off (`2026-12-11-codex-handoff.sh`).

Notes on the sections:
- The decision line goes in only when the task adds a decisions-log row. The coordinator runs `reserve-decision <session>` right after the session's `reserve`, and puts the number into the spec the worker is started with (a queue file written earlier says `<n>` until then), and once more for each `new-dec-n` a worker reports, before merging (the zeroe-ledger skill's "Decision numbers"). Never hand a decision number out by hand: two pull requests both took 102 that way (W0-11).
- "Ledger" goes into every spec for a Ledger repo (decision 71). Its queue file's header gives `branch: <item>/<slug>`, for example `branch: KIT-26/one-ledger`; coordinate step g reserves the session from it before it makes the workspace, and uses the reserved `session-NN-<item>-<slug>` branch. A `branch:` that already names a `session-NN-...` branch is used as it is. The "Finish" list stays the same: the worker rules and this section carry the open and close lines.
- "Check it yourself:" stands alone on its line, followed straight away by one code block of commands, one per line. `run-checks.sh` reads only that block, so put the test counts and any notes after it, never inside it.
- A command that needs the network (such as `gh`) ends in `# needs network`. The trial merge's sandbox has no network, not even localhost, so it does not run that command: it counts it as passed only when CI passed on the pull request's head (KIT-540).
- "Check it yourself" names only the tests the task touches (KIT-51). A slow test goes in only when the task changes one of its files; otherwise leave it out and say so after the block ("Do not run <test>: this task does not touch its files"). Tests run once (decision 99). Workers run targeted tests and the kit share scan. CI runs the full suite on Linux. The coordinator rechecks CI on the current head after `worker_done`. Run trial merges only on request. Use `2026-12-12-full-check.sh` for a full Mac pass. Add a slow test here when it exceeds about five minutes.

  | Slow test | About | Its files: name it only when the task changes one of these |
  |---|---|---|
  | `hooks/2026-12-08-test-codex-execpolicy.sh` | 38 minutes | `hooks/2026-12-08-codex-execpolicy.rules`, `hooks/2026-12-08-test-codex-execpolicy.sh`, `skills/coordinate/2026-12-08-codex-control.sh`, `skills/coordinate/2026-12-08-usage.py` |
- A fix round's spec lists only blocking findings, under the good-enough bar (decision 99): a finding blocks only if it lets something unsafe through in realistic use, breaks what the task must do, or fails a test. Notes go to the open items, not into the spec.
- "Files you may change" agrees with the header's `files:`. The round holds a task whose listed file is not in `origin/main` unless it is marked `(new)` or written as a folder.
- Before writing the file list, grep the repo for the text or fact the task changes, and add each test that pins it and each doc that states it, so the worker neither changes a file outside its list nor leaves a stale doc (KIT-582). In "Files you may change", put `(only where it states the change)` after a file named only for that: the worker changes it only where a check or a sentence in it states the changed thing. The header's `files:` lists such a file as a plain path, since the round reads no mark there but `(new)`.
- A confirmed bug (a client's report or a bug issue, `.github/ISSUE_TEMPLATE/bug.md` in a project repo) becomes a task like any other, and item 1 of its "What to change" is a test that fails because of the bug. A hotfix is no shortcut: it still goes through a pull request into `main`, then a release into `prod` by a person.
- "Finish" is always the last section, and step 5 is always `worker_done`. A worker that ends its turn without it leaves the coordinator waiting. The worker rules the round adds come after "Finish" in the file the worker gets; they do not replace it.
