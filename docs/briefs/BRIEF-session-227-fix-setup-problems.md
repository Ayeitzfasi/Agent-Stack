# BRIEF — Session 227: Correct the setup plans and starter guide

**Date:** 2026-12-16 · **Mode:** autonomous · **Branch:** `session-227-kit657-fix-setup-problems` · **Item:** KIT-657

## Goal
Resolve the setup problems from session 226 within the KIT-657 task scope before the first release.

## Decisions and assumptions
- `new-oq-1` — Should bootstrap require a formatter or supply correctly formatted JSON? Use a ready-to-copy example so projects without Prettier can use it too. Restore the compact example if a later generator handles formatting.
- The loop tracks usage. Workers skip the usage guard because it downloads a package.

## Done when
- The setup tests catch the undisclosed README append and contradictory push rules on the old helper and pass on the new one.
- The copied starter accepts the Ledger example. The guide matches the checks and both setup skills point to the full run command.
- Compare the five requested suites with their baselines, run the duplicate and share checks and record the evidence.
