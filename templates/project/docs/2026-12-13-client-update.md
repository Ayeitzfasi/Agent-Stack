# Client update

A short weekly note to the client on how the work is going. The person who owns the client relationship edits it and sends it. Nothing in it is sent by an automated tool.

Write for someone who has never seen how we build. Use the client's words for their product, not ours. Keep each line to one plain sentence. Leave out how the work is organised behind the scenes, tool names, ticket numbers and anything about our own process.

To start from a draft, run `python3 -I <kit>/skills/needs-you/2026-12-06-needs-you.py client-update --repo <this project's folder>`. It fills what shipped from `CHANGELOG.md` and flags words that should not reach the client. Check the edited text again with `client-update --scan <file>` before sending.

---

**Update for the week of <<date>>**

## What shipped

<<From the release notes, in plain words: what the client can now do or see.>>
- <<One thing that is now live, and what it means for them.>>

## What comes next

- <<What we will work on next, and roughly when they will see it.>>

## What we need from you

- <<A decision, an answer, access or material we are waiting for, and by when. Write "Nothing this week" if so.>>

## Risks

- <<Anything that could move a date or change the plan, and what we are doing about it. Write "None we know of" if so.>>
