#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p .ledger docs/briefs
cat > .ledger/ledger.json <<'__FIXTURE_END__'
{
  "project": "Demo",
  "prefix": "DEMO",
  "slug": "demo",
  "tier": "full",
  "session": 8,
  "statusVocab": ["Live", "Current", "Planned"],
  "mirror": { "adapter": "none" }
}
__FIXTURE_END__
printf '# BRIEF — Session 08\n' > docs/briefs/BRIEF-session-08-download-button.md
printf '# SESSION-08 — Close-out\n' > docs/briefs/SESSION-08-close-out.md
