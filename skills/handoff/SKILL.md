---
name: handoff
argument-hint: "write | pick-up | coordinator-restart | short"
description: Write or pick up a handoff note so the next session carries on where this one stopped. Use when someone working in a repo says "write a handoff", "I'm stopping for today, save where we are" or "pick up where the last session left off". Use before ending a session, when blocked, when passing a task to another agent, or when a project changes owner. Also use at the start of any session that finds a handoff note, and when the coordinator's own session restarts for the next Ledger session (mode "coordinator restart"). Not for handing over client or business work outside a repo, which is the work-handoff skill.
---
## Options

Run bare, or with an option this skill does not know, it shows this table and asks which.

| Option | What it does |
|---|---|
| `pick-up` | Read the supplied note or the newest one for this branch, if present. |
| `pick-up` | Read the newest note and carry on from it. |
| `coordinator-restart` | The coordinator's own restart for the next Ledger session. |
| `short` | Same result, tables only, no teaching. |

Write for a reader who knows nothing about this work. They cannot ask you questions.

This skill has two modes:
- **Task note**: a note for one task or one project, in the repo's `handoffs/` folder ("Writing a handoff" and "Picking up a handoff" below). Use it when work needs to continue in another session.
- **Coordinator restart**: the long coordinator session starts afresh once its history passes about 300k tokens (decision 99), with a note in the run's state folder that is only an index ("Mode: coordinator restart" below). Only the coordinator's own session uses it.

# Mode: task note

## Writing a handoff

1. Choose the scope: one task, or the whole project.
2. Bring the work to a clean stopping point. Commit and push what works. Never hand off uncommitted changes without saying so.
3. Write the note with these sections, in this order:
   - Goal: what this work is for, with links to the PRD and the issue.
   - State: branch, last commit, pull request link, and whether tests and the build pass right now.
   - Done: what is finished and verified. Say how each item was verified.
   - Not done: what remains, in the order to do it.
   - Next step: the single first action for the reader.
   - Decisions: choices made and why, so they are not reopened by accident.
   - Tried and failed: approaches that did not work, with the error or reason.
   - Blocked on: anything waiting on a person, with who and since when.
   - Unverified: anything you believe but did not check. Label every assumption.
   - Where things are: files that matter, commands to run, where secrets live. Never the secrets themselves.
   - Where this reader works: only what you know differs for them. Leave out a point that does not apply, and the section if none does.
     - Environment: what differs between this machine and CI, such as the OS version, when anything measured or tested depends on it.
     - What they cannot do here: for example, a worker cannot launch the app or use Orca's computer-use commands. Say where those checks go instead.
     - Goals that pull against each other: say which one wins, or which option meets both.
     - Steps their rules forbid: if a suggested step needs something the reader may not use, such as subagents in a full `/review`, say what to do instead.
4. For a whole-project handoff, add: the customer's context graph and how to query it, open commitments to the customer, the people involved and their roles, every open pull request, and access the new owner needs to request.
5. Create `handoffs/` on demand. Save it as handoffs/YYYY-MM-DD-branch-name.md for a task, or handoffs/YYYY-MM-DD-project.md for a project. Commit it on your own branch and push it. A worker's note under `handoffs/` is always within its task's files.
6. Say where the note is. A worker names the note's path in its pull request description and in its `worker_done` report, or in its orchestration `ask` if it stopped before `worker_done`. A worker never comments on a pull request: only the coordinator's own session posts comments. Publish a person handoff to Confluence only if the project opted in. Logging an event waits for the context graph; until it exists, log nothing.
7. If Ledger is in use, close the Ledger session.

## Picking up a handoff

1. Read the supplied note or the newest handoff for your branch. If neither exists, follow project startup rules. In Agent-Stack start at [status](../../docs/KIT_BUILD_STATUS.md) and the [queue](../../KIT_OPEN_ITEMS.md).
2. Do not trust it. Check the state yourself: pull the branch, confirm the last commit, run the tests and the build.
3. If what you find differs from the note, work from what you found, and say so in the note you write next. A worker also says so to the coordinator in an orchestration `ask`.
4. Re-check every item under Unverified before relying on it.
5. Do not retry anything under Tried and failed unless you have a new reason.
6. If Ledger is in use, open a Ledger session. Then start at Next step.
7. When the task merges, delete its task-level note in the same pull request. Project-level notes stay.

# Mode: coordinator restart

The terminal steps below are for the bound coordinator only. The orchestrator requests a handover through the run. After a Mac restart or confirmed exit follow [project recovery](../../docs/2026-12-06-agentic-loop.md#start-or-recover-a-coordinator) in the same main checkout. Never bind the orchestrator chat.

## The coordinator's session: a fresh session at about 300k tokens

This part is not a round's: a `/coordinate` round is a fresh session already: it never runs `check`, and it binds itself only through its own step a. This is the long coordinator session: the one bound to the run, which handles waiting pull requests, plans tasks and reports to the orchestrator. Its context grows with every turn, and every call reads all of it again (G56). So it does not live for a day: it starts afresh once its history passes about 300k tokens, and a handoff note carries the run across (decisions 65 (d), 72 (1) and 99). This replaces the old restart every few hours or once its chat passed about 120k. `<plugin root>`, the steps (a to j) and the state folder are the coordinate skill's (`skills/coordinate/SKILL.md`); write every command out in full, as its "The tools" says.

**Which account.** With more than one account in the profile, the coordinator prefers the worker account when it has the five points of room in step 2, so the home account's usage stays for the owner's own work (decision 94, revising decision 77's "the home account keeps the coordinator"). Connector work, such as the Confluence sync, runs as short helpers on the home account (the coordinate skill's `2026-12-12-coordinator-session.md`, "The Confluence pages, after every merge"). Step 2 below picks the account from the profile; no path or account name is written into a command by hand. With one account, nothing changes: the coordinator starts plain `claude`.

**While it runs.** Hand long reads to a helper subagent, such as a whole diff, a long log or a file of several hundred lines, and keep only its answer. Aim for an average context under 120k per call (decision 72 (1)). Start with `--autocompact 500k` (decision 65 (d)). The owner's own long questions, such as a walkthrough or an explainer, go to a separate session of theirs, not the coordinator's tab.

**When to restart** (decision 99, revising decision 93, which refined decision 65 (d)). At the first clean point after one trigger:
- **(b) the session's history passes about 300k tokens**, read from the status line or the session's token count.

A finished Ledger session is no longer a trigger (decision 99 dropped it): the coordinator keeps going after a merge until its history passes about 300k tokens.

A clean point is one with no merge, review or reconcile mid-step. `--autocompact 500k` is only a backstop: if it ever fires, a restart was missed; log it as a gap in the round log and the next handoff note. Workers keep a fresh session per task, with `--autocompact 300k` as their backstop (the owner, 12 Dec 2026). Before the restart, make sure no round holds the lock (`python3 -I <plugin root>/skills/coordinate/2026-12-06-round-state.py get <run id> lock` prints `null`), so the new session does not start in the middle of one.

**The hand-back at 98%** (decision 94). When the worker account reaches its limit while the coordinator runs on it (98% or more, session or weekly, whichever is higher: the profile's `limits.workerStart`, decision 77), the coordinator restarts by these same steps at the next clean point, and step 2 then picks the home account if it has room. The coordinator on the home account moves the role back the same way once the worker account's reset has passed and step 2 picks it again; it checks at its next clean point after the `soonest_reset` that `pick` printed for the worker account.

**1. Write the run's handoff note**, with this skill, to `<state folder>/handoffs/<YYYY-MM-DD-HHMM>-coordinator.md` (UTC time; the folder sits beside `rounds/`). The note is only an index: every line points at the file, the GitHub page or the Orca record that holds the fact, and copies nothing that lives there. It lists:

- the open pull requests: URL, full head commit, CI status and any requested review, and the state's status;
- the running and idle workers: dispatch id, task id, branch, terminal handle and workspace;
- the queue: the files in `queue/`, in order;
- the follow-ups: the open lines of `followups.md` it has not planned yet, by pull request;
- the open needs-you ids and the orchestrator's handover request id and verified project route, if any,
- the watchers and Monitors it ran, each as its full command, script by its full path, for example `<plugin root>/skills/watch-workers/2026-12-06-watch-workers.sh --watch --run <run id>`, never by a short name such as `watch-workers.sh` (W0-6);
- the successor's tab: its handle, added after the start by the successor from Orca, for the record only,
- anything half done: what, which file or pull request, and the next action. If nothing is, say so.

Fill it from `python3 -I <plugin root>/skills/coordinate/2026-12-06-round-state.py open-items <run id>`, which prints the state's side of each list and Orca's and GitHub's, and resolve or name every difference it prints first. The terminal handles come from `orca orchestration worker-list --run <run id> --json`.

**2. Stop, then start the successor already bound** (decision 100, KIT-136). The new tab binds itself to the run in its own shell before the agent starts in it, so nobody types a bind. That bind fences this session at once: from then on it may not merge, comment, start a worker or type into another tab. Check capacity first. If held, keep the incumbent running.

**Claude account selection.** Before picking, run `read-screen --account '<account>' --workspace "<main checkout>"` for each worker account as in [usage-limits step a](../coordinate/2026-12-12-coordinate-usage-limits.md#step-a-more-than-one-account). Then run `python3 -I <plugin root>/skills/coordinate/2026-12-08-usage.py pick --kind coordinator --run <run id> --workspace "<main checkout>"`. Use the returned account only on `start-claude`. It needs at least five percentage points below its configured start limit on the session or weekly figure, whichever is higher. Prefer a worker account, then home. On a failed read, `read-first` or hold, defer the launch and report the reason. Never assume an unread account has room.

So before the start, in this order:

- stop its loop: end its `/loop`, cancel its scheduled wakeups and stop its monitors;
- make sure nothing of its own still runs: no background job, helper or reviewer it started;
- make sure no round holds the lock (above);
- write the note (step 1), and know its full path.

For Codex, let Orca supply the account and print the command that includes `--dangerously-bypass-approvals-and-sandbox` with `python3 -I <plugin root>/skills/coordinate/2026-12-08-usage.py start-terminal --coordinator --agent codex --bind <run id> --note "<note path>" --workspace "<main checkout>" --title coordinator`.

For Claude, pass the chosen account to the same builder (W0-15):

```sh
python3 -I <plugin root>/skills/coordinate/2026-12-08-usage.py start-terminal --account '<account>' --workspace <main checkout> --title coordinator --coordinator --bind <run id> --note <note path>
```

It opens nothing. It prints one line, the whole handover command. For Claude it looks like this:

```sh
orca terminal create --worktree "path:<main checkout>" --title coordinator --json --command "orca orchestration run-use --id <run id> && CLAUDE_CONFIG_DIR='<the account's orcaProfileHome>' claude --model claude-opus-5-5 --effort high --autocompact 500k --dangerously-skip-permissions --settings <kit folder>/coordinator-settings.json 'You are the coordinator of run <run id>. Pick up the handoff note <note path> with the handoff skill, mode coordinator restart.'"
```

Start the successor by running that printed line, copied out in full as the whole command: no variable, no wrapper, nothing before or after it.

- The Claude start is the coordinator's: its model and effort (decision 56), `--autocompact 500k`, bypass with the coordinator's settings file (decision 117, the kit folder is `~/.zeroe-agentic/`, or the folder `ZEROE_AGENTIC_DIR` names). The builder fills the account's config folder and the kit folder from the profile, so no path is looked up by hand.
- **One account in the profile**, or the home account picked: leave out `CLAUDE_CONFIG_DIR='...' `. The builder does it itself; with one account, `--account` may be left out.
- The first prompt is the quoted text at the end. It holds no quote mark, and the builder refuses a note path with a quote or a shell sign such as `(` or `)`. It names the run id and the note's path.
- `&&` starts the session only after the bind succeeds. For a Codex successor, use the same `run-use` prefix and first prompt from the printed command.

The chosen account's config folder is its `orcaProfileHome` in the profile (`python3 -I <plugin root>/skills/coordinate/2026-12-11-profile.py get accounts`); the home account takes none. No `--strict-mcp-config`, so a coordinator on the home account keeps its connectors. Never `orca account select`: it moves every running session.

**After the start**, read the settled tab with `orca terminal read --terminal <handle> --screen --json`. Leave trust or hook review open. For an owner prompt the orchestrator checks the successor tab and asks once on the existing **Needs you** item with the workspace, tab and exact choice, never also in chat. Never answer or retry a waiting prompt. Check `orca orchestration run-current --json` in the outgoing tab. Once unbound, go to step 4. Never reply to the handover request from the old tab after the bind.

**If it fails** (the fallback). Use this fallback only while this session still holds the run. The create fails, the tab shows a shell prompt or an error and no session (the bind failed, so `&&` stopped the start), or this session's `run-current` still shows the run five minutes after the start: then this session is still the coordinator. Read the tab (`orca terminal read --terminal <new handle>`), close it (`orca terminal close --terminal <new handle>`), log what it showed in the round log and the next note, and report the failure to the orchestrator. Then either try again once, or for Claude start without the bind (omit `orca orchestration run-use --id <run id> && `) and have the orchestrator request a manual bind on the item. **Where to type it** (W0-9): in the new `coordinator` tab, at Claude's own input line (the prompt where they would type to Claude, not a shell prompt and not another tab), as one line starting with `!`: `! orca orchestration run-use --id <run id>`. Typed anywhere else, it arrives as chat text and binds nothing. Never `--takeover-legacy` and never `run-use --from` another tab.

If a session still runs a guard from before the bound start and that guard refuses the command, it uses the fallback above for that one restart. The same holds once after any later guard change to the handover rules if the running session still enforces the previous version.

**3. The fresh session's first steps** (decision 115)

1. Read the note its first prompt named, or the newest in `<state folder>/handoffs/`.
2. Verify `orca orchestration run-current --json` matches the saved run. After comparing the sources below, process mail through coordinate steps a–b under the round lock, using the saved cursor. Never consume mail on a mismatch.
3. Compare the note against the sources: `python3 -I <plugin root>/skills/coordinate/2026-12-06-round-state.py open-items <run id>` (the state, the queue, `running-dispatches.txt`, Orca's worker list and GitHub's open pull requests, and the differences between them), `orca orchestration worker-list --run <run id> --json`, and `gh pr list --repo <owner/name> --state open`. Compare the checkout's origin with the repo in `open-items` (also available from `python3 -I <plugin root>/skills/coordinate/2026-12-06-round-state.py get <run id> repo`). If the repo differs, report the mismatch and do not run a round on the wrong repo. Report every difference: an item in the note the sources do not show, one the sources show that the note misses, a head commit that moved. Work from the sources, not the note, and say so in the next note.

For a requested handover, the verified successor reports completion once to the orchestrator with `orca orchestration reply --id <handover message id> --body-file <file>` on the saved route. Include the run, tab and account. Record delivery before resuming. Skip this reply for a self-initiated restart.

**4. The outgoing coordinator closes itself** (decisions 95 and 100). The only condition is that its own `orca orchestration run-current --json` shows no run. No owner confirmation or reply is needed. If `run-current` still shows the run, it never closes itself. A failed read proves nothing.

Then, as its very last action, it closes its own tab: `orca terminal close --terminal <its own handle>`. Use only the handle Orca provides for this session, never one found by title in `orca terminal list`. If unavailable, leave the tab open.

The typed bind, `! orca orchestration run-use --id <run id>` by the owner, stays only as the fallback: for a session `/restore-sessions` reopened, for a coordinator that died without handing over, and when the handover in step 2 fails. He types it in that session's tab, at Claude's own input line, as one line starting with `!`.

The live check, a real restart that then merges the next passing pull request, is the coordinator's own, the first time after this section merges; the plan tasks "Start the coordinator fresh for each Ledger session, from a handoff note" and "Put the coordinator handover into the rules" say so. A real restart onto the worker account, and a real home-account Confluence sync from it, are the coordinator's live check for the plan task "Run the coordinator on the worker account, with connector helpers on the home account", after it merges.

# Rules
- One note per handoff. A newer note replaces an older one for the same branch.
- Facts about the customer belong in the context graph, not in the note. Link to them.
- If you cannot reach a clean stopping point, say exactly what is half-done and which files are affected.
- The coordinator's note at its restart, at about 300k tokens (decision 99), follows "Mode: coordinator restart" above: it is only an index to the files, GitHub and Orca, it goes in the run's state folder (`handoffs/` beside `rounds/`), not in the repo, and the fresh session is bound to the run before it acts: its tab binds itself as it opens (step 2, decision 100), and the owner's typed `! orca orchestration run-use --id <run id>`, in that tab at Claude's own input line, is only the fallback (step 3, item 3).
