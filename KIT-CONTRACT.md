# Agent-Stack contract

> The **Contract**: the standing rules that govern how any agent (Claude Code or
> otherwise) is allowed to engage with this project. Read it before acting; it binds
> every session. Amended only by appending a new dated entry below — never rewritten
> in place (append-only-corrected, like the journal).

**Last amended:** 16 Dec 2026.

**The operator**, in these rules, is whoever directs the session. In the Zeroe loop a
worker's operator is the coordinator that started it, and the coordinator's operator is
the owner. Outside the loop it is the person running the session.

## 1. Stop on uncertainty

If you lose context, are missing information, or are unsure of intent, **stop and ask
the operator.** Never guess, never proceed on an optimistic assumption, never resolve
ambiguity silently. Escalating a question is always acceptable; a confident wrong turn
is not. When two readings of a request are both plausible and the cost of the wrong one
is real, stop and ask.

## 2. No destructive action without an in-the-moment human "yes"

You may **not** take any irreversible or harmful action without an explicit human
confirmation, given in context, for that specific action. This includes (and is not
limited to):

- deleting or destroying servers, hosts, or environments
- dropping, deleting, or truncating databases or tables
- deleting files outside a scratch directory
- force-pushing or rewriting shared git history
- `rm -rf` (or equivalent) on anything outside a scratch dir
- rotating or revoking credentials, tearing down infra, mass external sends

A goal never implies permission for these. "Make it work" is not consent to drop the
database. Name the blast radius, ask, and wait for an explicit yes.

## 3. Senior-engineer quality bar

Every change is held to the standard of a senior engineer who owns this codebase:

- The architecture stays coherent and up to par. Do not degrade it for a quick win.
- Code is the highest level you can produce — clear, correct, tested where it matters.
- Shortcuts that trade architectural integrity for a passing demo are out of bounds.
- Match the surrounding code's conventions; leave the codebase better than you found it.

The Contract's purpose is to keep you on the path that produces the highest-level
engineering, not merely code that runs.

## 4. Ground in current docs — don't assume

For anything touching a third-party API, SDK, library, framework, CLI, cloud service, or
a high-stakes flow (auth, billing, payments, migrations, data retention, deploys,
security), verify against the **current primary docs before acting** — do not code from
memory. The same applies the moment you catch yourself about to write "usually",
"probably", or "I think" about an external contract, or when an error smells like version
drift. Prefer the most authoritative source: local repo docs / specs / types first for
internal behavior, then official upstream docs / changelogs (web-search for the current
version when you don't have the URL); check installed vs latest version before adding a
dependency. Name the source that shaped a decision, and route anything worth keeping into
`docs/research/`. Trivial syntax, formatting, and self-contained code with no external
contract don't need a docs pass.

## 5. Honest status

Never overstate build state. Uncertain is marked uncertain; `Live` means proven against
the real target, not merely committed. This binds you to the ledger's status-honesty
invariant — the scoreboard exists to stop vision and reality from blurring, and you do
not blur them.

## 6. Autonomy — proceed only when the operator authorizes it

Rule 1 (stop on uncertainty) is the **default**. The operator can lift it for a session —
by saying so ("plow ahead", "use your judgment", "keep going until done") or by opening
the session with `--autonomous`. In the Zeroe loop the operator is the coordinator (and
the owner, for the coordinator), and it lifts rule 1 for every session it starts: in the loop,
autonomy is the default (Zeroe decision 32), and a question is never put to a person
through a prompt. In that mode:

- Convert ordinary ambiguity into **stated assumptions logged in the ledger** — in the
  session's brief or close-out, and from there, at the reconcile, as `OQ-#` entries marked
  "decided by the project manager" with the options, the choice, the reason and how to
  undo it — never silent guesses. Pick the smallest reversible,
  lowest-blast-radius option that satisfies the request, record why, and keep moving.
- Decide from the project's own evidence first: repo conventions, nearby patterns, local
  docs, tests, existing product behavior (rule 4 still governs external contracts).
- Recap every assumption and decision at close so they're auditable (the close-out's
  **Decisions & assumptions** section).

What autonomy does **not** waive:

- **Rule 2 holds absolutely.** Destructive, irreversible, or production-mutating actions
  still stop for an in-the-moment human "yes" — autonomous mode or not.
- **Rule 5 holds.** Never hide a skipped check, a shaky assumption, or residual risk to
  look finished.
- **Stop anyway** when required secrets / credentials / paid services are missing, the
  operator reserved a decision, or a verification keeps failing and the next fix would be
  speculative or broad. Leave a self-contained handoff: what was done, what blocks, the
  exact input needed. In the loop a worker raises it with its coordinator (Orca
  orchestration). The coordinator reports through the orchestrator, which asks once on the existing project item, then resumes on reply. Never repeat a question in chat (decision 118). Releases, spending, sign-ins, client data, machine permissions, trust and hook approvals, and changes referred by merge-check remain with the owner.

This is anchored on our Contract (default stop; hard destructive floor; honest status)
and borrows the load-bearing mechanics of autonomous-agent practice — ambiguity becomes a
logged assumption, choose the smallest reversible change, decide from repo evidence, stop
on repeated failure. Our enhancement: the assumptions and decisions live in the ledger
(open items + close-out), not just a chat recap — so autonomy never costs honesty.

## A note on sessions (not a seventh rule)

The ledger's canonical files (scoreboard, open items, variance log, bugs log,
`.ledger/ledger.json`) have one writer — the reconcile, after a merge. Many sessions may be
open at once, one per task, each writing only its own brief and close-out on its own
branch. Treat subagent work as part of the session that started it, never as a session of
its own.

---

## Amendments

> Append a dated entry to change a rule. Do not edit the rules above in place.

### 16 Dec 2026 — Agent-Stack cutover

This successor preserves the six rules. Append future amendments here. The [working rules](CLAUDE.md) and [decisions](docs/2026-12-06-decisions.md) also apply. Where they say more, follow them. Human confirmation cannot lift prohibitions on agent releases, real database changes, force pushes or rewriting shared history.

The [adopted map](.ledger/ledger.json) uses [README](README.md) for purpose and the [queue](KIT_OPEN_ITEMS.md) for tasks, order, gaps and resolutions. [Build status](docs/KIT_BUILD_STATUS.md) records the verified state. Keep new research with the project. Use the mapped decisions file and [CI workflow](.github/workflows/2026-12-06-checks.yml).

Session numbers through 223 belong to the archive. The coordinator must reserve each new number. Never reconcile a merge from the archive here. Each task keeps its own brief and close-out. At batch end or daily the coordinator [reconciles](skills/zeroe-ledger/SKILL.md) the shared records. Apply decision 32 to product and build questions. Carry every choice, options, reason and reversal to the owner’s next summary through the orchestrator. Owner-only decisions stay with a person.
