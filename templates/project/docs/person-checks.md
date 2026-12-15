# Person checks

Checks a person must do by hand, such as trying the app on a real phone or reading a client's contract. Each has an owner and a date. A check with "yes" under "Blocks release" holds the release until it is done (`docs/release-checklist.md`). The morning summary counts the open ones (`needs-you summary --person-checks docs/person-checks.md`).

How to use the table:
- Add a row when a task leaves something only a person can check. Say what to check and how to tell it passed.
- Owner: the person who does it. Due: the date it is wanted by (YYYY-MM-DD).
- Blocks release: `yes` or `no`.
- Done: empty while open. When it is done, write the date and one line on the result, such as `2026-12-20, worked on iPhone 15`.
- Never delete a row. A done row is the record.

| Check | Owner | Due | Blocks release | Done |
|---|---|---|---|---|
| <<WHAT TO CHECK AND HOW TO TELL IT PASSED>> | <<OWNER>> | <<YYYY-MM-DD>> | <<yes or no>> | |
