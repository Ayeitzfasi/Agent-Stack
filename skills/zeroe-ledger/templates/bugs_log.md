# {{PROJECT}} — Bugs Log

> A running log of defects found, reported, and fixed. Distinct from the Variance Log:
> the Variance Log (`V-#` / `VAR-#`) is "the plan or system surprised us" at a design or
> doc level; this is "a defect was found and fixed." Stable IDs `BUG-#`, never recycled.
> Reconciled at batch end or daily (`reconcile`) — new bugs added under **Open**, fixed bugs moved to **Fixed**
> keeping their ID + a one-line resolution.

**Last updated:** {{DATE}}.

---

## Open

### BUG-1 — {{short title}}  · severity: {{high | medium | low}}
**Symptom:** {{what's observed}}. **Where:** {{file / surface / env}}.
**Repro:** {{steps to reproduce}}. **Suspected cause:** {{if known}}.

---

## Fixed (carried for the trail)

### BUG-N — {{short title}} — FIXED (session NN, {{DATE}})
{{One line: the defect and what closed it. Link the fixing commit or the open-item ID.}}
