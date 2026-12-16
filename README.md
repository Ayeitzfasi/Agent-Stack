# Agent-Stack

Agent-Stack turns a request into a tested software change. It works like a small software company, with a project manager, a lead for each project and builders who each take one job. You install it as an add-on called the `zeroe-agentic` plugin, mostly written instructions that tell ordinary AI sessions how to play those roles.

**[Get started](#get-started)** · [Kit guide](docs/guide/2026-12-12-kit-guide.md) · [Build status](docs/KIT_BUILD_STATUS.md)

Agent-Stack is public and starts with a fresh history. There is no licence and no release yet. Anyone can read it. Check that you have permission before using or sharing the code.

## The building blocks

| Part | What it does |
|---|---|
| Orca | The Mac app where you chat about a project and run several AI conversations, called **sessions**, side by side. |
| Codex or Claude Code | The AI assistant in each session. It can read files, change them and run tests. |
| Bots | Assistants with standing jobs in Orca. The orchestrator is your project manager. Knowledge gathers facts. |
| Coordinator | The lead session for one project. It plans the work, assigns jobs and checks the results. |
| Workers | Builder sessions. Each works on its own **branch**, a separate draft of the project. |
| Skills | Written instructions for a particular job, such as checking a plan for gaps. |
| Scripts | Small programs that follow the same steps each time, such as counting running workers. |
| Hooks | Actions that run automatically at a particular moment, such as when a session starts. |
| GitHub | Stores the project files and their history in a **repository** (repo) and runs checks on proposed changes. |
| Ledger | Files that record the plan before each task, the outcome afterwards and where the project stands. |

The kit’s Ledger is based on [Project Ledger by Alfred Intel](skills/zeroe-ledger/ORIGIN.md).

## How the loop works

The **loop** is the cycle of building, checking and merging changes. Suppose you ask for a booking calendar. One worker could build the calendar while another writes the confirmation email. Each opens a **pull request**, a proposal to add its work to the project.

To **merge** a change is to bring it into `main`, the branch that holds checked work. Only a person can release it to `prod`, the live version.

```mermaid
flowchart TD
    you["You ask for a booking calendar"] --> pm["Orchestrator sends your request to the project"]
    pm --> lead["Coordinator assigns independent tasks"]
    lead --> calendar["Worker A builds the calendar"]
    lead --> email["Worker B writes the confirmation email"]
    calendar --> checks{"GitHub checks each pull request"}
    email --> checks
    checks -->|Failed| repair["A worker fixes the same branch"]
    repair --> checks
    checks -->|Passed| merge["Coordinator verifies the change and merges it"]
    merge --> main["main holds checked work"]
    main --> release["A person chooses when to release"]
    release --> prod["prod is live"]
```

## The loop stage by stage

A **spec** is a written agreement about what to build and how to tell it works. The last column shows where the kit calls on **gstack**, a separate set of tools.

| Stage | Who does it | Kit skills | gstack |
|---|---|---|---|
| Understand | You and Knowledge sort facts from open questions. | `knowledge-extraction` traces each fact to an approved source. | — |
| Agree the spec | You decide what counts as success. | `discovery` turns the conversation into a draft with testable examples. | `/office-hours` explores the idea when installed. |
| Prototype | You and your assistant try clickable screens with made-up data. You record what the client agreed to. | `design-system` loads the project’s rules for how screens look. | `/design-consultation` can define the look. `/design-shotgun` offers versions to compare. |
| Kick off | You mark the spec ready and share its GitHub issue (a note requesting work) in the project chat. Or you can name tickets from a work tracker. | `ticket-intake` turns selected tickets into written requests. | — |
| Is it ready? | A worker checks the spec. The coordinator resolves gaps. Only decisions that need you go to the orchestrator. | `prd-ready-check` returns an incomplete spec to draft with questions. | — |
| Split it up | The same worker plans the tasks only if the spec passed. | `task-breakdown` puts tasks in order and marks which can run together. | `/plan-eng-review` checks the technical plan first. |
| Build | Workers build independent tasks side by side as capacity allows. | `codebase-overview` maps the code. `house-conventions` gives coding rules and `secure-build` gives security rules. Workers follow the chosen design for screens. | — |
| Self-check | Each worker tests its change. For an app, it tries the feature and saves screenshots. | The worker fills in a table showing each standard, how it met it and the evidence. | The test browser runs without a window, with a fresh profile. |
| Propose | The worker opens a pull request, waits for GitHub’s checks and fixes failures on its branch. | The worker includes the table and reports the link, exact version and results. | — |
| Check | The coordinator reads the GitHub checks again for that exact version. | `coordinate` runs one round of work and holds any change still waiting for results. | — |
| Fix | If a check still fails or a requested review finds a problem that must be fixed, the coordinator assigns a fresh worker. | `fix-dispatch` combines the problems into one repair task per round on the same branch. Checks run again. | — |
| Merge | The coordinator verifies that the checked version is still current. | A script called `merge-check` tells the coordinator whether it may merge or must ask you. | — |
| Record | The coordinator brings shared records up to date at the end of a batch or daily. | `zeroe-ledger` updates the scoreboard. `documentation` explains who asked for the change and why. `status-sync` updates project status. It can also publish to Confluence, a shared workspace, if you opt in. | — |
| Clean up | The coordinator closes the worker after the merge. | A script checks that the work is in `main` and no local edits remain before the coordinator removes the working copy and local branch. | — |
| Release | You decide when to put the change live. | A worker or coordinator can prepare one release pull request. Only you merge it into `prod`. | — |

## The two bots

**Orchestrator** is where you start. Keep one chat per project. It starts the right coordinator and brings results back. When you need to act, it asks once on the project’s **Needs you** item in Orca. It never assigns workers directly, merges code or keeps client files in shared notes.

**Knowledge** helps when you have notes, emails or a meeting transcript. It drafts a proposal, cites sources and flags disagreements. It never signs in for you, changes project files, writes code or sends anything to a client.

## Where gstack comes in

[Garry Tan’s gstack](https://github.com/garrytan/gstack) is a separate toolbox. Agent-Stack uses it as shipped. It helps you think through the idea and design, then gives workers a test browser that stays separate from your own browser and accounts.

Without gstack, discovery asks its own questions. You can still write the spec, check it for gaps and keep Ledger records. The technical review before task breakdown and the worker browser tests require gstack.

## Around the loop

### Setting up

| When | Who starts it and what happens | What you do |
|---|---|---|
| First visit | You run `zeroe-start` for a Mac check and one next step. | Follow the suggestion or ask for a practice run. |
| Getting the Mac ready | You ask for `setup-mac`. It checks tools and sets up the bots with your approval. | Review each change, sign in and handle Mac prompts. |
| Starting from scratch | You ask for `new-project`. It makes a repo from the starter files. | Choose the name and visibility, approve creation and follow the steps to put the branches on GitHub. |
| Bringing an existing project | You or the coordinator run `adopt-repo` to find missing pieces. | Check the proposed additions and approve the ones you want. |

### Keeping it running

| When | Who starts it and what happens | What you do |
|---|---|---|
| A worker is stuck | The coordinator uses `watch-workers` to check the prompt and handle safe requests. | Answer any trust or permission prompt reserved for you. |
| Work needs a decision | The coordinator adds it to `needs-you`. The orchestrator also uses that list for the morning summary. | Reply on the project item in Orca. |
| A session is ending with work left | The session uses `handoff` to save progress and the next step. You can also ask for a note. | Ask a new session to pick up the note if you’re working by hand. |
| The Mac restarts | You start `restore-sessions`. It reopens eligible coordinator and personal sessions. It lists workers without reopening them. The coordinator checks saved work and resumes the task or starts a fresh worker. | Request the restore from an Orca folder with no client work. Handle any trust prompts. |
| You want to see usage | You ask for `usage-report`. It shows recorded time and AI usage. | Choose a month, project, task or role. |

### Undoing a change

Ask in the project chat, “Undo pull request 52,” using your number. The coordinator starts a worker with `revert-task`. It opens a new pull request to undo the change on `main` through the same checks. If the change is live, first follow your project’s [rollback instructions](templates/project/docs/runbooks/rollback.md) yourself.

### What runs quietly underneath

| Check or action | What it does |
|---|---|
| Usage check | Checks account limits before starting more work. |
| Memory check | Holds new starts when the Mac has too little free memory. |
| Lock | Lets only one coordinator round run at a time for a project. |
| Merge check | Checks the proposed destination and flags changes that need your decision. |
| Core rules | Loads the shared instructions when a session starts or resumes. |
| Session record | Records starts and ends so the kit can spot interruptions. |
| Copied-code check | When set up, checks for new copies of existing code as a worker finishes. |

## Why it is built this way

- **One role, one power.** You can tell who may assign work, merge a change or put it live.
- **The record lives in files.** The next session can read the plan, evidence and decisions without finding an old chat.
- **One task, one branch, one worker at a time.** Independent changes can run together. A repair stays with the original proposal.
- **Scripts answer yes or no.** The AI makes product and build choices. It records the question, options, choice, reason and how to undo it.
- **Green checks decide when work can merge.** At least one check must pass on that version. Every other check must pass or be skipped. Reviews run only when you or the coordinator asks, including at release.
- **Sessions read only what they need.** In an app project, a worker starts with the code map and opens the files for its task.

## Get started

You need **Orca**, **Claude Code or Codex signed in**, and **a GitHub account**. Open your assistant in Orca. Replace `<owner>/<repo>` with the repository shown at the top of this GitHub page and send this message.

> Set up this Mac using the kit at https://github.com/<owner>/<repo>. Use the existing local copy if it matches. Follow `skills/setup-mac/SKILL.md` from that repository. Ask before each change, tell me when you need me to act, and check the result before continuing.

The kit gives assistants full file and command access, including after a restart. Read the [access rules](docs/guide/2026-12-12-kit-guide.md#every-kit-command) and [automatic actions](hooks/hooks.json) before trusting a folder or hooks. You handle sign-ins, Mac prompts and Orca clicks. If you use Codex, you’ll also run one command while Codex is closed. [Second Mac checklist](docs/guide/2026-12-16-second-mac-checklist.md)

### Separate install commands

For a fresh install in Terminal, replace `<owner>/<repo>` with the same repository. If `zeroe` already exists, [check its source and preview the update](skills/setup-mac/SKILL.md#update-the-kit) first.

### Claude Code

```sh
claude plugin marketplace add '<owner>/<repo>'
claude plugin install zeroe-agentic@zeroe
```

Restart Claude Code and type `/zeroe-agentic:zeroe-start`.

### Codex

For an **Orca account**, use the [account installer](skills/setup-mac/SKILL.md#install-or-update-the-kit-for-orca-codex). Finish or close all Codex sessions across accounts first. For **standalone Codex**, run these lines while it is closed.

```sh
codex plugin marketplace add '<owner>/<repo>'
codex plugin add zeroe-agentic@zeroe
```

Open one new session. At **Hooks need review**, read the list and choose **Trust all and continue** only if you trust every action. Type `$zeroe-agentic:zeroe-start` or choose `zeroe-start` in `/skills`.

### Try a first task in either tool

After `setup-mac` connects your first project, ask in its chat, “Add a one-line description to this project’s README.” Look for the pull request and its checks.

## What stays with you

You control releases and live rollbacks, sign-ins, spending, Mac permissions and GitHub settings. You handle changes to GitHub’s automated steps that the merge check sends to you. You decide which client data the kit may use. Client repositories stay read-only. The kit asks before deleting or overwriting anyone’s files.

## Updates and help

- **Update** with `$zeroe-agentic:setup-mac update` in Codex or `/zeroe-agentic:setup-mac update` in Claude Code. Check the proposed changes before you approve them. [Follow the restart steps](docs/guide/2026-12-12-kit-guide.md#updating-the-kit) before resuming work.
- **Get help** by asking the orchestrator in the project chat. For setup, ask “What’s missing on this Mac?” or read the [kit guide](docs/guide/2026-12-12-kit-guide.md). The [project scoreboard](docs/KIT_BUILD_STATUS.md) shows what’s built. The [kit map](docs/2026-12-11-kit-map.md) explains how the parts work together.

## Inside this repository

| Where | What you’ll find |
|---|---|
| [Plugin](.claude-plugin/) | The files both tools read to install the kit |
| [Skills](skills/) and [bots](bots/) | Instructions for each job and conversation |
| [Reviewers](agents/) and [hooks](hooks/) | Optional reviews and automatic actions |
| [Templates](templates/) and [schema](schema/) | Starter projects and database designs |
| [Checks](.github/workflows/) and [examples for testing](evals/) | How changes and skills are tested |
| [Working rules](CLAUDE.md), [guides](docs/) and [contract](KIT-CONTRACT.md) | How to work here and when to ask the owner |

[Open work](KIT_OPEN_ITEMS.md) · [Decisions](docs/2026-12-06-decisions.md) · [Session records](docs/briefs/)
