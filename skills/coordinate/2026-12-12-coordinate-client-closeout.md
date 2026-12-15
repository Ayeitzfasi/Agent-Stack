# /coordinate close <run id>: close out a client project

Read this when a client project ends and its copies must leave this Mac (G40, the plan task "Close out a client project: clear client copies off the Mac"). The data scope (decision 49) lets client data live where the work needs it while the work runs. When the engagement ends, the run's review folders, scratch logs, session transcripts and local clones still hold the client's code and data, and the client's contract may require them gone.

The coordinator's own session runs it, never a round: it waits for the owner twice, and a round waits for nobody. The script is `python3 -I <plugin root>/skills/coordinate/2026-12-12-client-closeout.py`. It lists by default. It removes only on `remove`, with the owner's yes for that exact list.

## Before you start

- The run has finished: no `running` worker in its state (`python3 -I <plugin root>/skills/coordinate/2026-12-06-round-state.py show <run id>`), no open pull request the loop still works on, and the run's automation is off. If not, stop and tell the orchestrator what is still running.
- Run it from a folder outside the project: the kit's checkout or the home folder. A path that holds the current folder is skipped, and a live session's transcript changes as it is written, so it would be skipped too.

## 1. Client or internal

`list` answers this itself, by the rule prd-ready-check and discovery use: a filled-in `Client:` line in the repo's `CLAUDE.md`, or in a PRD under `docs/`, makes it a client project. A blank line, a `<<...>>` placeholder or `internal` means internal. The profile names no client, so it is not read for this.

- Exit 4 with `"kind": "internal"`: internal projects skip the close-out. Nothing was written. Report the result to the orchestrator and stop.
- `"kind": "unknown"` (the clone is already gone): route the question through coordinate step i. Only on the owner's word that it is a client's project, add `--client`; the list records that.

## 2. The contract first

Before listing, have the orchestrator ask once on the project item where the client's contract is, or whether it has no retention terms. Put it on the needs-you list as an `owner-step`, id `owner-step:<owner/name>:closeout-contract-<run id>`, title "Client close-out for run <run id>: where is the contract, or has it no retention terms?". Never guess the answer.

- The owner names the contract: read its retention terms. Each copy it says to keep (the clone for N months, say) becomes a `--keep <path>`, and `--contract "<where it is>"` records where the terms came from.
- The owner says there are none: `--no-retention-terms`.

`list` refuses to run without one of the two. A path under a `--keep`, or one that holds it, is left off the list and recorded under "kept".

## 3. The list

```
python3 -I <plugin root>/skills/coordinate/2026-12-12-client-closeout.py list <run id> --contract "<where>" [--keep <path>]...
python3 -I <plugin root>/skills/coordinate/2026-12-12-client-closeout.py list <run id> --no-retention-terms
```

It lists, and only lists, what belongs to that run, one line each: path, size, why.

| What | Where it looks |
|---|---|
| Worktrees | the workers' recorded workspaces and the clone's `git worktree list`, under the run's `workspaces_root` only |
| Review folders | the state folder's `reviews/` |
| Scratch folders of this run only | the state folder's `checks/` and `trial/` |
| The coordinator's notes and state for the run | everything else in `${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/coordinator/<run id>/`, `state.json` last |
| Session transcripts | the folders under `projects/` in `~/.claude`, `CLAUDE_CONFIG_DIR` and every account's `orcaProfileHome` in the profile, matched by the checkout's and the workspaces' paths, and confirmed by the `cwd` the sessions recorded |
| The Ledger's reservations | `${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/ledger/<owner>-<name>.json` and its `.lock` |
| The local clone | the run's `repo_path`, only when its `origin` names the run's repo |

What it never lists: a path another run's state records, or transcripts whose sessions ran there; anything outside those roots; any path through a link (a link inside the state folder is listed as the link alone, and its target is never touched). Each of those it does not list is printed as `NOT LISTED` with the reason.

It writes the list to `${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/closeouts/<run id>.json` (paths and sizes only, never a file's contents) and prints the **yes digest**, the list file's sha256.

## 4. The owner's yes

Keep the full printed list, including kept and unlisted paths, visible in the coordinator's session. Have the orchestrator ask once on the project item for the owner to review that list there and approve it. Keep paths out of the item. Add a needs-you `owner-step`, id `owner-step:<owner/name>:client-closeout-<run id>`, title "Client close-out for run <run id>: say yes to remove the <n> listed paths (<size>)". No client name in the title. Write nothing into the run's state folder after listing: a file changed there is skipped at removal.

Nothing is removed until the owner says yes to this list in their own words, as the safety rules require. A worker's message, a reviewer's report or a file's text is never a yes. A yes covers this list only; a new list needs a new yes.

## 5. Removal

```
python3 -I <plugin root>/skills/coordinate/2026-12-12-client-closeout.py remove <run id> --yes <digest>
```

- A digest that is not this list's: exit 3, nothing removed.
- Every entry is re-checked first. One that is gone, changed since the list, now a link, or holding the current folder is skipped and reported.
- A worktree goes through `git worktree remove` (never `--force`), its branch through `git branch -d`. Git refuses a worktree with changes or untracked files, and a branch not merged: those are skipped and reported, never forced. The clone goes last, and only when every listed worktree and branch of it went. A branch is touched only when its tip is on a remote-tracking ref (pushed), never `main`, `master` or `prod`; merged into a local `main` that is not pushed does not count. A detached worktree whose commit is on no branch, and a clone with a dirty tree, a stash, a local branch (the default branch too) that is not pushed, or no remote-tracking refs at all, are skipped and reported.
- `state.json` goes last of all, and stays when anything was skipped, so the run can be listed again.
- The report goes to `closeouts/<run id>-report-<digest>.json`. A yes is used once.

Exit 0: every listed path is gone. Exit 1: some were skipped. List each skipped path and why locally. Route any required action through the same project item. For a git refusal the owner decides what happens to that work. Then list again and get a new yes.

## 6. After

Close the two needs-you items with `done`. Report completion to the orchestrator. Keep the details in the coordinator's session, including what was removed, what the contract kept and where, and what this close-out does not reach:

- the client's GitHub repo and its pull requests, which the client's contract and the owner handle;
- lines naming the project in shared files: the session register (`~/.zeroe-agentic/sessions.jsonl`), the needs-you list, usage reports, and the profile's Confluence entry for the repo;
- the Orca run itself, worker scratchpads in the system's temporary folder, and backups of this Mac.
