# Agent-Stack

Agent-Stack is a Claude Code and Codex plugin for building software with AI agents in Orca. One bot per project plans the work, runs agents side by side in their own worktrees, checks their changes and merges them into main.

It is for people who want AI agents to do the building while they keep the decisions. You install it as an add-on called the `zeroe-agentic` plugin. It is mostly written instructions that tell ordinary AI sessions how to do each job. You can also work hands-on in a single session, without a bot.

### How work flows today

1. You ask your project's bot for something in its private Home chat in Orca.
2. The bot plans the request and splits it into tasks.
3. It starts one agent per task, side by side. Each agent works in its own **worktree**, a separate copy of the project on its own branch.
4. Each agent builds and tests its change, then opens a draft **pull request**, a proposal to add its work to the project.
5. While GitHub checks it, the agent runs its own QA, reuse and security reviews, plus a design review when screens change. It fixes what the reviews and checks find, then marks the pull request ready. You can turn these reviews off.
6. The bot checks each change again and merges eligible work into `main`, the branch that holds checked work.
7. Only you release `main` to `prod`, the live version.

**[Get started](#get-started)** · [Kit guide](docs/guide/2026-12-12-kit-guide.md) · [Build status](docs/KIT_BUILD_STATUS.md)

Agent-Stack is public and starts with a fresh history. There is no licence and no release yet. Anyone can read it. Check that you have permission before using or sharing the code.

## The building blocks

| Part | What it does |
|---|---|
| Orca | The Mac app where you chat about a project and run several AI conversations, called **sessions**, side by side. |
| Codex or Claude Code | The AI assistant in each session. It can read files, change them and run tests. |
| Project bot | Your manager for one project. Talk to it in its private Home chat. It plans the work, starts workers, checks their results and merges eligible work, once the installed loop verifies it owns the project run. You can also work hands-on without one. |
| Workers | Builder sessions. Each works on its own **branch**, a separate draft of the project. |
| Skills | Written instructions for a particular job, such as checking a plan for gaps. |
| Scripts | Small programs that follow the same steps each time, such as counting running workers. |
| Hooks | Actions that run automatically at a particular moment, such as when a session starts. |
| GitHub | Stores the project files and their history in a **repository** (repo) and runs checks on proposed changes. |
| Ledger | Files that record the plan before each task, the outcome afterwards and where the project stands. |

The kit’s Ledger is based on [Project Ledger by Alfred Intel](skills/zeroe-ledger/ORIGIN.md).

## How the loop works

The steps below require an installed loop that supports the verified Home. Keep any existing manager until handover. The **loop** is the cycle of building, checking and merging changes. This chart follows one idea through it.

```mermaid
flowchart TD
    idea["Idea"] --> plan["Project bot plans it into tasks"]
    plan --> build["Agents build side by side, each in its own copy"]
    build --> draft["Each agent opens a draft pull request"]
    draft --> reviews["Its own QA, reuse and security reviews, unless switched off"]
    draft --> checks["GitHub checks"]
    reviews --> fix["The agent fixes what they find"]
    checks --> fix
    fix --> ready["The agent marks the pull request ready"]
    ready --> gate{"Checks and merge check pass?"}
    gate -->|No| fix
    gate -->|Yes| merge["Project bot merges into main"]
    merge --> release["Only a person releases to production"]
```

You bring an idea to the project bot, and it plans the idea into tasks. Agents build the tasks side by side, each in its own copy of the project. Each agent opens a draft **pull request**, a proposal to add its work to the project. Its own QA, reuse and security reviews run while GitHub checks it, with a design review too when screens change. You can switch these reviews off. The agent fixes what they find and marks the pull request ready. Once the checks and the merge check pass, the project bot **merges** it into `main`, the branch that holds checked work. Only a person releases it to `prod`, the live version.

The next chart shows the build steps one agent takes for one task. Several agents do this side by side, each in its own copy.

```mermaid
flowchart TD
    task["Project bot writes the task and reserves its branch"] --> brief["Agent opens its session brief, in a Ledger repo"]
    brief --> build["Builds rules and data, then screens, then tests"]
    build --> draft["Saves its work and opens a draft pull request"]
    draft --> fork{"At the same time"}
    fork --> reviews["Its own QA, reuse and security reviews"]
    fork --> tests["Its quick tests"]
    fork --> checks["GitHub checks"]
    reviews --> join{"All done"}
    tests --> join
    checks --> join
    join --> fix["Fixes what the reviews find"]
    fix --> recheck["Each reviewer that blocked rechecks the fix"]
    recheck --> ready["Writes its close-out and marks the pull request ready"]
    ready --> merge["Project bot checks the exact final version and merges it"]
    merge --> clean["Project bot cleans up and updates the records"]
```

## The loop stage by stage

A **spec** is a written agreement about what to build and how to tell it works. The last column shows where the kit calls on **gstack**, a separate set of tools.

| Stage | Who does it | Kit skills | gstack |
|---|---|---|---|
| Understand | You and your project bot sort facts from open questions. | `knowledge-extraction` traces each fact to an approved source. | — |
| Agree the spec | You decide what counts as success. | `discovery` turns the conversation into a draft with testable examples. | `/office-hours` explores the idea when installed. |
| Prototype | You and your assistant try clickable screens with made-up data. You record what the client agreed to. | `design-system` loads the project’s rules for how screens look. | `/design-consultation` can define the look. `/design-shotgun` offers versions to compare. |
| Kick off | You mark the spec ready and share its GitHub issue (a note requesting work) in the project chat. Or you can name tickets from a work tracker. | `ticket-intake` turns selected tickets into written requests. | — |
| Is it ready? | A worker checks the spec. The project bot resolves gaps. You get one request on the project item when needed. | `prd-ready-check` returns an incomplete spec to draft with questions. | — |
| Split it up | The same worker plans the tasks only if the spec passed. | `task-breakdown` puts tasks in order and marks which can run together. | `/plan-eng-review` checks the technical plan first. |
| Build | Workers build independent tasks side by side as capacity allows. | `codebase-overview` maps the code. `house-conventions` gives coding rules and `secure-build` gives security rules. Workers follow the chosen design for screens. | — |
| Self-check | Each worker tests its change while its own reviews run. For an app, it tries the feature and saves screenshots. | The worker fills in a table showing each standard, how it met it and the evidence. | The test browser runs without a window, with a fresh profile. |
| Propose | The worker saves its work and opens a draft pull request early. Its own QA, reuse and security reviews, plus design for screens, run beside its tests and GitHub’s checks. It fixes what they find, each reviewer that blocked rechecks the fix, and it marks the pull request ready. With reviews switched off, it opens the pull request ready. | The `qa`, `reuse`, `security` and `design` reviewer agents read the change and end with PASS or BLOCKED. The worker includes the table and each verdict, and reports the link, exact version and results. | — |
| Check | The project bot checks the exact final version: GitHub’s checks and the worker’s review results. It never merges a draft. | `coordinate` runs one round of work and holds any change still waiting for results. | — |
| Fix | If the worker’s own reviews are missing or left a problem open, the project bot sends it back to the same worker. If a check still fails or a requested review finds a problem that must be fixed, the project bot assigns a fresh worker. | `fix-dispatch` combines the problems into one repair task per round on the same branch. Checks run again. | — |
| Merge | The project bot verifies that the checked version is still current. | A script called `merge-check` tells the project bot whether it may merge or must ask you. | — |
| Record | The project bot brings shared records up to date at the end of a batch or daily. | `zeroe-ledger` updates the scoreboard. `documentation` explains who asked for the change and why. `status-sync` updates project status. It can also publish to Confluence, a shared workspace, if you opt in. | — |
| Clean up | The project bot closes the worker after the merge. | A script checks that the work is in `main` and no local edits remain before the project bot removes the working copy and local branch. | — |
| Release | You decide when to put the change live. | A worker or the project bot can prepare one release pull request. Only you merge it into `prod`. | — |

## One bot per project

[Project-bot](skills/project-bot/SKILL.md) checks for an existing manager before offering one. It learns from approved sources read-only and shows a sourced summary. You choose what it may save privately. Keep client material at its approved source. Existing shared bots, chats and runs stay in place until an owner-led handover. Never run two managers.

If the skill is missing, check your installed kit. Without verified Home support in `/coordinate`, management stays pending. You can still work hands-on. Optional Orca setup needs an installed `/project-bot-setup` and your request.

## Where gstack comes in

[Garry Tan’s gstack](https://github.com/garrytan/gstack) is a separate toolbox. Agent-Stack uses it as shipped. It helps you think through the idea and design, then gives workers a test browser that stays separate from your own browser and accounts.

Without gstack, discovery asks its own questions. You can still write the spec, check it for gaps and keep Ledger records. The technical review before task breakdown and the worker browser tests require gstack.

## Around the loop

### Setting up

| When | Who starts it and what happens | What you do |
|---|---|---|
| First visit | You run `zeroe-start` for a Mac check and one next step. | Follow the suggestion or ask for a practice run. |
| Getting the Mac ready | You ask for `setup-mac`. It checks tools and continues your chosen project with your approval. | Review each change, sign in and handle Mac prompts. |
| Starting from scratch | You ask for `new-project`. It makes a repo from the starter files. | Choose the name and visibility, approve creation and follow the steps to put the branches on GitHub. |
| Bringing an existing project | You or the project bot run `adopt-repo` to find missing pieces. | Check the proposed additions and approve the ones you want. |

### Keeping it running

| When | Who starts it and what happens | What you do |
|---|---|---|
| A worker is stuck | The project bot uses `watch-workers` to check the prompt and handle safe requests. | Answer any trust or permission prompt reserved for you. |
| Work needs a decision | The project bot adds it to `needs-you` and asks you once. | Reply on the project item in Orca. |
| A session is ending with work left | The session uses `handoff` to save progress and the next step. You can also ask for a note. | Ask a new session to pick up the note if you’re working by hand. |
| The Mac restarts | You start `restore-sessions`. Use it for eligible legacy terminal and personal sessions only. Verify ownership first. It lists workers without reopening them. The project bot checks saved work and resumes the task or starts a fresh worker. | Request the restore from an Orca folder with no client work. Handle any trust prompts. |
| You want to see usage | You ask for `usage-report`. It shows recorded time and AI usage. | Choose a month, project, task or role. |

### Undoing a change

Ask in the project chat, “Undo pull request 52,” using your number. The project bot starts a worker with `revert-task`. It opens a new pull request to undo the change on `main` through the same checks. If the change is live, first follow your project’s [rollback instructions](templates/project/docs/runbooks/rollback.md) yourself.

### What runs quietly underneath

| Check or action | What it does |
|---|---|
| Usage check | Checks account limits before starting more work. |
| Memory check | Holds new starts when the Mac has too little free memory. |
| Lock | Lets only one work round run at a time for a project. |
| Merge check | Checks the proposed destination and flags changes that need your decision. |
| Core rules | Loads the shared instructions when a session starts or resumes. |
| Session record | Records starts and ends so the kit can spot interruptions. |
| Copied-code check | When set up, checks for new copies of existing code as a worker finishes. |

## Why it is built this way

- **One role, one power.** You can tell who may assign work, merge a change or put it live.
- **The record lives in files.** The next session can read the plan, evidence and decisions without finding an old chat.
- **One task, one branch, one worker at a time.** Independent changes can run together. A repair stays with the original proposal.
- **Scripts answer yes or no.** The AI makes product and build choices. It records the question, options, choice, reason and how to undo it.
- **Green checks decide when work can merge.** At least one check must pass on that version. Every other check must pass or be skipped. The worker that builds a change reviews it before the pull request, unless you turn that off. More reviews run when you or the project bot asks, including at release. A review never decides a merge.
- **Sessions read only what they need.** In an app project, a worker starts with the code map and opens the files for its task.

## Get started

You need **Orca**, **Claude Code or Codex signed in**, and **a GitHub account**. Check for an existing manager, run or pending offer across your Macs first. Reuse the project bot’s private **Home** in Orca. If unsure, stop. Only if you want a manager and none exists, use **Home → Bots → Create bot** once, choose a neutral name, set its purpose to “Manage one project in Home and wait for my instructions” and leave workspaces empty. From another private bot chat, an installed `/project-bot create <owner/repo>` can offer a card instead. Only you click **Create bot**. Creation installs nothing.

Replace the project and kit placeholders separately. For a new project say it’s new. Send this in the chosen bot’s Home, even before the plugin is installed.

> Set up this Mac for `<project-owner>/<project>` using the kit at https://github.com/<owner>/<repo>. Verify the source and follow its `skills/setup-mac/SKILL.md`. Ask before each change and check the result. For my own project, learn read-only from the main checkout I approve and show me a summary before saving anything.

For a hands-on setup, use the same kit instructions in a terminal without requesting a bot or learning. Keep the kit folder separate from your project.

The kit gives assistants full file and command access, including after a restart. Read the [access rules](docs/guide/2026-12-12-kit-guide.md#every-kit-command) and [automatic actions](hooks/hooks.json) before trusting a folder or hooks. You handle sign-ins, Mac prompts and Orca clicks. If the Codex kit is missing, run the [account installer](skills/setup-mac/SKILL.md#install-or-update-the-kit-for-orca-codex) once in the selected account’s shell with all Codex sessions closed, including the bot. Check hooks in a fresh Orca Codex terminal, then return to the same Home. For an existing kit, preview `setup-mac update --check` even if the version matches. [Second Mac checklist](docs/guide/2026-12-16-second-mac-checklist.md)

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

Standalone commands omit the installer’s backup and verification. Check a fresh Codex terminal on the intended account. The [Codex manifest](.codex-plugin/plugin.json) provides the shared skills without Zeroe hooks on the [tested runtime](docs/testing/2026-12-17-codex-package.md). Claude keeps all four actions. At **Hooks need review** you decide. Keep hooks active. Older chats may still warn. Follow [Codex hook review](skills/setup-mac/SKILL.md#codex-hook-review). Type `$zeroe-agentic:zeroe-start` or choose `zeroe-start` in `/skills`.

### Try a first task in either tool

After setup, return to the same Home and verify the installed skills. Only with a verified bound loop, ask “Add a one-line description to this project’s README.” Look for the pull request and its checks.

## What stays with you

You control releases and live rollbacks, sign-ins, spending, Mac permissions and GitHub settings. You handle changes to GitHub’s automated steps that the merge check sends to you. You decide which client data the kit may use. Client repositories stay read-only. The kit asks before deleting or overwriting anyone’s files.

## Updates and help

- **Update** with `$zeroe-agentic:setup-mac update` in Codex or `/zeroe-agentic:setup-mac update` in Claude Code. Check the proposed changes before you approve them. [Follow the restart steps](docs/guide/2026-12-12-kit-guide.md#updating-the-kit) before resuming work.
- **Get help** by asking in your project’s private Home. For setup, ask “What’s missing on this Mac?” or read the [kit guide](docs/guide/2026-12-12-kit-guide.md). The [project scoreboard](docs/KIT_BUILD_STATUS.md) shows what’s built. The [kit map](docs/2026-12-11-kit-map.md) explains how the parts work together.

## Inside this repository

| Where | What you’ll find |
|---|---|
| [Plugin](.claude-plugin/) | The files both tools read to install the kit |
| [Skills](skills/) and [bots](bots/) | Instructions for each job and conversation |
| [Reviewers](agents/) and [hooks](hooks/) | Reviews and automatic actions |
| [Templates](templates/) and [schema](schema/) | Starter projects and database designs |
| [Checks](.github/workflows/) and [examples for testing](evals/) | How changes and skills are tested |
| [Working rules](CLAUDE.md), [guides](docs/) and [contract](KIT-CONTRACT.md) | How to work here and when to ask the owner |

[Open work](KIT_OPEN_ITEMS.md) · [Decisions](docs/2026-12-06-decisions.md) · [Session records](docs/briefs/)
