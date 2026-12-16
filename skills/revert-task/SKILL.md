---
name: revert-task
description: Undo a task that is merged into main, through a revert pull request that goes through the normal CI and merge steps, then undo its Ledger entries and its plan tick. Use when someone types /revert-task, or asks in plain words to undo, revert, roll back or reverse a merged task or pull request, such as "undo pull request 52", "that change broke things, take it out" or "put it back how it was before that merge". Not for a release to prod. Undoing a release is the rollback runbook, which only a person runs.
argument-hint: "<pull request> | short"
---
# /revert-task

Set `KIT` in each command to the absolute folder two levels above this skill’s directory (`$KIT/skills/revert-task/SKILL.md`).

## Options

Run bare, or with an option this skill does not know, it shows this table and asks which.

| Option | What it does |
|---|---|
| `<pull request>` | Undo that merged pull request: a number (`52`, `#52`) or its URL. |
| `short` | Same result, tables only, no teaching. |

Plain words work too: "undo pull request 52" is `/revert-task 52`.

The owner can reverse any merge (decisions 23 and 36). This skill is how. It never changes `main` directly: it makes a **revert**, a new commit that takes the task's changes back out, on its own branch, and opens a pull request for it. In the loop, the coordinator uses the same CI and merge check as for any other pull request. The history keeps both the task and its undoing, so nothing is lost and the revert itself can be undone later.

`short` (decision 88): the same steps and stops, tables only.

## Not this: undoing a release

A release is `main` merged into `prod`, which puts code live. Undoing it is the rollback runbook, `docs/runbooks/rollback.md` in a project made from the starter template. Only a person runs it. Workers, coordinators and hands-on sessions under core rule 8 may open or refresh one release pull request from `main` into `prod`. Only a person merges it. Agents never merge it, enable auto-merge, push to `prod` or deploy. If the pull request asked for went into `prod`, the helper refuses and names the runbook. Say so to the person and stop.

A task merged into `main` but not yet released is this skill. A task already released needs both: the person's rollback for `prod`, then this skill for `main`, so the next release does not bring it back (the runbook's last step).

## Who runs it

- **In the loop**: the owner asks the coordinator. The coordinator starts a worker with this skill and the pull request's number, so the revert goes through CI and merge-check like any other change. The worker stops at its open pull request.
- **Outside the loop**: the person runs it in a checkout of the repo. With no coordinator run, a hands-on session follows core rule 8.

The revert is not a Ledger session: its branch is `revert-<number>-<slug>`, not `session-NN-...`, and it writes no brief. Its record is the line it adds to the original close-out and the reconcile after it merges (session 75, decision `new-oq-1`).

## The helper

```sh
RT="${KIT}/skills/revert-task/2026-12-12-revert-task.py"
python3 -I "$RT" check  <pull request>   # find and check the merge commit; changes nothing
python3 -I "$RT" revert <pull request>   # branch from origin/main, git revert -m 1, commit
```

It reads the pull request with `gh pr view`. It exits 0 when done, 2 when it refuses (the reason on stderr after `REFUSED:`) and 3 on a conflict (the files after `CONFLICT:`). Never work around a refusal. Its test is `2026-12-12-test-revert-task.sh` beside it: a throwaway repo, no network.

## Steps

1. **Fetch.** `git fetch origin main`, so the merge commit and the newest `main` are here.
2. **Check.** `python3 -I "$RT" check <pull request>`. It refuses when the pull request:
   - is not merged (to drop an open one, close it instead);
   - went into `prod` (the rollback runbook, above) or anything but `main`;
   - has no merge commit, or one that is not on `origin/main`;
   - was merged as a squash or rebase, so its commit has one parent, not two. The kit merges with merge commits, so this is unusual: stop and ask;
   - is reverted already, or a branch for its revert exists already.
   On a refusal, tell the person the reason and stop.
3. **Revert.** On a clean working tree, `python3 -I "$RT" revert <pull request>`. It makes the branch `revert-<number>-<slug>` from `origin/main`, runs `git revert -m 1 <merge commit>`, and commits it as `Revert: <original title>`, its body naming the merge commit and the pull request. `-m 1` means "undo what this merge brought into `main`", measured against `main` as it was just before the merge.
   - **If the merge added a Ledger brief and close-out**, a second commit puts both back as they were merged, because briefs and close-outs are append-only, and adds a `**Reverted** (<date>)` line to the close-out. The revert commit itself stays the exact reverse of the merge (decision `new-oq-2`).
   - **On a conflict (exit 3)**: a later merge changed the same lines. The helper aborts the revert and leaves the branch clean at `origin/main`. **Stop.** Report the files it names, and ask the coordinator (in the loop, orchestration `ask`) or the person what to do: undo the later task first, revert by hand with their yes, or leave it. Never resolve it by guessing, never force, never push `main`.
4. **Un-tick the plan.** If the repo has a plan and the task's line is still ticked after the revert (the tick came in a later commit), find it: its `Done` line names the session or the pull request. Change `### [x]` to `### [ ]` and add one line under the Done line: `Reverted <date> by "Revert: <title>"; the Done line above is history.` Commit it alone on the revert branch: `Un-tick "<task title>" after its revert`. If the revert already un-ticked it, there is nothing to do.
5. **Open the pull request.** Push the revert branch and run `gh pr create --base main --title "Revert: <original title>"`. The description names the original pull request and its merge commit, says why it is undone (the person's words), lists the commits (revert, Ledger files, plan), and says that the Ledger entries are undone by a reconcile after this merges. In the loop, the worker stops here. The coordinator uses a merge commit after green CI and merge-check (decision 115), one merge at a time (decision 75). Without a coordinator run, follow core rule 8.
6. **After the merge: the Ledger.** If the original was a Ledger session, the coordinator starts a reconcile worker, as `/zeroe-ledger reconcile` describes, with a spec that names the revert: `revert of session NN (merge <original merge commit>), reverted by <revert merge commit>`. The reconcile worker works from the original close-out's "For the reconcile" and touches only the shared files:
   - each scoreboard node it set goes back to its status before (from the scoreboard at the original merge's first parent), with Notes `Reverted by PR #m, merge commit <sha>`;
   - each open item it resolved goes back to open, with a line saying why; each item it minted is marked `Withdrawn (session NN reverted)`, keeping its ID;
   - decisions, variances and bugs it logged stay, with a line saying the session was reverted. IDs are never reused, and the session counter never goes down.
   The helper's own `reconcile <NN> <merge commit>` refuses a revert (the revert merge holds no new close-out), so the worker does not run it for this; that is expected (decision `new-oq-3`). If the original was never reconciled, the reconcile only notes the revert.
7. **Clean up** the revert branch and workspace after the merge, as for any task (`docs/2026-12-06-agentic-loop.md`).

## Rules

- Never push to `prod`. The revert reaches `main` only through its pull request.
- Never force: no `--force`, no history rewrite, no conflict resolved by guessing.
- Never touch `prod` or a release. That is the person's rollback runbook.
- One revert per pull request asked for. To undo several tasks, newest first, each its own pull request.
