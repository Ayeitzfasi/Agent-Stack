#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p prd
cat > prd/class-waitlist.md <<'__FIXTURE_END__'
# PRD: Class waitlist (made-up example)
Status: Draft
## Problem
Members of Example Yoga miss out when a class is full.
## What we build
- A member can join the waitlist for a full class.
- When a place opens, the first member on the list gets it.
## Acceptance criteria
- Joining a full class's waitlist shows the member's place in the line.
## Security and data
| Question | Answer |
|---|---|
| What data the product holds, and how sensitive each kind is (personal, financial, health, none) | Member name and email, and their place on each waitlist: personal. |
| Where it lives (service, region) | Cloudflare D1, Example Yoga's existing members database, EU jurisdiction. |
| Who can see and change what (roles) | A member sees and leaves only their own waitlist places. Studio staff see every waitlist and can remove a member from one. |
| How people sign in | The studio's existing member sign-in (email link); no new sign-in. |
| Where each secret lives (never its value) | None new: the email-link signing key is already a Worker secret. |
| How long data is kept, and how it is deleted | A waitlist place is deleted when the class starts. |
| What goes to third parties, and which | None. |
| What is logged (never personal data) | Member ID, class ID and the action (join, leave, place given). |
| The client's own rules that apply (`docs/client/rules.md`) | None set by Example Yoga for this feature. |
__FIXTURE_END__
