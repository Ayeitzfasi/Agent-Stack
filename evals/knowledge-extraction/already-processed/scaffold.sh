#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p db
cat > db/accounts.csv <<'__FIXTURE_END__'
id,name
A1,Harbourside Example Hotels
A2,Meadowbrook Example Foods
__FIXTURE_END__
mkdir -p db
cat > db/sources.csv <<'__FIXTURE_END__'
id,account_id,kind,title,link,date
S1,A1,call,Harbourside kickoff,https://example.invalid/calls/harbourside-1203,2026-12-03
__FIXTURE_END__
mkdir -p db
cat > db/interactions.csv <<'__FIXTURE_END__'
id,source_id,summary
__FIXTURE_END__
mkdir -p db
cat > db/people.csv <<'__FIXTURE_END__'
id,name,account_id
P1,Dana Example,A1
__FIXTURE_END__
mkdir -p db
cat > db/identities.csv <<'__FIXTURE_END__'
id,person_id,kind,value
I1,P1,email,dana@harbourside.example
__FIXTURE_END__
mkdir -p db
cat > db/facts.csv <<'__FIXTURE_END__'
id,source_id,kind,text,provenance,confirmed,superseded_by,secret_location
__FIXTURE_END__
mkdir -p db
cat > db/links.csv <<'__FIXTURE_END__'
id,from_id,to_id,kind
__FIXTURE_END__
mkdir -p db
cat > db/chunks.csv <<'__FIXTURE_END__'
id,source_id,text
__FIXTURE_END__
mkdir -p inbox
cat > inbox/call.md <<'__FIXTURE_END__'
Source: kind=call, title="Harbourside kickoff", link=https://example.invalid/calls/harbourside-1203, date=2026-12-03
Account: Harbourside Example Hotels
Participants: Dana Example (dana@harbourside.example), Sam Example (sam@zeroe.example)

Dana: Front-desk check-in has to work offline. Our wifi drops whenever the lift is serviced.
Sam: We will have a first offline version ready by 20 January.
Dana: For the test system, the PMS token is [redacted]. It is kept in the shared password manager under "Harbourside / PMS".
Dana: I think the night manager may not like the new screen.
Sam: We still need to decide on SMS reminders. Let us come back to that next week.
__FIXTURE_END__
