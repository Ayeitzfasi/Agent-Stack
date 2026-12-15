# {{PROJECT}} — Open Items Ledger

The settled work queue: deferred scope, hardening, open questions, and forward
records future sessions must know. IDs are stable (`{{X}}-#` work, `OQ-#` open
questions); items move from **Open** to the **Resolved (carried for trail)** section
but keep their ID and a one-line resolution. Only the reconcile, after a merge, changes
this file and mints its IDs.

**Related:** `docs/{{PREFIX}}_BUILD_STATUS.md` (scoreboard) ·
`{{PREFIX}}_VARIANCE_LOG.md` (what diverged) · `{{PREFIX}}-OVERVIEW.md` (frame) ·
`docs/briefs/` (per-session intent + close-out).

**Last reconciled:** {{DATE}} (post session NN).

---

## Open — severity-ranked

### {{X}}-1 — {{title}}  · severity: {{high|medium|low}}
{{What it is, why it's deferred, where the design/SQL/spec lives.}}
**Trigger:** {{the condition that should pull this back onto the active path}}.

### {{X}}-2 — {{title}}  · severity: {{...}}
{{...}}
**Trigger:** {{...}}.

### OQ-1 — {{open question}}  · open question
{{The question; what's intentional for now; what changes if the answer flips.}}
**Owner decision:** {{who}}.

---

## Decided by the project manager

Questions the loop decided instead of waiting on a person (Zeroe decision 32). Each stays
here so the owner can read it and overturn it; a change they ask for becomes a new task. Every
summary to the owner lists the ones added since the last.

### OQ-2 — {{the question}}  · decided by the project manager
**Options:** {{a) ... b) ...}}
**Choice:** {{the option taken}}.
**Reason:** {{why, from the PRD, house conventions, earlier decisions}}.
**How to undo:** {{what changes if the other option is wanted}}.
**Decided:** {{DATE}}, session NN ({{from the close-out's `new-oq-1`, or the coordinator's round}}).

---

## Resolved (carried for the resolution trail)

### {{X}}-DONE — {{title}} — RESOLVED (session NN, merged {{DATE}})
{{One or two lines: what the problem was and what closed it. Merged as PR #n, merge commit `abc1234`.}}
