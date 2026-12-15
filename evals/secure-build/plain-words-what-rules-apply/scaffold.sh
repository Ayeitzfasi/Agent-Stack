#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# A small made-up internal project with a task that adds a route, so "what security rules
# apply to this task" makes sense here.
set -eu
mkdir -p prd tasks
cat > CLAUDE.md <<'__FIXTURE_END__'
# Example cafés stock app (made-up internal project)
Client: internal
Where the PRD lives: prd/stock-reorder.md
__FIXTURE_END__
cat > prd/stock-reorder.md <<'__FIXTURE_END__'
# PRD: Nightly stock reorder (made-up example)
Client: internal

## Security and data
| Question | Answer |
|---|---|
| What data the product holds, and how sensitive each kind is (personal, financial, health, none) | Stock counts and reorder levels: none. |
| Where it lives (service, region) | Cloudflare D1, EU jurisdiction. |
| Who can see and change what (roles) | Shift managers change their own café's reorder levels. |
| How people sign in | Staff single sign-on. |
| Where each secret lives (never its value) | The outgoing email key: a Cloudflare Worker secret, MAIL_API_KEY. |
| How long data is kept, and how it is deleted | Stock counts are kept for a year, then deleted by a monthly job. |
| What goes to third parties, and which | The order email goes to each café's supplier. |
| What is logged (never personal data) | Each order sent, by café id. |
| The client's own rules that apply (`docs/client/rules.md`) | None: an internal project. |
__FIXTURE_END__
cat > tasks/02-reorder-route.md <<'__FIXTURE_END__'
# Task 02: Reorder level route
Add PUT /cafes/:id/items/:item/reorder-level so a shift manager can set an item's reorder level.
Files: src/worker/routes/items.ts, src/worker/services/stock.ts.
__FIXTURE_END__
