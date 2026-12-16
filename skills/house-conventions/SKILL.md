---
name: house-conventions
argument-hint: "stack | layout | naming | branches | data | errors | tests | reuse | short"
description: Zeroe's house rules for how code is built, with its defaults for stack, folder layout, naming, data access, errors and logging, tests and reuse. Use when someone asks "how do we usually build this", "which stack should this project use" or "where should this file go". Use before writing or reviewing code in any project, and when choosing a new project's stack. Not a review or test of a change itself. "Review my changes" is gstack's /review, "QA this" is gstack's /qa, and "QA the design" is super-designer.
---
# House conventions

## Options

Run bare, or with an option this skill does not know, it shows this table and asks which.

| Option | What it shows |
|---|---|
| `stack` | The default stack and its checks. |
| `layout` | Folder layout. |
| `naming` | Naming. |
| `branches` | Branches and releases. |
| `data` | Data access. |
| `errors` | Errors and logging. |
| `tests` | Tests. |
| `reuse` | Reuse. |
| `short` | Same result, tables only, no teaching. |

These are defaults, not overrides.

A worker loads the `secure-build` skill together with this one before writing code: this skill says how code is built, `secure-build` says which security rules it is built to.

- In an existing repo, its own conventions win: its `CLAUDE.md`, its contract and the patterns in its code. Use this skill only to fill gaps.
- In a new project, follow this skill unless the project's `CLAUDE.md` says otherwise, with a reason.

When reviewing code against this skill:

- Report only what breaks a rule written here, with the rule it breaks. A style preference is not a finding.
- Name each broken rule by its own term in this skill: the shared error class by its name (`AppError` in the default stack), the data layer by its folder (`services/`).
- Review the files you were given. A file that is missing from what you were given is not a finding: say you did not check it.
- If the code follows the conventions, say so plainly.

Drawn from four Zeroe repos read on 6 December 2026: a client renewal agent, a content-led delivery portal, a web front end and a Cloudflare app platform.

## Stack

The stack is chosen per project. Before the first task, write the choice and the reason in the Stack line of the project's `CLAUDE.md`.

The default, when it suits the project, is the Cloudflare app platform's stack:

- TypeScript everywhere.
- Cloudflare Workers for the server, with Hono for routes.
- Cloudflare D1 for the database, changed only through numbered migrations.
- React with React Router, built with Vite and served by the same Worker.
- zod to check every input.
- Vitest for tests, run against a real local D1.

Why it is the default: free plans first (decision 12), and Cloudflare is already where previews and the context graph live.

Choose something else when the project needs it:

| When the project | Use |
|---|---|
| joins an existing codebase | that codebase's stack, for example Next.js in the web front end |
| is mostly content pages | Astro, as in the delivery portal |
| needs a large relational database, long-running jobs or heavy agent workflows | Node with PostgreSQL in a container, as in the client renewal agent |

Any paid service or plan needs the owner's yes and a written reason (decision 12).

Checks for the default stack come with the starter template, and `scripts/check.sh` runs them all: `npm ci`, `tsc --noEmit` with strict mode, eslint (flat config), `prettier --check`, `npm test` (Vitest), `npm audit --audit-level=high`, and a licence check of the shipped `dependencies` against `licences-allowed.txt` (MIT, Apache-2.0, BSD-2-Clause, BSD-3-Clause, ISC, 0BSD; GPL and AGPL fail). Tool versions are pinned in `package.json` and kept current by Dependabot, weekly and grouped. A project on another stack replaces these config files and the commands in `scripts/check.sh` with its own type check, linter, formatter, tests, vulnerability and licence checks, and names them in its `CLAUDE.md`.

## Folder layout

For the default stack:

- `src/worker/index.ts`: the server's entry point. A comment at the top lists every route group.
- `src/worker/routes/`: one file per route group. Routes check input and call services. No SQL here.
- `src/worker/services/`: one file per domain, such as bookings, payments or people. Every business rule and every query lives here.
- `src/worker/lib.ts`: shared server helpers: the error class, new IDs, not-found.
- `src/app/`: the React app.
- `src/shared/`: types and pure functions used by both the server and the app.
- `migrations/`: numbered SQL files, such as `0005_bookings_by_end.sql`.
- `test/`: tests, named after what they test, such as `bookings.test.ts`.
- `scripts/`: developer scripts. Any sample data here is made up.
- `docs/`: the PRD, decisions and research.

Other stacks follow their framework's layout but keep the same split: routes, services that hold the queries, shared code, migrations, tests.

## Naming

- Commits follow Conventional Commits, as the web front end does: `type(scope): description`. Imperative, lower case, no full stop. Types: `feat`, `fix`, `refactor`, `test`, `docs`, `chore`, `build`, `ci`, `perf`, `style`, `revert`. Example: `fix(bookings): refuse a stay that overlaps a block`. The body says why, in one or two lines.
- Pull request titles use the same format, because the merge commit takes the title.
- Branches: one per task, lower case with hyphens, saying what the task does, such as `add-booking-holds`.
- Files: named after the one thing they hold. Follow the repo's pattern for multi-word names: one repo uses camelCase (`eventTitles.ts`), another uses hyphens (`advisor-access.mjs`).
- Database: tables in snake_case and plural (`bookings`, `payments`), columns in snake_case, an `id` primary key, and `created_at` and `updated_at` where rows change.

## Branches and releases

This section applies in every repo, existing ones included.

- Every repo has two branches that last: `main`, where work is merged and checked but not live, and `prod`, which is what goes live. A new project starts with both.
- Prefer a pull request for CI. Direct pushes to non-deploying `main` are allowed. In a repo with a coordinator run, the coordinator merges after green CI and merge-check on the same head (decision 115). Without a run, a hands-on session follows core rule 8.
- Workers, coordinators and hands-on sessions under core rule 8 may open or refresh one release pull request from `main` into `prod`. Only a person merges it. Agents never merge it, enable auto-merge, push to `prod` or deploy. Only a push to `prod` deploys. A merge into `main` deploys nothing. CI runs the tests on every pull request into either branch.
- The project's `CLAUDE.md` says how it goes live, in its Production line.
- In an existing repo where `main` deploys to production, agents do not merge. They stop at the open pull request until the owner agrees how to split it.
- Example: the client renewal agent's deploy workflow tests every pull request and deploys only on a push to `prod`.

## Data access

- One way in. Every query lives in the data layer: `services/` in the default stack, the one database module in the client renewal agent. Routes, pages and components never hold SQL.
- Queries are always parameterised (`?` or `$1`). Never build SQL by joining strings with input.
- A query that reads customer or tenant data filters by its owner, such as `property_id`, inside the query.
- A rule about data, such as "no two bookings on the same night", is checked inside the same statement that writes. Never read, decide in code, then write.
- Schema changes go in a new numbered migration. Never edit one that has already run.

## Migrations

- Every migration has an undo file of the same name in `migrations/undo/`, which reverses it exactly. `scripts/check.sh` applies each migration to an empty local database, undoes it, checks the schema is back as it was, and applies it again; then it undoes them all, newest first. It does nothing when there is no `migrations/` folder.
- Expand, then contract, across two releases. The first release only adds: a new table, a new column that may be empty, a new index. The code that uses it ships in that release or later. Removing or renaming (the contract) waits for a later release, once no running code uses the old shape. So rolling back the code never needs a database change.
- A task that changes the schema lists `migrations/` in its files. Two tasks that both list it are never run at the same time, so two migrations never take the same number.
- A release with a migration follows the back up, apply, check and undo steps in `docs/release-checklist.md`. Remote migrations need the owner's go-ahead each time.
- Sample and demo data never touch a remote database. Remote migrations, deploys and secret changes need the owner's go-ahead each time.

## Errors and logging

- One error class for expected failures. It carries an HTTP status, a short code and a plain message, such as `AppError(409, 'dates_taken', 'Those dates are already booked or blocked')`. One handler turns errors into responses, such as `app.onError` in Hono.
- Messages for users are plain sentences that say what to do next. They never show stack traces, SQL or internal names.
- Log what happened and how many: `Backfill stored 3 missed calls`. Log failures with a short label: `console.error('Tidy-up failed', e)`.
- Never log passwords, tokens, keys, session cookies, personal data such as names, phone numbers or email addresses, customer records, or whole request bodies.
- Comments explain why, not what, and name the decision or measurement behind them.

## Tests

- Every feature ships with tests for its rules: the normal case, a wrong input, and the rule that matters most. Every test must fail if the behaviour it covers is removed, a safety rule's test above all: assert what should happen, not only that a message is absent, and see it fail once against the old code.
- A check you ran by hand or in a throwaway script to prove a change goes into the repo as a test, so CI keeps running it.
- Tests run against a real local database, not a mock of it: Vitest with local D1, or PGlite for PostgreSQL.
- The pull request says which test command ran and what it reported.
- A repo with its own test rule keeps it. The client renewal agent runs `npm test` only when the operator asks.
- Passing tests are not proof a feature works for the client. Done means checked against the real target, and status says so honestly.

## Reuse

Before writing a function, component, hook, table, column, test helper, or a pattern such as a regex, a flag list or a file check:

1. Search the repo for its name, its synonyms and the job it does.
2. Look first in the shared places: `src/shared/` for types and pure helpers, `src/worker/lib.ts` for server helpers, `services/` for anything about a domain, the schema and migrations for tables and columns, and `package.json` for libraries already installed.
3. Reuse or extend what exists. If a new one is needed, say why in the pull request description.
4. Write a pattern once. When the same regex, flag list, file check or loader block is needed in a second place, even in the same file, give it a name and use the name in both places.

The duplicate-code check is `npm run dupcheck`: jscpd 5.4.3, pinned in each project's `package.json` and set up in `.jscpd.json` (decision 44). It compares the branch with `origin/main` and fails on copies the branch adds. Run it before every pull request and check the CI result on the submitted head. Claude and legacy Codex also have a worker Stop hook. The skills-only Codex package has no end-of-turn warning. A copy that must stay is wrapped in `jscpd:ignore-start` and `jscpd:ignore-end` with the reason in a comment. A repo with no `dupcheck` script runs `npx jscpd@5.4.3 --no-tips --reporters ai .` instead. The `zeroe-agentic:reuse-reviewer` agent reports what gets through.

## Do not

- Write a second version of a file to avoid changing the first, such as a name ending in `2` or `v2`. Change the one file, or say why both must exist.
- Add a library for a job an existing dependency already does, such as a second data-fetching or form library.
- Commit secrets or `.env` files. Secrets go in a git-ignored file such as `.dev.vars`, or the platform's secret store. Only an `.env.example` with names and no values is committed.
- Keep throwaway folders, prototypes or exports in the repo. `docs/` holds writing, not copies of the app.
- Pile files flat into one folder. Group them by domain.
- Edit a spec or a test to make a failing test pass.
- Let the model decide what the backend or a person owns, such as prices, availability or approvals.
