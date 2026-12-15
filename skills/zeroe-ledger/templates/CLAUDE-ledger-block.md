<!-- INSTALLER NOTE (do NOT copy this comment into the project file): the installable
     content is everything from the "## Project Ledger — rules of engagement" heading
     below, onward. This goes into the project's agent-context file (CLAUDE.md /
     .claude/CLAUDE.md / AGENTS.md) to point Claude Code at the Contract before any work.
     `/zeroe-ledger bootstrap` installs and updates it automatically — keep the heading
     exact (it is upstream's heading, unchanged) so re-runs, by this edition or by Project
     Ledger 1.0, replace it in place instead of duplicating. Don't paste the full Contract;
     this is a pointer + the load-bearing rules in brief. Changing CLAUDE.md is a change to
     the rules: in the Zeroe loop the coordinator merges that pull request after green CI
     and merge-check on the same head (decision 115). -->

## Project Ledger — rules of engagement

This project is tracked with the **Zeroe edition of Project Ledger** (`/zeroe-ledger`).
Before doing any work, read the Contract at `{{PREFIX}}-CONTRACT.md` — the binding rules
of engagement for this repo. The load-bearing ones:

- **Stop on uncertainty, unless autonomy is on.** If you lose context, are missing
  information, or are unsure of intent, stop and ask the operator: the coordinator for a
  worker, the person outside the loop. In the Zeroe loop workers and coordinators decide
  product and build questions. Log the options, choice, reason and how to undo
  the decision in your brief or close-out (decision 32). The coordinator lists all decisions
  in the owner's next summary. Leave releases, spending, sign-ins, client data, machine
  permissions and workflow changes referred by merge-check to the owner. Never guess.
- **No irreversible action without a human "yes."** Never delete or destroy servers,
  databases, or files, never force-push or rewrite shared history, and never take any
  irreversible action without an explicit, in-the-moment human confirmation. Autonomy
  never lifts this.
- **Senior-engineer bar.** Hold all work to a senior engineer's standard: the
  architecture stays coherent, and status labels stay honest — uncertain is marked
  uncertain, never optimistic.
- **Ground in current docs.** For third-party APIs/SDKs or high-stakes flows (auth,
  billing, migrations, deploys), verify against current primary docs before acting —
  don't code from memory; name the source.

Work happens in sessions, one per task. The coordinator reserves the session number and
names the branch `session-NN-<item>-<slug>`. On that branch, `/zeroe-ledger open` writes
the brief before work and `/zeroe-ledger close` writes the close-out before the pull
request; a session touches no shared Ledger file. At batch end or daily, `/zeroe-ledger
reconcile` updates the scoreboard, the open items and the variance log, and only then is
the work `Current`. The scoreboard (`docs/{{PREFIX}}_BUILD_STATUS.md`) is the source of
truth for "where are we." See `README.md` for the full ledger layout.

The Ledger's own files are the ones to update: the scoreboard, the open items
(`{{PREFIX}}_OPEN_ITEMS.md`) and, on the full tier, the variance log, the bugs log, and
the runbook, testing and research files under `docs/`. Never keep a second list beside
the Ledger's. Some were seeded once, when the Ledger was set up, from files the repo
already had: {{SEEDED_FROM}}. Those files are history only.
