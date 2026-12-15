---
name: discovery
description: Turn an idea or a client conversation about a new project into a product design and a spec the loop can build from. Use when someone says "we have a new client project, help me scope it", "I have an app idea, where do we start" or "the client wants to change the spec". It brainstorms with gstack /office-hours (one numbered batch of questions, each with a recommended answer), researches where needed, writes a page tree in Confluence through the Confluence page skill, builds clickable screens on the seed data for the client to agree, writes the client facts home and the dated repo spec with its acceptance criteria, Security and data, Quality targets, a "Changes" table and the sign-off line, then runs prd-ready-check. A person runs it in their own session; it is not an automatic writer. Use when someone types /discovery, asks to start a project from scratch with no PRD yet, or brings a change request to a spec discovery wrote. Not for planning one feature in a project already under way ("plan this feature" is gstack's /plan-eng-review), and not for checking a PRD that exists ("is this PRD ready" is prd-ready-check).
argument-hint: "<project or idea> | change <spec file> | short"
---
# /discovery

## Options

Run bare, or with an option this skill does not know, it shows this table and asks which.

| Option | What it does |
|---|---|
| `<project or idea>` | Start discovery for that project: from the conversation to a Ready spec. |
| `change <spec file>` | A change request to a spec this skill wrote: a "Changes" row, a new sign-off, a ready check on the changed part. |
| `short` | Same result, tables only, no teaching. |

This is the front end of a project (step 0 of the loop, `docs/2026-12-06-agentic-loop.md`). It turns a conversation with the person, and the client's calls and messages where they have them, into two things:

- **The product design**, a local draft or opted-in Confluence page tree (decision 47).
- **The build contract**, in the repo: one dated file, `docs/YYYY-MM-DD-prd-<name>.md`, with the Build Brief and the acceptance criteria. Workers build against this file, and reviewers check against it, because a page can change during the build and a commit cannot (decision 47).

Words used here, once:
- **Page tree**: a parent Confluence page with child pages under it, like a folder with documents in it.
- **Build Brief**: the one page a builder starts from: what to read first, what to build, the sample data and how to tell it is right.
- **Client facts home**: the folder in the repo where facts about the client live, `docs/client/` by default, one file per topic. Workers read facts there instead of guessing.
- **Sign-off**: the line that records the client agreed to this exact version of the spec, by its commit.

## Who runs it

A person runs discovery in Codex or Claude Code. Project workers never run it. A dispatched Knowledge bot does not count as a project worker. It may draft only the brief, questions and PRD in its private inbox and return them through the orchestrator. Skip publishing, project writes, prototypes and external tools for this draft. The person handles publication and sign-off. It is not part of the loop and not an automatic writer: `status-sync` stays the only skill that writes Confluence after a merge (decision 82). This skill writes Confluence pages only while a person runs it, and only through the Confluence page skill (`confluence-page-manager`), so the pages follow Zeroe's structure and taxonomy guide.

`short` (decision 88): the same steps and the same stops, tables only, no teaching text.

## How it talks

Every step is one table row, as `/new-project` does (decision 91):

| Step | What I found | What I'll do and why | What you need to do |
|---|---|---|---|

It stops where the person has something to decide or give: the answers to the question batch, a yes before a Confluence page is made, the design system, which screens the client agreed, the client's sign-off, marking the spec Ready. It ends with a summary table of every page and file it wrote.

## Templates

The page tree and the repo file come from `templates/` beside this file. They hold no client names or content: every blank is a `<<...>>` marker.

| Template | Becomes |
|---|---|
| `2026-12-12-parent-page.md` | The parent page: properties, Summary, Start here, the pages, navigation, build sequence, decisions the design needs |
| `2026-12-12-child-model.md` | The model page: stages, rules, objects, fields and views, the data model, AI and interaction behaviour, which part serves each stage |
| `2026-12-12-child-flow.md` | One flow page per way the client's people work |
| `2026-12-12-child-screens.md` | One screens page per area of the product |
| `2026-12-12-child-references.md` | References: research, what the client's calls settle and leave open, a guide to any existing product |
| `2026-12-12-build-brief.md` | The Build Brief page |
| `2026-12-12-repo-prd.md` | The repo file `docs/YYYY-MM-DD-prd-<name>.md`: the build contract, with Security and data, Quality targets, the "Changes" table and the sign-off line |

The repo file keeps the numbered sections of the project's PRD template (`docs/2026-12-06-prd-template.md` in a project made with `/new-project`), so `prd-ready-check` reads both the same way.

## The steps

Do them in order. Each is one row of the step table.

### Step 0: Ledger first

Every discovery session is a Ledger session with a brief and a close-out, design and prototype rounds included (decision 54). If the project repo has no Ledger yet, set it up before anything else: `/new-project` does it for a new repo, `/zeroe-ledger bootstrap` for an existing one. Then open this session with `/zeroe-ledger open` and close it with `/zeroe-ledger close` at the end. If there is no project repo yet, make it first with `/new-project`: the client facts home and the repo spec need it.

### Step 1: brainstorm with `/office-hours`

If installed, use gstack `/office-hours` on the idea. Otherwise use the questions below directly. Questions to the person come in **one numbered batch**, each with a recommended answer the person can accept by its number (decision 18). The one exception: a question whose answer is a client fact that neither the client facts home nor the conversation holds gets no recommended answer. It says "not known: please tell me" instead. Never a drip of one question at a time. Ask only what changes what gets built: who uses it, the problem, the ways people work today, what is in and out, the data, the systems it meets, the client's rules, what "done" looks like. Client calls and messages may be used where the work needs them (decision 49); a client repo stays read-only.

### Step 2: research where needed

Where the answers leave a gap the person cannot fill (a market, a rule, a third-party system's API), research it with a research skill and name each source and the date read. Ground third-party facts in current primary docs, never in memory (the Contract's "Ground in current docs"). The findings go on the references page.

### Step 3: write the page tree in Confluence

If Confluence is off or unavailable, keep the same sections in the local draft and continue. Use that draft wherever later steps refer to pages. For an opted-in project with the connector available, show the tree as a table (page, kind, what it settles) and wait for the person's yes. Then write it with the Confluence page skill, under the project's space, from the templates: the parent page, the child pages of four kinds (the model; one flow page per way the client's people work; one screens page per area; references) and the Build Brief. The build sequence on the parent page is, by default: the front end on made-up data, reviewed with the client; the data model; the integrations; the back end wired in one stage at a time.

### Step 4: acceptance criteria a test could run

Give every feature acceptance criteria written as checks a test could run: given, when, then, with the data and the expected result. Each criterion starts with its ID, `AC-<n>:`, numbered once through the whole PRD (`AC-1:`, `AC-2:`, and on, not restarting under each feature or flow page) and never reused, so tests and reviews can cite it; `prd-ready-check` fails a criterion with no ID. A criterion with no measure ("fast", "easy") is rewritten until a test could pass or fail it. The tests run against the app on localhost with the project's seed data: there are no hosted previews for now (decision 102).

### Step 5: Security and data

Add the "Security and data" section (decision 25): what data the product holds and how sensitive it is, where it lives, who can see and change what, how people sign in, where each secret lives (never its value), how long data is kept and how it is deleted, what goes to third parties, and what is logged (never personal data). The rules these answers feed are in the kit's control map, `docs/2026-12-13-security-control-map.md`, tied to SOC 2 and ISO 27001; workers load it through the `secure-build` skill.

### Step 6: Quality targets

Add the "Quality targets" section with Zeroe's defaults, which the person changes per project and says why (G3):

| Target | Default | How it is checked |
|---|---|---|
| Accessibility | WCAG 2.2 AA | An automated accessibility check on each screen, plus a keyboard-only walk of the main flows |
| Speed | The largest content shown within 2.5 seconds on a mid-range phone | A mobile performance run (for example Lighthouse's mobile setting, which emulates a mid-range phone on a slow network) against the local build |
| Browsers | The last two versions of Chrome, Safari, Edge and Firefox | The main flows run in each |
| Widths | Phone and desktop: 375 px and 1280 px wide | A screenshot of each screen at both widths |

`prd-ready-check` has a matching item, and the QA reviewer checks a change against these targets where the change touches what they cover.

### Step 7: the prototype: clickable screens on made-up data, agreed with the client

Before the build contract is copied into the repo, the main screens are built as clickable screens on made-up data and reviewed with the client (K2). A client sees what they are agreeing to, and the screens they agree become the first stage of the build. Skip this step only for a project with no screens; then write "not applicable (no screens)" in the spec's "Agreed screens" section.

Words used here, once:
- **Prototype**: screens a person can click through, with made-up data behind them, before the real data model exists. Like a show home: every room is there to walk through, but nobody lives in it yet.
- **Seed data**: the project's made-up records in `scripts/seed/`, loaded by `bash scripts/setup.sh`. Every name and number is invented.

1. **Choose the design system** (decision 86). `zeroe-design-system` for Zeroe's own products; otherwise the project's own `DESIGN.md`, written with gstack's `/design-consultation`. Write the choice on the `Design system:` line of the repo's `CLAUDE.md` and in the spec's "Design system" section. Until the design system library exists (plan task "Start the design system library"), the person names it by hand. super-designer is always the method for building and fixing screens, whichever look is chosen (decisions 55 and 86).
2. **Build the main screens** with the zeroe-design-system plugin's prototype skill and super-designer's Build mode: one screen per area on the screens pages, each clickable through the flows on the flow pages. Where the look is open, gstack `/design-shotgun` gives versions to compare first. Use only the design system's tokens and components. The screens pass super-designer's Ship gate before the client sees them.
3. **Made-up data only, from `scripts/seed/`.** Add the records the screens need to the project's seed files, never a client's real record, so the prototype and the build use the same records. A screen never holds its own private copy of sample data.
4. **The screens live in the repo**, in the app's own front-end folders, so the build carries on from them rather than starting again. Write where they live on the `Screen files:` line of `CLAUDE.md`, as glob patterns separated by commas, for example `Screen files: src/app/**/*.tsx, src/components/**/*.tsx`. Keep the line plain, as the template has it: the coordinator's review reads it as written to decide which pull requests get the design reviewer (`agents/design-reviewer.md`).
5. **Review with the client on localhost** (decision 102): the person runs the app with `bash scripts/setup.sh` and shows it from their own Mac. There is no hosted preview for now. Where a worker takes the screenshots, it uses gstack's headless browser as the worker rules say (decision 101): `GSTACK_SKIP_ASIDE=1`, its own empty profile, `localhost` only, seed accounts only.
6. **Refine in rounds.** Every round, building or changing screens, is its own Ledger session with a brief and a close-out (decision 54), and its own pull request.
7. **Record what the client agreed.** Take a screenshot of each agreed screen at both widths in the Quality targets (375 px and 1280 px wide), saved as `docs/screenshots/agreed/YYYY-MM-DD-<screen>-<width>.png`. List each screen in the spec's "Agreed screens" section: the screen, its screenshot paths and the date the client agreed. The sign-off line in step 10 covers the list. Never write a screen in as agreed before the person tells you the client agreed it.

### Step 8: write the client facts

Write what the client told you into the project's client facts home: `docs/client/` in the repo by default, one file per topic: `systems.md` (the systems the product meets), `data.md` (what data exists and its shape, never the records), `limits.md` (volumes, budgets, deadlines, technical limits) and `rules.md` (business and legal rules). **No secrets and no customer records**: say where a secret lives, and describe data by its shape. One Confluence page per client instead only when several repos share the facts. Make sure the repo's `CLAUDE.md` has the line `Client facts: docs/client/` (or the page's link) naming it (G43); the starter template has it. `prd-ready-check` item 5 and the security reviewer read it.

Reading facts out of a call transcript is the `knowledge-extraction` skill's job. After each conversation you read (a call transcript, a message thread or a document), call `knowledge-extraction` on it: with no context graph it writes these topic files, each fact with its source and date, as a pull request on the project's repo. Facts the person tells you in this session, with no document behind them, you write to the files yourself, with the source and date of each.

### Step 9: the build contract in the repo

Copy the Build Brief and the acceptance criteria into the repo as `docs/YYYY-MM-DD-prd-<name>.md`, from `templates/2026-12-12-repo-prd.md`, today's date and a short name. Fill in every section, the "Design system" and "Agreed screens" sections from step 7. Link the Confluence parent page at the top. Commit it on the discovery session's branch. This file is the build contract the loop checks against (decision 47).

### Step 10: sign-off

The file ends with the line:

`Client sign-off: <name>, <date>, <commit of this file>`

Filled in once the client agrees: the client's name, the date they agreed, and the commit of this file they read (its last commit before the sign-off line was added, from `git log -1 --format=%h -- <file>`). Never fill it in for the client: the person tells you who agreed and when. An internal project writes `Client sign-off: internal`. A project is a client project when the `Client:` line in the repo's `CLAUDE.md` is filled in, or the spec names a client; `Client: internal` counts as internal. `prd-ready-check` says NOT READY for a client project's spec without the filled-in line (G1), or, when it has screens, without its "Agreed screens" list.

### Step 11: ready check

Run `prd-ready-check` on the repo file. On NOT READY, put the failed items to the person as one numbered batch with a recommended answer each (except a client fact that nothing holds: "not known: please tell me", as in Step 1), fix the spec and run it again. On READY, **the person** marks the spec Ready (they change its status line to exactly `Status: Ready`). Never mark it Ready yourself. Then the loop takes it: the coordinator's round queues the ready check and `task-breakdown` (the loop doc's step 3).

## Change requests (G2)

`/discovery change <spec file>`. A change is a pull request to the dated spec file, never an edit in place without one:

1. Add a row to its "Changes" table: what changes, why, who asked, the date.
2. Change the sections the request touches, and the Confluence pages they came from (through the Confluence page skill, with the person's yes). A changed screen goes through step 7 again: a new round, a new screenshot and a new date in "Agreed screens".
3. Replace the sign-off line with a new one for the changed file (or `internal`).
4. Run `prd-ready-check` on the changed part.
5. Once the pull request merges, the coordinator re-plans only the tasks the change affects (`task-breakdown` says how). Every worker spec records the commit of the spec file it was written against, so a task already running finishes on that version.

## Estimates (G4)

`task-breakdown` gives each task a size, S, M or L. Once ten tasks of a size have run, `usage-report` prints their typical hours and tokens, so the next spec's tasks can be estimated from the same sizes. Until then, say there is no estimate yet; never make one up.

## Rules

- Questions to the person come in one numbered batch, each with a recommended answer (decision 18).
- Confluence pages only through the Confluence page skill, only while a person runs this skill, and only after their yes (decision 82).
- Never a secret or a customer record in the repo or in Confluence. Record where a secret lives.
- A client repo stays read-only (decision 49). The kit's templates hold no client names or content.
- Never mark a spec Ready, never fill in the client's sign-off and never mark a screen agreed yourself: all three are the person's.
- The prototype runs on made-up data from `scripts/seed/` only, on localhost (decision 102).
- Client facts come from the client facts home or the conversation; if a fact is in neither, say so and ask. Never guess.
- Every session is a Ledger session (decision 54).
