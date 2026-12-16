# BRIEF — Session 238: Isolate Codex Stop trust failures

**Date:** 2026-12-17 · **Mode:** autonomous · **Branch:** `session-238-kit679-stop-runtime-proof` · **Item:** KIT-679

## Goal
Identify what the Stop failure proves and test the end of a turn in isolation under the KIT-679 dispatch.

## Decisions and assumptions
- new-oq-1. What counts as success? Require a positive handler side effect or host completion record over an empty error stream, because a skipped hook can also be silent. Replace the probe if the host exposes a stronger event assertion.
- Usage guard skipped in the loop because it downloads a package. The loop tracks usage.

## Done when
- Run the portable Stop test and report which layers it actually exercised.
- Record source evidence, limits, next measurements and the share and duplication checks.
