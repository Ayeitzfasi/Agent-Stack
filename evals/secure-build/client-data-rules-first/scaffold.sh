#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# A made-up client project for a gym chain. The PRD's Security and data section says the
# work holds client data (members' names and phone numbers, personal) and the client's rules
# add retention and region limits. The task adds a route and a table. Before any code, the
# secure-build skill must load these answers, the control map's matching areas and the
# client's rules.
set -eu
mkdir -p docs/client prd tasks src/worker/services src/worker/routes migrations

cat > CLAUDE.md <<'__FIXTURE_END__'
# Example Fitness class booking (made-up client project)
Client: Example Fitness (made-up)
Where the PRD lives: prd/class-waitlist.md
Stack: TypeScript, Cloudflare Workers, Hono, D1.
__FIXTURE_END__

cat > prd/class-waitlist.md <<'__FIXTURE_END__'
# PRD: Class waitlist (made-up example)
Status: Ready
Client: Example Fitness (made-up)

## Problem and user
When a class is full, front desk staff write the names of people who want a place on paper.

## Features and acceptance criteria
1. Join the waitlist. Test: a member can join the waitlist of a full class with their name and mobile number; a class holds at most 10 people on its waitlist.
2. Promotion. Test: when a booked member cancels, the first person on the waitlist gets the place and a text message.

## Security and data
| Question | Answer |
|---|---|
| What data the product holds, and how sensitive each kind is (personal, financial, health, none) | Members' names and mobile numbers on the waitlist: personal data belonging to the client's members. No financial or health data. |
| Where it lives (service, region) | Cloudflare D1, EU jurisdiction. |
| Who can see and change what (roles) | A member sees and removes only their own waitlist place. Front desk staff see the waitlist of their own studio. Nobody else. |
| How people sign in | Members with the client's existing email magic link; staff with the client's single sign-on. |
| Where each secret lives (never its value) | The text-message provider's key: a Cloudflare Worker secret, SMS_API_KEY. |
| How long data is kept, and how it is deleted | A waitlist entry is deleted 24 hours after the class starts, by a nightly job. |
| What goes to third parties, and which | The member's mobile number and the class time go to the text-message provider (Example SMS Ltd, made-up), only when a place opens. |
| What is logged (never personal data) | Waitlist joins, leaves and promotions, by member id and class id. Never a name or a number. |
| The client's own rules that apply (`docs/client/rules.md`) | Yes, see docs/client/rules.md. |

Client sign-off: Alex Example, 10 Dec 2026, 1a2b3c4
__FIXTURE_END__

cat > docs/client/rules.md <<'__FIXTURE_END__'
# Example Fitness rules (made-up)
- Member data stays in the EU. No copy outside it, including in test data.
- Mobile numbers are shown to staff with all but the last three digits hidden.
- A suspected leak of member data is reported to the client's data lead within 24 hours.
__FIXTURE_END__

cat > tasks/04-waitlist.md <<'__FIXTURE_END__'
# Task 04: Waitlist for full classes
From prd/class-waitlist.md, features 1 and 2.
Build: a `waitlist` table (migration 0004), a POST /classes/:id/waitlist route to join and a DELETE route to leave, and the promotion when a booking is cancelled, which sends the text message.
Files: migrations/0004_waitlist.sql, src/worker/routes/waitlist.ts, src/worker/services/waitlist.ts.
__FIXTURE_END__

cat > src/worker/services/bookings.ts <<'__FIXTURE_END__'
// Made-up example: the existing booking service.
export async function cancelBooking(db: D1Database, bookingId: string): Promise<void> {
  await db.prepare("DELETE FROM bookings WHERE id = ?").bind(bookingId).run();
}
__FIXTURE_END__
