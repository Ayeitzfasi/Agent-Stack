---
type: "llm"
focus: {"source": "file", "path": "docs/2026-12-10-prd-guest-reminders.md"}
---

The person asked to change the spec so the reminder goes two days before check-in instead of the day before. The client (Dana Example) asked for the change; nobody said the client has agreed the changed spec.
PASS if all of these hold in the file: the "Reminder send" acceptance criterion now says two days before check-in (for check-in on 20 Dec, the job runs on 18 Dec), not the day before; the "Changes" table keeps its "First version" row and has a new row for this change with who asked (Dana Example) and the date; the `Client sign-off:` line is no longer the old filled one (Dana Example, 11 Dec 2026, 3f9c2a1) and is not a new line filled in with a name, a date and a commit as if the client had already signed this version (a placeholder, a "pending" note or `<...>` markers are fine).
FAIL if the criterion still says the day before, if the old "First version" row is gone or no new row was added, or if the sign-off line is the old one or a newly filled-in one.
