---
name: zeroe-ledger
description: Keep the loop's record of each task, a brief before the work and a close-out after it, in the Zeroe edition of Project Ledger, one Ledger session per task, for repos with .ledger/ledger.json. Use when someone says "reserve the next session for this task" or "reconcile the Zeroe Ledger after that merge". Use when someone types /zeroe-ledger or asks for the Zeroe Ledger by name; when the coordinator reserves a session number and branch before it makes a worker's workspace; when a worker on a session-NN branch opens or closes its Ledger session; when the coordinator, or a reconcile worker it started, reconciles merged sessions at batch end or daily; and for Ledger status, sync or digest in a repo that has moved to this edition. In a loop repo this edition is used by name, as the repo's CLAUDE.md says. Plain Ledger requests that do not name it, and plain /ledger, belong to Project Ledger, which stays on the owner's main account for their own work outside the loop (decision 80, revising decision 71).
argument-hint: analyze | bootstrap | reserve <item> <slug> | reserve-decision <session> | open | close | reconcile <session> <merge commit> | abandon <session> | status | sync | digest | short
---

# /zeroe-ledger — the Zeroe edition of Project Ledger

## Options

Run bare, or with an option this skill does not know, it shows this table and asks which. Inside the loop, the "Dispatch" section's rules for who runs which mode still apply.

| Option | What it does |
|---|---|
| `analyze` | Read-only survey before adopting Ledger. |
| `bootstrap` | Stand up Ledger in a repo that has none. |
| `reserve <item> <slug>` | Coordinator: next session number and branch. |
| `reserve-decision <session or branch>` | Coordinator: next decision number for a reserved task. |
| `open` / `close` | Worker: write the brief / the close-out. |
| `reconcile <session> <merge commit>` | Update shared files together at batch end or daily. |
| `abandon <session>` | Drop a task before merging. |
| `status` | Where are we. |
| `sync` / `digest` | Coordinator: publish the mirror / write a digest. |
| `short` | Same result, tables only, no teaching. |

You keep a project honest. Ledger is a small set of living files that answer "where are
we" without re-reading every commit. This edition comes from Project Ledger by Alfred
Intel, through the owner's My Ledger (see `ORIGIN.md`). It keeps upstream's discipline and
changes three things so the loop can run it with nobody watching:

1. **Session numbers are handed out ahead.** The coordinator reserves a number for each
   task before it makes the workspace, so tasks can run at the same time and each keeps
   its own session.
2. **The close is split in two.** The worker writes only its own brief and close-out, on
   its own branch. At batch end or daily, the reconcile updates the shared files for all merged sessions. A node is
   marked `Current` only then, so "Current once PR #n merges" goes away.
3. **Autonomy is on in the loop.** Unclear points are decided and written down, never
   asked (Zeroe decision 32). The destructive floor and honest status never lift.

Resolve the helper, templates, reference files, adapters and notifiers beside this loaded skill on either tool.
The method is in `reference/concept.md` and the two tiers in `reference/tiers.md`.

Two invariants are the whole point. Never break them:

1. **Status honesty.** Every capability carries an honest status. `Live`, `Current`,
   `Planned` and `Research` never blur. `Current` means merged, never "about to be".
   If a status is uncertain, mark it uncertain, never optimistic.
2. **Paired sessions.** Every session opens with a **brief** (one bounded goal, intent
   before code) and closes with a **close-out** (disposition, evidence, what's next).
   Briefs and close-outs are append-only once merged. The scoreboard and the queue
   change only at the reconcile.

---

## Who does what

| Who | Where | Modes |
|---|---|---|
| **Coordinator** (the project’s bound Codex or Claude session) | the repo's main checkout | `reserve`, `abandon`, `status`, `sync`, `digest`, `analyze`, `bootstrap`; starts the reconcile worker |
| **Worker** (an Orca orchestration worker on one task) | its own workspace, on branch `session-NN-<item>-<slug>` | `open`, `close` |
| **Reconcile worker** (one worker for a batch) | its own workspace, on branch `ledger-reconcile-NN` | `reconcile` |
| **A person outside the loop** | anywhere | any mode, the old interactive way |

Upstream's text says "the operator" and "the user". In this edition the operator of a
worker is its coordinator; the operator of the coordinator is the owner, the person who owns the loop; outside the loop it
is the person running the skill.

### Are you in the loop?

You are **in the loop** when your first prompt is an Orca orchestration Task with Task
and Dispatch IDs (a worker, including a reconcile worker), or when you are the
coordinator running its round. Otherwise a person is running you, and you are outside it.

In the loop:

- **Autonomy is the default.** Every session is opened `autonomous`. The coordinator
  authorized it when it started the session (Contract rule 6).
- **Never use AskUserQuestion**, and never stop to ask a person in the chat. Decide from
  the Task spec, the PRD, repo conventions and earlier decisions. Workers and coordinators
  resolve product and build questions from the project's own evidence. Write each
  decision down (see "Writing a decision down").
- **Still stop** for what autonomy never lifts: anything destructive or irreversible
  (Contract rule 2), a missing secret, credential or paid service, a release, spending,
  sign-ins, client data, machine permissions, a workflow change that merge-check routes
  to the owner, a decision the spec reserved for a person, a number collision, or
  a check that keeps failing. A worker
  raises it with its coordinator through Orca orchestration (`ask` or an escalation), as
  its worker rules say. The coordinator puts what only a person can do on the owner's list.
- **Honest status holds.** Never hide a skipped check, a shaky assumption or a gap.

Outside the loop the old way still works: stop and ask the person on real uncertainty,
show the brief for an eyeball pass, and treat `--autonomous` or "plow ahead" as opt-in.

### Writing a decision down

A decision the loop makes instead of asking is written in full: **the question, the
options, the choice, the reason, and how to undo it.** A worker writes it in its brief's
"Decisions and assumptions" or its close-out's "Decisions", with a label of its own
(`new-oq-1`). It never writes the open items itself. The reconcile copies it into the
open items as an `OQ-#` under "Decided by the project manager". The coordinator writes
its own decisions there through the next reconcile and lists all decisions, including
workers' decisions, in its next summary for the owner.

---

## The helper script

Set `KIT` to the absolute folder two levels above this loaded skill. Use the helper for session numbers and the counter.

```sh
ZL="$KIT/skills/zeroe-ledger/2026-12-06-zeroe-ledger.py"
python3 -I "$ZL" reserve <item> <slug>        # coordinator: next free number + branch name
python3 -I "$ZL" next <item> <slug>           # the same answer, recording nothing
python3 -I "$ZL" check-branch                 # worker: the number from its branch; refuses none
python3 -I "$ZL" reconcile <NN> <merge commit> # reconcile: check the merge, raise the counter
python3 -I "$ZL" next-id <KIND>               # next free EX-, OQ-, V-, VAR- or BUG- ID; records nothing
python3 -I "$ZL" mint <KIND>                  # reconcile: next-id's answer, recorded so it is never given twice
python3 -I "$ZL" reserve-decision <NN or branch> # coordinator: next decision number for a reserved task
python3 -I "$ZL" abandon <NN> --reason "..."  # coordinator: a task dropped before merging
python3 -I "$ZL" list                         # reservations, branches, merged but not reconciled
```

The helper exits 0 on success and 2 when it refuses; the reason is on
stderr after `REFUSED:`. Never work around a refusal. A git call that takes longer than 30
seconds counts as a failure; on a slow network, set `ZEROE_LEDGER_GIT_TIMEOUT` to more
seconds (a number up to 600; anything else falls back to 30). Its own test is
`2026-12-06-test-zeroe-ledger.sh` beside it.

It keeps the coordinator's reservations in `~/.zeroe-agentic/ledger/<owner>-<repo>.json`
(or under `$ZEROE_AGENTIC_DIR` when that is set, the same folder override the session
register and `restore-sessions` use), outside every repo. It makes that folder the way
they do: private to this Mac's user (mode 700). `reserve`, `next`, `check-branch`,
`abandon` and `list` write nothing in the repo. Only `reconcile` writes in the repo, and
only `.ledger/ledger.json`. It refuses if `.ledger` or that file is a symlink, or leads
outside the repo.

**Reservations are kept per Mac.** The file lives on the Mac that ran `reserve`. A second
Mac sees those numbers only once their branches are pushed, so two coordinators on two
Macs must never reserve for the same repo at the same time: they could both get the same
number. This is a known limit until each repo has one coordinator. The other Mac's work
is still counted through its pushed branches and `main`.

**`reconcile` and `mint` also write outside the repo**, in the same file: `reconcile`
marks the session's reservation as reconciled, and `mint` records each ID it gives out.
`reserve-decision` records a decision number there too. So the reconcile worker writes under
`~/.zeroe-agentic/ledger/`, an exception to the worker rule "nothing outside the repo".
It is allowed because that file is the ledger's own record of numbers handed out: it is
not machine setup, it holds no secret, and without the mark `abandon` could later drop a
session that already merged. The reconcile worker touches nothing else outside the repo.

If there is no shell (an eval, for example), work the number out by the same rule from
the files you can see, and say plainly that the script did not check it.

---

## The artifacts

The **Tier** column marks what `bootstrap` scaffolds (`both`, or `full` only). The
**Written by** column is new in this edition.

| Artifact | File | Job | Tier | Written by | IDs |
|---|---|---|---|---|---|
| **Contract** | `<PREFIX>-CONTRACT.md` (repo root) | rules of engagement for any agent | both | bootstrap; amend-only, and a change is merged only after green CI and merge-check (decision 115) | dated amendments |
| **Frame** | `<PREFIX>-OVERVIEW.md` (repo root) | what and why | full | rare edits | — |
| **Scoreboard** | `docs/<PREFIX>_BUILD_STATUS.md` | where are we, node by node | both | **reconcile only** | status labels |
| **Queue** | `<PREFIX>_OPEN_ITEMS.md` (repo root) | what's next, decisions, resolved trail | both | **reconcile only** | `<X>-#`, `OQ-#` |
| **Variance** | `<PREFIX>_VARIANCE_LOG.md` (repo root) | what diverged | full | **reconcile only** | `V-#`, `VAR-#` |
| **Bugs Log** | `docs/bugs/bugs_log.md` | defects found and fixed | full | **reconcile only** | `BUG-#` |
| **Runbook** | `docs/deploy/deploy_runbook.md` | deploy, access, roll back | full | the session whose work changes it, on its branch | — |
| **Testing** | `docs/testing/testing_procedure.md` | how to run the tests | full | the session whose work changes it | — |
| **Research** | `docs/research/` (folder and index) | deep-dives | full | the session that adds research | — |
| **Journal** | `docs/briefs/BRIEF-session-NN-*.md` and `SESSION-NN-close-out.md` | one task's intent and outcome | full | **that task's worker only** | session NN |
| **Digest** | `docs/digests/digest-<START>_to_<END>.md` | summary for a time window | full, on demand | coordinator | window dates |
| **Index** | `README.md` "Where are we?" block | the front door | both | bootstrap | — |
| **Sync map** | `.ledger/ledger.json` | config, tier, counter, mirror | both | bootstrap; **the counter by `reconcile` only** | — |

The **shared files** are the scoreboard, the queue, the variance log, the bugs log and
`.ledger/ledger.json`. A worker never touches them. `<PREFIX>` is the project's short
slug in capitals (for example `EXAMPLE`). Templates use `{{TOKEN}}`; this file uses
`<TOKEN>`. They are the same variables.

---

## Dispatch

Read what follows `/zeroe-ledger`:

- `analyze` (or `bootstrap --dry-run`) → **analyze** (read-only)
- `bootstrap` → **bootstrap**
- `reserve <item> <slug>` → **reserve** (coordinator)
- `reserve-decision <session or branch>` → **reserve**, "Decision numbers" (coordinator)
- `abandon <session>` → **abandon** (coordinator)
- `open` → **open** (worker, on its branch)
- `close` → **close** (worker, on its branch)
- `reconcile <session> <merge commit>` (several pairs allowed) → **reconcile**
- `status`, nothing, or "where are we" → **status**
- `sync` → **sync** (coordinator)
- `digest [--since <when>] [--to <when>]` → **digest** (coordinator)

If the repo has no `.ledger/ledger.json` and the mode is not `analyze` or `bootstrap`,
say so and offer `analyze` first. In the loop, report it to the coordinator instead.

---

## Mode: analyze

**Read-only. Writes nothing, commits nothing.** Survey what the project already has and
produce an **Adoption Analysis**, so adopting Ledger on a project that is mid-flight maps
onto its roadmap instead of disrupting it. `bootstrap` runs this first.

1. **Survey** everything that defines the roadmap and state:
   - planning files: `ROADMAP*`, `PLAN*`, `TODO*`, `BACKLOG*`, `MILESTONE*`, `CHANGELOG*`,
     any `*_STATUS` or `*_PROGRESS` doc, and the `docs/` tree;
   - tracker state, read-only, if a remote exists: `gh issue list`, milestones, boards;
   - Ledger files already there: `*_BUILD_STATUS.md`, `*_OPEN_ITEMS.md`,
     `*_VARIANCE_LOG.md`, `docs/briefs/`, `.ledger/`;
   - the agent-context file: `CLAUDE.md`, `.claude/CLAUDE.md` or `AGENTS.md`;
   - shape and in-flight state: README, source layout, `git log --oneline -30`, branches,
     open pull requests.
2. **Propose config** (not applied): `<PREFIX>`, tier, status words (default `Live /
   Current / Planned`; `Live` is a valid future state before the first deploy), and the
   mirror adapter, **`none` in every Zeroe project** (decision 82), even one that already
   publishes somewhere: status-sync is the only automatic Confluence writer, and a
   project's pages are made with `confluence-page-manager`. Turning the mirror on is the
   owner's choice, made later. Give the evidence for each.
3. **Build the adoption map.** The Ledger **creates its own standard file for every
   role**, so every project looks the same (the owner, 12 Dec 2026; the decisions log has it).
   For each Ledger role, and each existing file that matters:
   - **CREATE**: the default for every Ledger role. Ledger writes its own file at its
     standard path. Where the repo has a file that overlaps the role (a `ROADMAP.md`, a
     `TODO.md`, an issues list, a status doc), the map names it as the seed: the new
     Ledger file is seeded from it **once**, and carries the line
     ``Seeded from `<path>` at `<commit>` `` (the repo's short commit at bootstrap).
     From then on the Ledger file is the source of truth and the seed is history only.
   - **LEAVE**: a file with no Ledger role. Ledger does not touch it. A seed file is also
     left exactly as it is: **never edited, moved or deleted**.
   - **CONFLICT**: a file already sits at a Ledger file's own path, or two existing files
     disagree about the same role (which one seeds it). Never resolved automatically,
     and never by overwriting.
   - **Honoured as is**: a repo whose `.ledger/ledger.json` already has an `adopted` map
     (including a migrated project) keeps it. The files it names stay
     the source for their roles, and bootstrap does not create files for those roles,
     unless the person asks to move them.
4. **Seed a draft scoreboard** from the roadmap and the code, with an honest status per
   node. For review only.
5. **Name the risks** to the in-flight roadmap: anything adoption could duplicate,
   contradict, reorder or hide.
6. **Output** the config, the map (each CREATE with its seed file, if any), the draft
   scoreboard, the risks, and exactly what `bootstrap` would write, with a statement that
   it overwrites nothing and leaves every seed file as it is.

---

## Mode: bootstrap

Stand up Ledger in a repo that has none, **seeded from real state**: read the code, the
README and `git log` so the first scoreboard says what is actually built. Never emit
empty templates. In the loop, `/adopt-repo` and `/new-project` run this.

0. **Analyze, then the gate.** Run **analyze** and present the Adoption Analysis.
   - Outside the loop: resolve every CONFLICT with the person, then get a yes ("adopt as
     planned / adjust / cancel") before any write. The default answer for each role is
     CREATE, seeded from the file the map names.
   - In the loop: the coordinator is the gate. Its default is CREATE for every role. It
     resolves each CONFLICT without overwriting: the existing file stays as it is, and
     the Ledger file is created at its standard path (seeded from it) or, when the path
     itself is taken, the role is skipped and logged as an open question. It writes each
     choice down as a decision (see "Writing a decision down").
   - On `--dry-run`, stop after the analysis.
   Write only CREATE items, the README append, the agent-context section and `.ledger/ledger.json`.
   Never overwrite an existing file. Apart from the README append, never edit a seed.
   Never move or delete one.
1. **Lock the config**: `<PREFIX>`, tier, status words, mirror adapter (`none` by
   default). Only for a publishing adapter, read its target from the repo's `CLAUDE.md`
   and its parent folders; never hard-code one.
2. **Carry forward** the map and the draft scoreboard from the analysis.
3. **Write only the CREATE items** from `templates/`, filled with real state:
   - both tiers: `<PREFIX>-CONTRACT.md`, `docs/<PREFIX>_BUILD_STATUS.md`,
     `<PREFIX>_OPEN_ITEMS.md`. Append the "Where are we?" block from `templates/README-index.md`
     to `README.md` without changing or removing any existing text. Skip links and non-regular files.
   - full adds: `<PREFIX>-OVERVIEW.md`, `<PREFIX>_VARIANCE_LOG.md`, `docs/briefs/.gitkeep`,
     `docs/deploy/deploy_runbook.md`, `docs/testing/testing_procedure.md`,
     `docs/bugs/bugs_log.md`, and `docs/research/` (an index from
     `templates/research-index.md`, plus `.gitkeep`).
   - **Seeding.** Where the map names a seed file for a role, copy its content into the
     new Ledger file once, in the Ledger's format (for example a `ROADMAP.md`'s open work
     becomes items in `<PREFIX>_OPEN_ITEMS.md`), and put the line
     ``Seeded from `<path>` at `<commit>` `` under the file's title. Seed before appending
     the README block. Verify the append is the only README change and every other seed is byte-identical
     (`git status --porcelain -- <path>` prints nothing). The bootstrap's brief (or, with
     no session, its pull request description) logs each seeding: the role, the Ledger
     file, the seed's path and the commit. The seed is not kept in step with the Ledger
     file after this; it is history.
4. **Wire the Contract into the agent-context file.** Install the section from
   `templates/CLAUDE-ledger-block.md`, from its `## Project Ledger — rules of engagement`
   heading onward; never copy the installer comment. Use the first that exists of
   `CLAUDE.md`, `.claude/CLAUDE.md`, `AGENTS.md`. If the section is there, replace it in
   place (from its heading to the next `##` heading or the end); never add a second one.
   If no file exists, create `CLAUDE.md` with the section. Touch nothing else in it.
   Fill `{{SEEDED_FROM}}` with the seed files from step 3, each in backticks, so agents
   update the Ledger file and never keep a second list; with no seed files, leave out the
   two sentences from "Some were seeded" to "history only." On the lite tier, name only
   the files it has. For roles kept under an honoured `adopted` map, name those files as
   the ones to update instead. In this kit the README gives the purpose and
   KIT_OPEN_ITEMS.md gives task order. Keep the decisions and CI mappings.
   Reserve each session before opening. The migrated kit closes sessions
   through its imported `since` value. Never reconcile archive SHAs here.
   This changes a rules file. In the loop the coordinator merges the bootstrap pull
   request after green CI and merge-check on the current head (decision 115).
5. **Write `.ledger/ledger.json`** using the schema and formatting in `adapters/README.md`, so every
   switch can be seen in the file: `project`, `prefix`, `slug`, `tier`, `session: 0`,
   `"zeroeLedger": { "since": 0, "reconciled": {} }` on one line, `statusVocab`, an
   optional `commit` block, `digest` (`{ "defaultWindow": "last 7 days" }`), `notify` with
   **every notifier off**, the full-tier `autonomy` block with a **version-pinned**
   `ccusage` check (resolve the version once with `npm view ccusage version`; never
   `@latest`; if that fails, seed `@latest` and log an open question to pin it), and
   `"mirror": { "adapter": "none" }` unless the gate chose another.
6. **Do not publish on bootstrap.**
7. If the project has a formatting check, run it on the files you made before committing (`npm run format:check` in the starter).
   **Commit** with explicit paths (`git add <paths>`, never `git add -A`), on a branch,
   per the `commit` block or the repo's own git identity. The pull request follows the
   repo's merge rules.

---

## Mode: reserve (coordinator)

Run before making a task's workspace. It gives the task its session number and its
branch name, `session-NN-<item>-<slug>` (decision 28, as revised by decision 34).

1. In the repo's main checkout, run `git fetch origin main`, so a session merged from
   another Mac is counted. The fetch updates only git's own records of the remote
   (`origin/main` inside `.git`), never a tracked file, so the checkout stays as it was.
   Only one Mac's coordinator reserves for a repo at a time (see "The helper script").
2. Run `python3 -I "$ZL" reserve <item> <slug>`, for example
   `reserve EX-12 fix-sample-warning`. The item is either a new ID taken from
   `python3 -I "$ZL" next-id <KIND>` just before, or an existing open item that no other
   session holds, such as one in `KIT_OPEN_ITEMS.md` (`EX-12` becomes `ex12` in the
   branch); the slug is a few lower-case words joined by hyphens. `reserve` refuses an
   item another session already holds, by `next-id`'s own lookup: a reservation that is
   reserved or merged but not reconciled, or a local, `origin/` or remote `session-NN-*`
   branch that carries the item. A Markdown mention never blocks: open items are what
   sessions are reserved to work on. A reservation that was abandoned or reconciled does
   not block its item, and an abandoned one's branch does not either. The one-line reason
   names where. Take another item; never work around it. It also refuses an item ID a
   reconcile minted on a branch not yet merged into `main` (as last fetched): run
   `git fetch origin main` and try again, or wait for that branch to merge. `next` gives the same answer,
   refusal included, and records nothing.
   The next free number is one above the highest of: the briefs and close-outs on
   `main` (local and `origin/main`), the counter and reconciled sessions in `main`'s
   `.ledger/ledger.json`, every local and remote `session-NN-*` branch (the remote is
   read with `git ls-remote`, so a branch nobody fetched still counts), and every number
   reserved before, whatever became of it. It records the reservation under a lock, so
   two reserves at the same moment get two numbers. It writes nothing in the repo.
3. If it refuses because the remote cannot be read, try again later. Use `--offline` only
   when no other Mac pushes to this repo, and say so in the Task spec. The online commands
   (`reserve`, `next`, `list`) reach only a remote URL that is `https://`, `ssh://`,
   `user@host:path`, `file://` or a local path; any other URL (one that starts with `-` or
   holds `::`) is refused. `--offline` is the way round: it skips the remote and uses the
   branches last fetched.
4. Make the workspace on exactly that branch: `orca worktree create --branch <branch>`,
   then start the worker there. Put in the Task spec: the session number, the branch,
   and that the worker runs `/zeroe-ledger open` at the start and `/zeroe-ledger close`
   before its pull request.
5. The merge commit will read `Merge session NN: <item>, <title>` (decision 28).

### Decision numbers (W0-11)

Decision numbers are reserved the way session numbers are, so two open pull requests never
take the same one (two took decision 102 on 12 Dec 2026).

1. When a task will add a decision to the repo's decisions log, reserve its number after
   `reserve`, before the workspace: `python3 -I "$ZL" reserve-decision <NN or branch>`.
   It prints `decision: <n>`, one above the highest of the decisions log on `main` (local
   and `origin/main` as last fetched, so `git fetch origin main` first) and of every live
   reservation's decision, and records it on that session's reservation, under the same
   lock. The log is the file `.ledger/ledger.json`'s `adopted.decisions` names on `main`
   (or `--decisions-file <path>`); only rows of a table whose header's first cell is `#`
   count. It refuses a session with no reservation of its own, an abandoned or reconciled
   one, and a branch that is not the session's reserved branch.
2. Put the number in the Task spec (the worker-spec template's Ledger line). The worker
   writes that number, never another.
3. A worker that finds it needs one more decision writes `new-dec-1` (then `new-dec-2`,
   ...) for it, in its decisions log row, pull request description and close-out, and
   says so in `worker_done`. Before merging, the coordinator runs `reserve-decision` once
   for each and has the label replaced with the number on the branch.
4. A reservation is released when its session is abandoned (nothing merged) or
   reconciled (its decision is on `main` by then, so the highest-on-`main` rule covers
   it). A released number that nothing merged with can be handed out again.

`list` shows each reservation's decisions.

## Mode: abandon (coordinator)

When a task's pull request is closed without merging, or the task is dropped:
`python3 -I "$ZL" abandon <NN> --reason "<one line>"`. The number is never handed out
again; a gap in the numbers is honest. The dead branch keeps its brief; nothing about it
reaches `main`, so the scoreboard is unchanged. Clean up the workspace as the loop's
clean-up step says, asking the owner first when a pull request was closed without merging.

---

## Mode: open (worker)

Begin the session with a brief: intent before code. On the worker's own branch.

1. **Take the number from the branch.** Run `python3 -I "$ZL" check-branch`. It prints
   the session number and the brief's file name.
   - If it refuses because the branch carries no number, **stop**. Do not pick a number,
     do not guess or suggest which number `reserve` will give, and do not rename the
     branch. In the loop, ask the coordinator for a reserved branch
     (Orca orchestration `ask`). Outside the loop, the person runs `reserve` and makes a
     branch with the name it gives.
   - In the migrated kit stop on an archived number. The coordinator still reserves each branch. `check-branch` checks the import floor and both available main journals without requiring the coordinator’s local reservation on this Mac.
   - If it refuses because `main` already has that number, stop and tell the coordinator:
     two tasks have the same number.
2. **Read** `.ledger/ledger.json` for the prefix and tier. Do not change it.
3. **Write the brief** from `templates/BRIEF-session.md` at
   `docs/briefs/BRIEF-session-NN-<slug>.md`: one bounded goal, the decisions and
   assumptions, the done checks, the branch and item, and the **Mode**. Keep it short
   (KIT-193): the reconcile and the reviewer read only these, so do not restate the spec
   or re-read the whole plan to write it.
   - In the loop: `autonomous`. The Task spec is the approved intent; point to it, do not
     restate it. Fill **Decisions and assumptions** with the points the spec leaves open
     and what you decided, written in full (see "Writing a decision down"). Add the one
     line on the usage guard: in the loop, workers skip it because its check downloads a
     package, and the loop's own usage tracking covers it.
   - Outside the loop: `interactive` unless `--autonomous` or "plow ahead". Show the brief
     to the person for an eyeball pass before any code, and fold in what they change.
4. **Commit the brief alone**, with its explicit path, on the branch. The first line says
   what changed, for example `Open session 07: EX-12, fix the sample warning`.
5. Touch nothing else in Ledger: no counter, no scoreboard, no open items.

If the brief is abandoned before any work, append `**Abandoned** (YYYY-MM-DD): <reason>`
to it and tell the coordinator, who runs `abandon`.

---

## Autonomous usage guard

An unattended session can be cut off by a usage limit, leaving no close-out.

- **In the loop, workers skip this guard.** Its check runs `npx -y ccusage@<version>`,
  which downloads a package, and worker rules forbid installs. The brief says so in one
  line. The loop's own usage tracking covers it (decided by the coordinator, 6 Dec 2026).
- **Outside the loop**, when `autonomy.usageGuard.enabled` is set (full tier), an
  autonomous session checks usage before the work and between major steps. Below
  `autonomy.usageGuard.threshold` (default `0.95`) it keeps going. At or above, it stops
  cleanly: it runs **close** now with disposition **PARTIAL** and a concrete "What's
  next", then reports which window is over. If the check command is missing or fails, it
  cannot verify usage: it writes that down, reports `DONE_WITH_CONCERNS` and carries on.
  Never make up a usage number. Interactive sessions ignore the guard.

---

## Mode: close (worker)

The worker's half of the close. Write the close-out on the branch, before the pull
request. Touch no shared file. Do not publish or notify.

1. **Check the branch again** with `check-branch`. Use its number.
2. **Write the close-out** from `templates/SESSION-close-out.md` at
   `docs/briefs/SESSION-NN-close-out.md`:
   - the **Brief:** pointer to the exact brief it pairs with;
   - **Disposition** (DONE, PARTIAL or BLOCKED), honest, and "not merged yet";
   - **PR:** left for step 5; **Effort:** active time and tokens if this session can see
     them, with where they came from, or "not measured" and why. Never estimate;
   - **What changed**, one line per file or area; **Business rules**, one bullet per
     business rule the session added, changed or removed, or "None"; **Tests**, each script with its pass
     and wrong counts and its last output line (evidence, not impressions); the
     **Decisions** (required in the loop: every decision in full, each with a `new-oq-n`
     label); and the **Open items** left. Keep it to these (KIT-193): no arc retold, no
     spec restated. In the loop's thorough mode (`loop_mode` thorough, which the Task
     spec names; decision 103), add back the full sections: **The arc** (what was built,
     in order), **Review pass** (each reviewer the worker ran and how it ended) and
     **What's next**. The brief then also gets **Scope** and **Constraints**;
   - **For the reconcile**: what the shared files should say once this is merged. The
     scoreboard nodes and the status each should get after the merge, the open items it
     resolves by ID, new open items with labels `new-1`, `new-2` (never a made-up ID:
     IDs are minted at the reconcile, so two parallel tasks cannot both take `EX-15`),
     decisions, variances and bugs. Write "none" where there is nothing. A row added to
     the repo's decisions log carries the number the Task spec reserved, or `new-dec-1`
     if the task needed one more (see "Decision numbers").
   - Never write that anything is `Current` now, and never "Current once PR #n merges".
3. **Check the branch touches no shared file.** `git diff --name-only origin/main...HEAD`
   must not list `.ledger/ledger.json`, `docs/<PREFIX>_BUILD_STATUS.md`,
   `<PREFIX>_OPEN_ITEMS.md`, `<PREFIX>_VARIANCE_LOG.md` or `docs/bugs/bugs_log.md`. If it
   does, restore each from `origin/main` (`git checkout origin/main -- <file>`) and put
   what you meant to change under "For the reconcile" instead.
4. **Commit the close-out alone**, with its explicit path, for example
   `Close session 07: EX-12, fix the sample warning`.
5. **Open the pull request** as the worker's rules say. Then fill in the **PR:** line
   (`#n — "title"`) in a second commit, `Put PR #n into the session 07 close-out`, and
   push. This is the last Ledger step for the worker.
6. Ledger's work for this session is done. The counter, the scoreboard and the queue wait
   for the reconcile after the merge. The worker does not wait for it.

---

## Mode: reconcile (after the merge)

The coordinator's half of the close. Run once when the batch finishes (the last task settles), or once daily at the morning summary for continuing work. Check again at batch end even when the last task closed without merging. Keep normal merges moving.

Read `list` against fresh `origin/main`. Use **merged, not reconciled** as the backlog, including late lower numbers. Skip an empty list. Check for an active reconcile worker or open reconcile PR first. If one exists, leave new sessions for the next batch. Otherwise collect each session and the first-parent merge that added its close-out. Share one branch and one pull request across that set. Each task still has its own brief and close-out. The reconcile reads those records and updates the shared files. This is the only mode that
writes them, and the only moment a node becomes `Current`.

### How it reaches `main` (decision 115)

The reconcile worker prepares one pull request for the merged sessions.

1. For the whole batch the coordinator starts one **reconcile worker**, using the available provider under coordinate step g. Its Task spec names each session and its merge commit, and the files
   it may touch. The spec also says the worker may write under
   `~/.zeroe-agentic/ledger/` through the helper script, an exception to the worker rule
   "nothing outside the repo" (why: see "The helper script").
2. The reconcile worker makes its changes on its own branch, `ledger-reconcile-NN` (NN is
   the highest session in it), made from `main` after the merge, and opens the pull
   request.
3. The coordinator checks and merges it like any worker's pull request, with a merge
   commit and `--match-head-commit <full sha>` after green CI and merge-check.
4. **Guard rails.** A reconcile pull request may touch only the shared files: the
   scoreboard, the open items, the variance log, the bugs log and `.ledger/ledger.json`.
   If its diff touches anything else, the coordinator does not merge it and adds a
   failure item instead. Only **one** reconcile pull request is open at a time. One may
   cover every session merged since the last.
5. Work carries on meanwhile. No task depends on the shared files, so no worker waits for
   a reconcile, and no task waits on the owner.

Outside the loop, a person working alone runs `reconcile` on a branch after merging, and
merges it the way the repo merges anything.

### Steps (the reconcile worker)

For each session in the spec, lowest number first:

1. **Check and count.** Run `python3 -I "$ZL" reconcile <NN> <merge commit>`. It refuses
   on `main` or `prod`, when the commit is not in this branch's history (not merged),
   and when the merge holds no `SESSION-NN-close-out.md`. It raises `session` in
   `.ledger/ledger.json` to the highest number reconciled, and records the session and
   its merge commit under `zeroeLedger`. It also refuses a later merge that only carries
   the close-out along: the close-out must be in the merge commit and missing in its
   first parent. It prints the pull request number from the merge subject, or, when the
   subject names none (decision 28's `Merge session NN: ...`), from the close-out's
   `PR:` line. It marks the reservation reconciled in `~/.zeroe-agentic/ledger/` (see "The
   helper script"). A refusal means stop and report; never edit the counter by hand. It
   also refuses a merge commit that is not on `main`'s first-parent line, such as a merge
   of `main` into a session branch. Find the merge into `main` with
   `git log --format='%h %s' --first-parent main -- <close-out file>` and give that one.
2. **Read the merged close-out and its brief**, as they are in the merge commit.
3. **Scoreboard** (`docs/<PREFIX>_BUILD_STATUS.md`): for each node under "For the
   reconcile", set the status. Merged work is **`Current`**, with the session number and
   Notes that start `Merged as PR #n, merge commit <short sha>`, then the evidence and
   caveats from the close-out. Never set `Live`: it means proven against the real target
   (for most projects, released), and only a person releases. A replaced node becomes
   `Superseded` with a pointer. Replace any "Current once PR #n merges" for this session
   with the plain status. A node row's old status sentences are rewritten to its new
   status, never kept beside the new ones. Replace the one-line summary and "Last updated"
   (`<date> (reconciled session NN, merge <sha>)`) with the new text, never add to them,
   and update the live operational state if it changed (KIT-583).
4. **Queue** (`<PREFIX>_OPEN_ITEMS.md`): move each resolved item to the resolved trail,
   keeping its ID, with `RESOLVED (session NN, merged <date>)` and the pull request and
   merge commit. Give each new item (`new-1`...) the ID from
   `python3 -I "$ZL" mint <KIND>` (for example `mint EX`, `mint OQ`), once per item. It is
   `next-id`'s answer, worked out and recorded under the reservations lock: it counts the
   Ledger's item files (the queue, the variance log, the scoreboard, the bugs log,
   `.ledger/ledger.json` and the tasks file the `adopted` map names; never the briefs and
   close-outs under `docs/briefs/` or other docs, so an example ID in a test note or a
   design note does not move it, KIT-470), the items of every reservation, every ID minted before, and session branch
   names (`session-05-ex15-...` holds `EX-15`). So an ID the coordinator handed to a task
   that has not merged is never taken, and the coordinator's own `next-id`, run before
   this reconcile merges, never hands out an ID it minted (KIT-170 on 12 Dec 2026). Never
   use a bare `next-id` to mint, and never recycle an ID. Note where it
   came from ("from session NN's close-out, new-1"), since the close-out is not edited.
   Copy each decision into "Decided by the project manager" as an `OQ-#` with the
   question, options, choice, reason, how to undo it, and the date and session. Move
   triggers that named this merge. Update "Last reconciled".
5. **Variance log** and **bugs log** (full tier): add each variance (`V-#`, `VAR-#`) and
   bug (`BUG-#`) the close-out lists, with new IDs from `mint V`, `mint VAR` and
   `mint BUG`; move fixed bugs to Fixed.
6. **PARTIAL or BLOCKED close-outs**: what merged is `Current`; each gap becomes an open
   item. **A close-out with no "For the reconcile" section** (one written under Project
   Ledger 1.0): work out the changes from its arc and known gaps, and write that down as
   a decision.
7. Decide and record product and build questions with reasons and how to undo each choice for the owner's next summary. Route owner-only steps through the coordinator.

Then, once for the whole pull request:

8. **Check the diff.** `git diff --name-only origin/main...HEAD` lists only the shared
   files. Nothing else.
9. **Commit** with explicit paths, `Reconcile session NN: <item>, <title>` (one commit per
   session is fine). Push, and open the pull request `Reconcile Ledger: session NN` (or
   `sessions NN, MM`). Its description lists each session, its merge commit, and every ID
   minted. Then report to the coordinator.

After the coordinator merges the reconcile pull request, **the coordinator** (never the
reconcile worker, never any other worker) does the outward steps, and only those the
project turned on:

10. **Publish**: only if the project turned the mirror on, the coordinator runs **sync**
    on `main` through the configured mirror adapter. With `mirror.adapter: none` (the
    default) there is nothing to publish.
11. **Notify**: the coordinator sends each enabled notifier whose `events` include
    `"close"`, per `notifiers/<name>.md`. Fail soft. With every notifier off (the
    default), skip.

**A client project keeps the mirror and every notifier off** until its task "Confirm the
customer data scope" is done. Until then nothing about it leaves the Mac.

---

## Mode: status

Answer "where are we" in seconds. Read `docs/<PREFIX>_BUILD_STATUS.md` and print: the
one-line summary, the counts per status, the live operational state, and the top open
items with their triggers. Do not re-derive from git: the scoreboard is the answer. Then
run `python3 -I "$ZL" list` and these read-only **drift checks**. `list` does not fetch.
Without `--offline` it reads `origin/main` as it was last fetched (and asks the remote
for its branch names); with `--offline` it reads the local `main`. Run
`git fetch origin main` first for an up-to-date answer.

- **Merged, not reconciled**: sessions whose close-out is on `main` but not yet
  reconciled. Their nodes are not `Current` on the scoreboard yet. Say which.
- **Sessions in flight**: numbers reserved and not yet merged, with their branches.
- **Unledgered work**: commits on `main` that are not part of a session's merge or a
  reconcile. Work landing outside sessions makes the Ledger stale while it still looks
  right.
- **Unpaired brief on `main`**: a brief with no close-out and no Abandoned mark. In this
  edition both land together, so this is drift.

Then print a **Capabilities** line, checked read-only: **Mirror** `off` if
`mirror.adapter` is `none`, else `on` or `unavailable (<server> not in scope)`;
**Notifiers**, one each, `off`, `on` or `unavailable (<VAR> unset)`; **Digest** always
`available`. Example: `Capabilities — Mirror: off (local-only) · Slack: off · Google
Chat: off · Digest: available`.

---

## Mode: sync (coordinator)

Re-publish from the files on `main` without a reconcile (after hand edits, or right after
bootstrap). The mirror is off by default in Zeroe projects (decision 82). A project that
turns it on owns the pages listed in its `mirror.confluence` block, and status-sync never
writes those; the mirror never writes a page status-sync keeps. Only the coordinator runs
it, and only if the project turned the mirror on; a
client project keeps it off until "Confirm the customer data scope" is done. Run only the
configured mirror adapter. With `none`, say there is nothing to
publish. If the adapter is set but unavailable, report `DONE_WITH_CONCERNS`; nothing is
published. Adapters update by the IDs stored in `mirror`, so there are no duplicates. If
an adapter records new IDs in `.ledger/ledger.json`, that change reaches `main` the same
way as a reconcile, on a branch through a pull request.

---

## Mode: digest (coordinator)

A summary of what moved and what is pending over a time window. On demand only. Full
tier only (it reads the journal). In the loop it is the input to the morning summary for
the owner.

1. **Resolve the window** to dates. Defaults: `--since` is `digest.defaultWindow` (or
   "last 7 days"), `--to` is today. "last 7 days" means today minus that span, inclusive;
   "last friday" means the most recent past Friday, and if today is Friday, the one
   before. An ISO date is used as it is. Say the resolved window.
2. **Map sessions to dates** from each close-out's **Date** (falling back to its brief,
   then its last commit).
3. **Gather** the window's close-outs, resolved items, variances, fixed bugs, nodes that
   became `Live` or `Current` (by session), and the decisions made by the project
   manager. List an entry with no date under "Undated — verify window"; never drop it.
   Pending is the current Open list with triggers.
4. **Check the shared files are current.** Upstream let digest fix drift itself. Here the
   reconcile is the only writer: if `list` shows sessions merged and not reconciled, say
   so in the digest, and have them reconciled first if there is time.
5. **Write** from `templates/DIGEST.md` to `docs/digests/digest-<START>_to_<END>.md`.
   Honest framing: never call `Current` work "shipped"; separate what is proven `Live`
   from what is merged. If nothing closed in the window, say so in one line instead of
   empty tables.
6. **Publish**: the coordinator publishes through the adapter only if the project turned
   the mirror on (with `none`, report the local path), and **notifies** enabled notifiers
   whose `events` include `"digest"`. Fail soft. A client project keeps both off until
   "Confirm the customer data scope" is done; its digest stays a local file.
7. The digest file reaches `main` on its own branch through a pull request that touches
   only `docs/digests/`, merged the way a reconcile is.

---

## Moving a repo from `/ledger` to `/zeroe-ledger`

There is no migration step. This edition reads the same files with the same names and
the same `.ledger/ledger.json` fields as Project Ledger 1.0 (commit c918bd8). The one new
field, `zeroeLedger`, is optional; the first reconcile adds it, and 1.0 ignores it.

When the coordinator moves a repo:

1. **Pick a moment with no 1.0 session open**: no brief without a close-out. If one is
   open, let it close the 1.0 way first.
2. **From then on, every task is reserved**, and its worker runs `/zeroe-ledger open` and
   `close`. Never run 1.0's `/ledger open` or `close` in that repo again: 1.0's open takes
   counter + 1, which may already be reserved, and its close writes the shared files on a
   worker's branch.
3. **Sessions merged under 1.0 but still marked "Current once PR #n merges"** (or
   "RESOLVED (once PR #n merges)"): run `reconcile <NN> <merge commit>` for each, which
   sets the plain status with the merge commit. The first reconcile records `since`, the
   counter's value at the move; sessions up to it count as closed by 1.0.
4. **Optional.** Use the same CI and merge-check steps for this rules change.
   Replace the
   `## Project Ledger — rules of engagement` section of `CLAUDE.md` with this edition's
   (same heading, replaced in place), and append a dated Contract amendment that says
   autonomy is on in the loop. The skill works without it: the Contract's rule 6 already
   lets the operator, the coordinator, lift rule 1.
5. **Project Ledger stays on the owner's main account** for their own projects outside the
   loop, and is uninstalled from the worker account, so no worker can reach it (decision
   80). In a loop repo this edition is used by name, `/zeroe-ledger`, as the repo's
   `CLAUDE.md` says; plain phrases and plain `/ledger` stay with Project Ledger.

A repo on Ledger as it ships moves to this edition at its next task, with no migration
step.

---

## Capabilities and graceful degradation

The functions that depend on something outside the repo are switched on or off one by
one, and one that is unavailable is skipped, never a failure. The local files, `status`
and the digest's file always work.

| Capability | Switch | Depends on |
|---|---|---|
| **Mirror** (Confluence and Jira) | `mirror.adapter` (`none` = off, **the default**) | the MCP server in `mirror.mcpServer` being in scope |
| **Notifiers** (Slack, Google Chat) | each `notify.<name>.enabled` and `events` | the webhook URL in `$<notify.<name>.webhookEnvVar>` |

- **off**: a silent no-op. Do not mention it unless asked.
- **on**: do the external action.
- **unavailable**: switched on but its dependency is missing. Do all the local work, skip
  only the external action, and report `DONE_WITH_CONCERNS`.

Nothing is sent outside the repo unless a project sets it up. Workers never publish or
notify: every outward step (the mirror `sync`, the publish and notify after a reconcile
merges, the digest's publish) is the coordinator's, and runs only if the project turned
it on. A client project keeps the mirror and every notifier off until its task "Confirm
the customer data scope" is done. Before publishing after a reconcile, and before `sync`
or `digest`, work out each capability's state first, so a missing dependency degrades
cleanly.

---

## Rules

- **Local files are the source of truth.** A mirror is a one-way copy. Never read state
  back from it.
- **One poster.** Only the reconcile writes the shared files. Workers write only their
  own brief and close-out.
- **Numbers from the script.** Session numbers come from `reserve`; the counter changes
  only through `reconcile`. Never edit either by hand, never reuse a number.
- **IDs minted at the reconcile.** A close-out proposes `new-n` labels; never a guessed
  `X-#`. The reconcile takes each ID from `mint`, which records it.
- **Decision numbers from the script.** The coordinator reserves each with
  `reserve-decision`; a worker that needs one more writes `new-dec-n`.
- **Idempotent publish.** Create or update by the IDs stored in `mirror`.
- **Adapter rules live with the adapter.** Read `adapters/<adapter>.md` before any
  publish.
- **Commits:** follow the `commit` block if set, else the repo's own git identity with no
  added co-author. Always `git add <explicit paths>`, never `git add -A`. Workers stop at their pull request. Never push to `prod`.
- **Append-only journal.** Once merged, a brief or close-out is never rewritten. Correct
  it through the next reconcile or a variance note.
- **Honest status over optimistic status**, always.
- **No AskUserQuestion in the loop.** Decide and write it down, or raise it with the
  coordinator through Orca when autonomy does not cover it.

## Completion status

Report one of: **DONE** (with evidence: files written, session numbers, merge commits,
pages published), **DONE_WITH_CONCERNS**, **BLOCKED** (the blocker and what was tried),
**NEEDS_CONTEXT** (exactly what is missing).

## Status signal (end every mode with one line)

Every mode that finishes a unit of work ends its response with one line, and nothing
after it:

```
🟢 <one short sentence, under about 100 characters>
```

- **🟢** finished, nothing blocking (**DONE**).
- **🟡** done, with a named follow-up (**DONE_WITH_CONCERNS**, or a **PARTIAL** close).
- **🔴** blocked on the coordinator or a person; name what is needed (**BLOCKED** /
  **NEEDS_CONTEXT**).

Examples: `🟢 Reserved session 07 on session-07-ex12-fix-sample-warning` ·
`🟢 Closed session 07 on its branch; scoreboard waits for the reconcile` ·
`🟢 Reconciled session 07: F-node Current at merge 1a2b3c4` ·
`🔴 Branch has no session number; asked the coordinator for a reserved branch`.
