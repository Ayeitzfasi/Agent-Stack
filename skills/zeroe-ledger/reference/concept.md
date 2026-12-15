# Project Ledger — the concept

A lightweight project operating system. A small set of living documents, each with
exactly one job, plus a session cadence that keeps them honest. Publishing is **a
per-project choice, not a built-in**: a mirror adapter (`none` for local-only, the
default; `atlassian` for Confluence + Jira; room for others) publishes the state
one-way where a team can read it. Alfred Intel extracted it from two of its projects that independently arrived at the
same shape.

## The problems it solves

1. **Vision/reality blur.** On any roadmap or architecture diagram, a built node and
   a dreamed node render identically. Left alone, a project's story drifts ahead of
   its truth. The scoreboard exists to stop that — every node carries an honest
   status label so nobody mistakes `Planned` for `Live`.
2. **Cold-start amnesia.** A long build arc holds enormous working context — the
   deployed state, the gotchas, the open questions. When the conversation resets or a
   new person picks it up, that context is expensive to re-derive from commits. The
   ledger holds it durably.
3. **Invisible status.** Stakeholders shouldn't have to clone the repo to learn the
   roadmap or what shipped. When a publishing mirror adapter is configured, it pushes
   both the roadmap and the open items to where the team already looks (e.g. Confluence
   + Jira). Solo or local-only projects skip this — the files in the repo are enough.

## The invariants (the actual product)

The files are just paper. These disciplines are what make it work:

- **Status honesty.** Every capability is pinned to an honest label on a fixed
  spectrum: *proven-live → built-but-unproven → planned → speculative*. The exact
  words flex per project (`Live / Current / Planned` for deployed software;
  `Current / Built-mock / Planned / Research` for greenfield), but the spine is the
  same. Uncertain is marked uncertain, never optimistic. The same honesty shows up at
  the response level: every `/zeroe-ledger` mode ends with a one-line 🟢/🟡/🔴 status signal so
  "where are we" is legible at a glance (see SKILL.md → Status signal).
- **Paired session cadence.** Work happens in sessions. Each opens with a **brief**
  (one bounded goal, intent before code) and closes with a **close-out**
  (disposition, evidence, what's next). The close-out reconciles the canonical files.
  The journal is append-only; the scoreboard and queue are mutable.
- **The Contract binds the agent.** A standing set of rules of engagement governs how
  any agent works on the project: stop on uncertainty (ask, never guess), no
  destructive action without an in-the-moment human yes, a senior-engineer quality bar,
  grounding in current primary docs (don't assume from memory), and the honest-status
  obligation above. It also defines **autonomy** as an opt-in exception to stop-on-
  uncertainty: when the operator authorizes it, the agent proceeds through ordinary
  ambiguity by logging stated assumptions in the ledger (open items + close-out) — the
  destructive floor and honest status never lift, so autonomy never costs honesty.
  In the Zeroe loop the operator is the coordinator for a worker, and the owner for the
  coordinator; the coordinator authorizes autonomy for every session it starts, so in
  the loop autonomy is the default and unclear points are decided and logged, never asked
  (Zeroe decision 32). Amended by appending dated entries, never rewritten. The cheap guardrail that ships in
  both tiers. So the rules are
  in-context at the start of every session — not just sitting in a doc someone has to
  remember to open — `bootstrap` wires a pointer to the Contract into the project's
  agent-context file (`CLAUDE.md` / `AGENTS.md`): a short section with the load-bearing
  rules in brief and a link to the full `<PREFIX>-CONTRACT.md`.

## The artifacts

The **Tier** column marks what `bootstrap` scaffolds — `both` (minimal + full) or
`full` only.

| Artifact | Role | Tier | Mutability | ID scheme |
|---|---|---|---|---|
| **Contract** | The rules of engagement for any agent — stop-on-uncertainty, no destructive action without a human yes, the senior-engineer quality bar, honest status. The governance layer. | both | Amend-only (dated) | — |
| **Frame** | What we're building and why — thesis, destination architecture, the editorial constraints. The stable north star. | full | Rare edits | — |
| **Scoreboard** (Build Status) | Where are we — every node pinned to a status, the session that touched it, what's next, plus the *live operational state* to carry between sittings. **The "start here" file.** | both | Every session | status labels |
| **Queue** (Open Items) | What's next — deferred scope, hardening, open questions, each with a stable ID and a **trigger** (the condition that should reactivate it). Plus a resolved trail. | both | Every session | `X-#`, `OQ-#` |
| **Variance Log** | What diverged from intent — `V-#` shipped/operational variances (a wrong default, an infra reality the plan missed) and `VAR-#` documentation concerns (a claim that's stale or best-match and could be mistaken for confirmed fact). | full | As it happens | `V-#`, `VAR-#` |
| **Bugs Log** | Defects found, reported, and fixed. Distinct from the variance log: a *defect was found and fixed*, not a design/doc divergence. New bugs under Open; fixed bugs move to Fixed keeping their ID. | full | Every session | `BUG-#` |
| **Runbook** | Operational procedures — how to deploy, reach live state, roll back, troubleshoot. | full | On infra change | — |
| **Testing Procedure** | How to run the tests, what harnesses exist, pass/fail criteria. | full | On test-setup change | — |
| **Research** | All project research — deep-dives, comparisons, explorations — in `docs/research/` with an index doc. Grows over time. | full | Grows | — |
| **Journal** (Briefs) | The session record — one `BRIEF-session-NN` (intent) paired with one `SESSION-NN-close-out` (outcome). The narrative spine of how the project actually went. | full | Append-only | session NN |
| **Index** | The README "Where are we?" block — the front door that points at all of the above in one place. | both | On bootstrap | — |

Optional 8th artifact: the **Digest** (`docs/digests/`) — per-window summaries for
stakeholder visibility. Generated on demand by `/zeroe-ledger digest` (not on every close),
each one synthesizes what shipped and what's pending over a time window from the session
close-outs and the resolved queue. Full tier (it reads the journal); local-first, then
mirrored if a publishing adapter is configured.

Optional extra: a **context handoff** for cold-starting a fresh conversation, when the
working context outgrows the scoreboard's live-state block. Fold it into the
scoreboard until it earns its own file.

## The ID schemes

Stable IDs are load-bearing — they let a trigger or a cross-reference survive across
sessions. Conventions:

- **Open items:** a short project prefix + number. `A-1` (admin work), `#73` (engine
  item), `OQ-1` (open question). Items move Open → Resolved but **keep their ID** and
  gain a one-line resolution. IDs are never recycled.
- **Variances:** `V-#` for operational variances, `VAR-#` for documentation concerns.
  Kept distinct on purpose — one is "the system surprised us," the other is "the docs
  might mislead someone."
- **Bugs:** `BUG-#` for defects found and fixed. Kept distinct from variances on
  purpose — a bug is "a defect was found and fixed," a variance is "the plan or system
  diverged from intent." Bugs move Open → Fixed but keep their ID. Never recycled.
- **Sessions:** zero-padded `NN`. A brief and its close-out share the number.

## The session loop

In the Zeroe edition the loop is split between the coordinator and the worker, so many
tasks can run at once and each keeps its own session:

```
reserve   →  the coordinator hands out session NN and the branch session-NN-<item>-<slug>
(coordinator)   (recorded outside the repo, in ~/.zeroe-agentic/ledger/)
          │
          ▼
open      →  BRIEF-session-NN (bounded goal), on the worker's branch
(worker)
          │
          ▼
            do the work
          │
          ▼
close     →  SESSION-NN-close-out (disposition + evidence + what the reconcile should
(worker)      change), on the worker's branch. No shared file is touched.
          │
          ▼
            pull request → checks → merge into main, with a merge commit
          │
          ▼
reconcile →  scoreboard (Current, with the merge commit) · queue · variance · bugs ·
(coordinator)   counter, on a branch of its own, merged like any worker's pull request
          │
          ▼
publish   →  via the mirror adapter (none = local-only default; atlassian = Confluence + Jira)
          │  + optional chat ping (notify.slack / notify.google-chat)
          ▼
            🟢/🟡/🔴 status signal
```

## Concurrency — many journals, one poster

The canonical files (scoreboard, queue, variance log, bugs log, sync map) still have
**one writer: the reconcile**. This is the same single-poster rule as an accounting
ledger — many journals, one posting — and it is what keeps the scoreboard a single honest
truth instead of a merge artifact.

What changes in the Zeroe edition is who writes the journals. Upstream, one session was
open at a time and its close did both jobs, so parallel work had to share one session.
Here each task is a session of its own. Its brief and close-out are files only it writes,
on its own branch, so any number can be open at once. Session numbers are handed out
ahead by `reserve`, so two tasks never get the same one. Item IDs (`X-#`, `OQ-#`, `V-#`,
`BUG-#`) are minted only at the reconcile: a close-out proposes new items with labels of
its own (`new-1`, `new-2`), and the reconcile gives them their IDs. This is the
multi-writer design upstream's `BACKLOG.md` deferred as B10, built for the loop.

A subagent a worker starts is still part of that worker's session, never a session of
its own.

## The mirror (adapter-based)

Git is always the source of truth. Publishing is a **per-project adapter** (`none` for
local-only, `atlassian` for Confluence + Jira, room for others) chosen at bootstrap and
stored in `.ledger/ledger.json`. With `none`, the local files are the whole ledger. When
a publishing adapter is configured the mirror is generated, **one-way**, refreshed on
close, and never read back — keeping the discipline where the work happens and avoiding
two-master drift. The mapping a publishing adapter implements:

- **Roadmap** (the forward view) = the scoreboard's `Planned` nodes + the open-items
  queue + "what's next." Published as the *Build Status* and *Roadmap & Open Items*
  pages, and mirrored to a tracker (e.g. Jira) as issues.
- **Work done** (the backward view) = the session close-outs + the resolved trail +
  the proven-trail. Published as the *Session Log* pages.

Idempotency comes from a committed sync map (`.ledger/ledger.json`) holding each
page's ID and each open item's key under `mirror`. First publish creates; every publish
after updates by ID. No duplicates. Adapter contract + per-adapter procedure in
`adapters/`.

Distinct from the mirror are **notifiers** (`notifiers/`): a notifier *pings* a chat space
(Slack and Google Chat today) when a `digest` or `close` lands. It is not a mirror — it
keeps no durable state and isn't idempotent (a ping is a stream, not a synced page) — and
it **composes** with whatever adapter is set, so a project can mirror to Confluence *and*
ping a chat space, or run `none` and still ping. Each notifier is independent — enable
whichever a project uses. Configured under `notify`; secret read from an env var, never
committed; fails soft so a missing webhook never blocks the source-of-truth write.

Both the mirror and notifiers are **capability switches** — independently on/off per
project — and they degrade gracefully: a function that's disabled is a silent no-op, and
one that's enabled but whose dependency is missing at runtime runs local-only and reports
the gap honestly rather than failing. The local ledger never depends on any integration;
that's what lets the same skill serve a fully-offline solo repo and a Confluence-mirrored
team project without changing the discipline.

## Maintenance rules

- Update the scoreboard when a node changes status, when something is
  deployed/verified, or when a capability lands. Keep `Live` honest.
- A scoreboard node is a capability a stakeholder would ask about. Split a node when a
  single honest label no longer covers it; merge nodes nobody asks about separately.
- Give every open item a **trigger**, not just a description — the condition that
  should pull it back onto the active path.
- When something diverges, write it in the same session's close-out, while the gap is
  fresh; the reconcile moves it into the variance log.
- Reconcile the merged sessions together at batch end or daily. Publish only if enabled. A node becomes `Current` only at the reconcile, with its merge commit:
  never "Current once PR #n merges".
