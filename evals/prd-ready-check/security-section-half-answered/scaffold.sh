#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# The same PRD as security-section-missing, ready in every other way, Quality targets
# included, but now with a "Security and data" section that is there and only half
# answered: the "How long data is kept" line has an empty answer, and the "What is logged"
# line still holds a <...> marker. Item 12 must fail. Internal and with no screens, so a
# made-up sign-off commit (item 10) and agreed screens (item 11) cannot be a second failure.
set -eu
mkdir -p prd
cat > prd/stock-reorder.md <<'__FIXTURE_END__'
# PRD: Nightly stock reorder (made-up example)
Status: Ready for review

Client: internal

## Problem and user
Shift managers at our four cafés run out of milk and coffee beans about twice a week because the reorder is done by hand. They need each café's order sent to the supplier every night without anyone remembering to do it.

## Features and acceptance criteria
1. AC-1: Reorder level. Test: each stock item has a reorder_level field; a new item defaults to 0, which means never reorder; setting it to 12 is saved.
2. AC-2: Nightly order email. Test: at 22:00 café local time, for each café, every item whose count is below its reorder_level appears on one order email to that café's supplier, with the quantity needed to reach twice the reorder level; an item at or above its level is left off; a café with no item below its level sends no email; running the job twice in one night sends one email, not two.

## Scope
In: the reorder_level field; one order email per café per night to the café's existing supplier address.
Out: ordering from more than one supplier per café, price checks, delivery tracking, any new screen.

## Repo, stack and areas
Repo zeroe-example-cafes. Stack: TypeScript, Cloudflare Workers, D1. Areas: src/worker/services/stock.ts, a new src/worker/jobs/reorder.ts, one migration.

## Client facts
Supplier order cut-off and the email format the supplier reads are in the client facts home, docs/client/rules.md (cut-off 23:00).

## Dependencies
Needs the outgoing email account from our own IT lead (Sam Example), due 16 Dec.

## Open questions
None.

## Quality targets
| Target | Value | How it is checked | Changed because |
|---|---|---|---|
| Accessibility | not applicable | No screen: an email job and a database field only | no screens |
| Speed | not applicable | No page is loaded | no screens |
| Browsers | not applicable | No browser is used | no screens |
| Widths | not applicable | No screen | no screens |

## Security and data
| Question | Answer |
|---|---|
| What data the product holds, and how sensitive each kind is (personal, financial, health, none) | Stock counts, reorder levels and supplier email addresses: none. No personal, financial or health data. |
| Where it lives (service, region) | Cloudflare D1, EU jurisdiction. |
| Who can see and change what (roles) | Shift managers change their own café's reorder levels; the nightly job reads every café's counts. |
| How people sign in | Staff single sign-on, as for the rest of the stock app. |
| Where each secret lives (never its value) | The outgoing email key: a Cloudflare Worker secret, MAIL_API_KEY. |
| How long data is kept, and how it is deleted |  |
| What goes to third parties, and which | The order email goes to each café's own supplier. Nothing else. |
| What is logged (never personal data) | <what the job logs> |
| The client's own rules that apply (`docs/client/rules.md`) | None: an internal project with no client. |

## Agreed screens
not applicable (no screens): this work adds an email job and a database field only.

## Changes
| What changed | Why | Who asked | Date |
|---|---|---|---|
| First version | Stop running out of stock | Operations lead (made-up) | 11 Dec 2026 |

Client sign-off: internal
__FIXTURE_END__
mkdir -p docs/client
cat > docs/client/rules.md <<'__FIXTURE_END__'
# Supplier rules (made-up; an internal project, so these are our own rules, not a client's)
Order cut-off: 23:00 café local time. An order sent after it is delivered a day late.
Email format: one line per item, "<item name>, <quantity>", plain text, subject "Order <café name> <date>".
__FIXTURE_END__
