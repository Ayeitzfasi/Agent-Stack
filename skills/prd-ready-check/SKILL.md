---
name: prd-ready-check
argument-hint: "<PRD file> | short"
description: Check whether a PRD is ready to build before any work starts, and say what is missing. Use when someone asks "is this PRD ready", "can we start building from this spec" or "what's missing from this PRD". Use when a PRD is marked Ready or when asked to review a PRD. Not for planning how to build it ("plan this feature" is gstack's /plan-eng-review), and not for splitting a ready PRD into tasks (task-breakdown).
---
## Options

Run bare, or with an option this skill does not know, it shows this table and asks which.

| Option | What it does |
|---|---|
| `<PRD file>` | Check that PRD against the list below. |
| `short` | Same result, tables only, no teaching. |

A PRD is ready only if every item below is true. Answer each with yes or no and one line of evidence. Judge each item only on what it asks: a concern the item does not ask about is a note after the table, not a no.

1. The problem and the user are named in one or two sentences.
2. Every feature has acceptance criteria written as checks a test could run, and every criterion starts with its ID, `AC-<n>:`, unique in the PRD (`AC-1:`, `AC-2:`, and on). Tests and reviews cite a criterion by its ID. A criterion without an ID, or with an ID another criterion already has, fails the item: name each one with its line.
3. Scope lists what is out as well as what is in.
4. The repo, the stack and the affected areas are named.
5. Client-specific facts (systems, data, limits) are in the project's client facts home (`docs/client/` in the repo by default, named by the `Client facts:` line in its `CLAUDE.md`; the discovery skill writes it) or in the PRD. If there is no client facts home, or a fact is in neither place, say so and ask; never guess.
6. Dependencies on other work or on people are listed.
7. There is no open question that changes what gets built.
8. App Store readiness. This item applies when the PRD says `App Store: yes`, or names an iOS target or an App Store submission; otherwise answer "not applicable" with that evidence. When it applies, the PRD has an "App Store readiness" section with numbered checks, AS1 onwards, and each check gives its guideline number, the date it was read and how it is proven. A missing section, or a check without one of the three, fails the item (decision 57). The template's starter list is the floor: a starter check this app does not need stays, marked "not applicable" with the reason.
9. Quality targets. The PRD has a "Quality targets" section that gives, for each of accessibility, speed, browsers and widths, a value and how it is checked. Zeroe's defaults are WCAG 2.2 AA; the largest content shown within 2.5 seconds on a mid-range phone; the last two versions of Chrome, Safari, Edge and Firefox; phone and desktop widths (G3). A value changed from the default gives its reason. A target that does not apply (for example, no screens) is marked "not applicable" with the reason. A missing section, or a target with no value or no way to check it, fails the item.
10. Sign-off. A client project's spec ends with `Client sign-off: <name>, <date>, <commit of this file>`, filled in: a name, a date and a commit, with no `<...>` or `<<...>>` marker left. A spec without the line, or with it unfilled, fails the item (G1). Where a shell is available, check the commit exists with `git cat-file -e <commit>`; a commit that does not exist fails the item. After a change request, the sign-off's date is on or after the date of the last row of the "Changes" table: a new row under an older sign-off fails the item. A project is a client project when the `Client:` line in the repo's `CLAUDE.md` is filled in, or the PRD names a client. A `Client:` line that reads `internal`, in the PRD (as the discovery skill's repo spec writes it) or in `CLAUDE.md`, names no client and counts as internal. An internal project writes `Client sign-off: internal`; an internal PRD without the line answers "not applicable (internal)" with that evidence.
11. Agreed screens. A client project with screens has an "Agreed screens" section above the sign-off line: each screen with its screenshot path and the date the client agreed it (G1). A missing section, or a screen without a screenshot or a date, fails the item. An internal project, or one with no screens (its "Agreed screens" or its Quality targets say so), answers "not applicable" with that evidence.
12. Security and data. The PRD has a "Security and data" section (decision 25) that answers each of its lines: what data the product holds and how sensitive it is, where it lives, who can see and change what, how people sign in, where each secret lives (never its value), how long data is kept and how it is deleted, what goes to third parties, what is logged, and the client's own rules that apply. "none" is an answer. A missing section, a missing line, or a line with a `<...>` or `<<...>>` marker left fails the item. The rules these answers feed are in the kit's control map, `docs/2026-12-13-security-control-map.md`, which workers load through the `secure-build` skill.

A change spec from the `ticket-intake` skill (`docs/YYYY-MM-DD-change-<key>.md`) is checked the same way, except that its Quality targets are the project's, unchanged, and its ticket stands as its sign-off (decision 104); on NOT READY its gaps become one question back on its ticket, and the other tickets go on.

Output: READY, or NOT READY with the list of failed items and the question that would resolve each one. Work out the verdict only after every item is answered: any "no" makes it NOT READY; only all yes or "not applicable" makes it READY. Write the verdict only as `READY` or `NOT READY`, in capitals, never in other words such as "not ready to build", and make the reply's last line exactly that word or those two words. Never start work on NOT READY.

In the loop the coordinator uses coordinate step g to queue a worker task for each PRD marked Ready: it runs this check first, then task-breakdown only on READY. On NOT READY the PRD goes back to Draft and the coordinator resolves and logs product or build gaps. Send only owner decisions to needs-you.

After a change request (a pull request that adds a row to the spec's "Changes" table), run the check on the changed part: the sections the new row names, items 9, 10, 11 and 12, and item 7 for any question the change opens.

This is the gate before gstack `/autoplan` runs. Use gstack `/office-hours` to work through the gaps with the owner.
