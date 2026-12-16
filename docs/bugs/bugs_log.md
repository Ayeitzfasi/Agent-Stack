# Agent-Stack — Bugs Log

> A running log of defects found, reported, and fixed. Distinct from the Variance Log:
> the Variance Log (`V-#` / `VAR-#`) is "the plan or system surprised us" at a design or
> doc level; this is "a defect was found and fixed." Stable IDs `BUG-#`, never recycled.
> Reconciled after each merge (`reconcile`) — new bugs added under **Open**, fixed bugs moved to **Fixed**
> keeping their ID + a one-line resolution.

Archive floor BUG-39.

## Open

No open defects recorded.

## Superseded

_None._

## Fixed (carried for the trail)

- **BUG-40** (session 226, new-bug-1, PR #2, 1ca37e3). The adoption plan omitted the README append. Fixed in session 227 (KIT-657, PR #4, be97aed, 16 Dec 2026). The plan now counts and explains the append before approval.
- **BUG-41** (session 226, new-bug-2, PR #2, 1ca37e3). Compact Ledger JSON failed the starter formatting check. Fixed in session 227 (KIT-657, PR #4, be97aed, 16 Dec 2026). The revised example passed both local formatting checks.

Fixed in session 231 (KIT-666, PR #9, 55b54f7, 16 Dec 2026). Verification used fixtures.

- **BUG-42** (session 231, new-bug-1). The account installer stopped without Orca’s Codex. It now checks for a compatible terminal copy before giving up.
- **BUG-43** (session 231, new-bug-2). A prefix hid the jscpd version. Setup now reads and checks the exact version even with a prefix.
- **BUG-44** (session 231, new-bug-3). Declining Find My Mac left setup waiting. Setup now records the owner’s dated choice until reset.
- **BUG-45** (session 231, new-bug-4). Repeated local events and kit examples obscured hook decisions. The check separates local hooks, reads each settings file once and groups reviews by app or plugin.
- **BUG-46** (session 231, new-bug-5). Closing Orca stopped the version preview. The preview now reports versions and explains when it skipped the bots.
- **BUG-47** (session 231, new-bug-6). Setup missed public commit addresses. It now checks the effective Git author and warns the owner privately.
