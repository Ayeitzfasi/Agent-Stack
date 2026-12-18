# SESSION-253 — Update the Claude kit from linked Orca profiles — Close-out

**Date:** 2026-12-18 · **Brief:** [BRIEF-session-253-update-kit-linked-plugins.md](./BRIEF-session-253-update-kit-linked-plugins.md) · **Branch:** `session-253-kit703-update-kit-linked-plugins`
**Disposition:** **DONE**, not merged yet. Verified in temporary homes.
**PR:** #37 — "Session 253: Update the Claude kit from linked Orca profiles"
**Effort:** not measured because session totals are unavailable.

## What changed

- `skills/setup-mac/2026-12-15-update-kit.py` validates the shared plugins folder, normalizes recorded paths and checks the tree around plugin commands.
- `skills/setup-mac/2026-12-15-test-update-kit.sh` covers both homes, refused redirects and restoration after failed updates.
- `skills/setup-mac/SKILL.md` describes the Orca layout for `setup-mac update`.
- `docs/briefs/` holds the paired session records.

## Business rules

None

## Tests

- `bash skills/setup-mac/2026-12-15-test-update-kit.sh` passed 160 checks with 0 wrong. Last line `kit update: 160 passed, 0 failed`. Before the fix the new profile case failed with `The Claude kit folders must not be links.` The redirect regression also failed on the first draft before the command boundary checks.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` passed once and again with `--words` using a private list from local identity fields, 0 wrong. Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` completed once with 231 existing clones, 0 errors. Last line `time: 182.542ms`.
- `npx --yes --ignore-scripts jscpd@5.4.3 --baseline-from-ref origin/main --fail-on-new-clones 0 --fail-on-empty --no-tips --reporters silent .` passed once with 0 new clones. Last line `Duplications detection: Found 231 exact clones with 2678(3.04%) duplicated lines in 648 (12 formats) files.`
- `bash hooks/2026-12-06-test-guard.sh` and `bash skills/coordinate/2026-12-06-test-coordinate.sh` were not run locally by instruction. CI selects the suites.
- `claude plugin eval . --case 'setup-mac-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish` was not run by owner instruction for either setup-mac case.

## Decisions

- `new-oq-1` — Should the updater switch Claude accounts or normalize only plugin paths? Keep the selected profile for Claude and its settings. Use the physical folder for the lock, staging, backups and cache comparisons because only plugins are shared. To reverse this, change the configuration and settings targets together and retest branch switching and rollback.

## Open items

None beyond pull request review and CI. No real installation was touched.

## For the reconcile

**Scoreboard:** Shared install protection → **Current** at reconcile. Both Claude path spellings passed in temporary homes.
**Open items resolved:** KIT-703
**New open items:** none
**Decided by the project manager:** `new-oq-1`
**Variances:** none
**Bugs:** KIT-703 resolves the shared Claude profile update failure.
