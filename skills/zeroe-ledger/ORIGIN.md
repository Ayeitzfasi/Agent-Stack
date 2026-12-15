# Where this came from

This is the **Zeroe edition of Ledger**, called as `/zeroe-ledger`.

It comes from **Project Ledger by Alfred Intel** (folder `skills/ledger`, commit
`c918bd85062b`, 1 August 2026).
The method, the templates, the adapters and the notifiers are Alfred Intel's work. This
edition changes how sessions are numbered, split and reconciled, so Zeroe's agentic loop
can run it with nobody watching.

## What is different from upstream

1. **Name.** The skill is `zeroe-ledger`, called as `/zeroe-ledger`, so it never clashes
   with Project Ledger's `/ledger` on a Mac that has both. The heading it installs in a
   project's `CLAUDE.md` (`## Project Ledger — rules of engagement`) is upstream's,
   unchanged, so either version replaces the same section instead of adding a second.
2. **Session numbers handed out ahead.** A new `reserve` mode gives each task the next
   free session number and its branch name, `session-NN-<item>-<slug>`, before the work
   starts. A helper script does the counting, so the number never depends on a model.
   Reservations are kept outside the repo, in `~/.zeroe-agentic/ledger/`.
3. **The close split in two.** A worker's `open` and `close` write only that session's
   brief and close-out, on its own branch. A new `reconcile` mode, run after the merge,
   updates the scoreboard, the open items, the variance log, the bugs log and the
   counter. A node is marked `Current` only then, with its merge commit. Item IDs are
   minted at the reconcile. This is the multi-writer design upstream's `BACKLOG.md`
   deferred as B10.
4. **Autonomy on in the loop.** When the session runs in the loop, autonomous mode is the
   default: unclear points are decided and written down as decisions, never asked. The
   open items gain a "Decided by the project manager" section. The destructive floor and
   honest status never lift. Outside the loop it works the old way.
5. **Who is who.** Where upstream says "the operator" or "the user", this edition says
   who that is in the loop: the coordinator or the worker.
6. **The mirror adapter defaults to `none`**, as upstream, and workers never publish or
   notify.
7. **Example values.** Upstream's examples named one real Atlassian workspace and two
   real projects. They are replaced with made-up values (`example.atlassian.net`,
   `DEMO`).

It reads the same files and the same `.ledger/ledger.json` fields as Project Ledger 1.0,
plus one optional field, `zeroeLedger`. `SKILL.md` says how a repo moves from `/ledger`
to `/zeroe-ledger`.

## Comparing with a newer upstream

Project Ledger updates on its own; this edition does not. On a Mac with the plugin, this
shows every difference, from this skill's folder:

    diff -r . ~/.claude/plugins/cache/alfredintel-skills/project-ledger/<commit>/skills/ledger
