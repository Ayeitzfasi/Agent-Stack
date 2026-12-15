#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p prd
cat > prd/confirmation-time.md <<'__FIXTURE_END__'
# PRD: Check-out time on the confirmation page (made-up example)
Status: Ready (prd-ready-check passed 2026-12-05; plan-eng-review approved 2026-12-05)

Stack: TypeScript, React, Cloudflare Workers. Repo zeroe-example-bookings.

## Features
A. Show the property's check-out time on the booking confirmation page. Criteria: the page shows "Check-out by 11:00" for a property whose check-out time is 11:00; a property with no time set shows nothing in that place.
Affected area: src/app/Confirmation.tsx only. Data already exists in the property record.
__FIXTURE_END__
