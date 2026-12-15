#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p prd src/app src/api
cat > prd/late-checkout.md <<'__FIXTURE_END__'
# PRD: Late check-out requests (made-up example)
Status: Ready (prd-ready-check passed 2026-12-07; plan-eng-review approved 2026-12-07)

Stack: TypeScript, React, Cloudflare Workers. Repo zeroe-example-bookings. Tests: `npm test` (41 passing today).

## Features
A. Request endpoint. A new file src/api/late-checkout.ts adds POST /bookings/:id/late-checkout, which stores the requested time on the booking. Criteria: a request for 13:00 on a confirmed booking is stored and returns 201; a request on a cancelled booking returns 409; a time after 15:00 returns 400.
B. Request button. The confirmation page, src/app/Confirmation.tsx, gets a "Ask for late check-out" button that calls the endpoint from feature A. Criteria: the button shows on a confirmed booking; after a stored request the page shows "Late check-out requested for 13:00"; on a cancelled booking the button does not show.
__FIXTURE_END__
cat > src/app/Confirmation.tsx <<'__FIXTURE_END__'
export function Confirmation({ booking }: { booking: { id: string; status: string } }) {
  return <h1>Booking {booking.id} is {booking.status}</h1>;
}
__FIXTURE_END__
cat > src/api/bookings.ts <<'__FIXTURE_END__'
export async function getBooking(id: string) {
  return { id, status: "confirmed" };
}
__FIXTURE_END__
