# BRIEF — Session 234. Set up Orca on request

**Date:** 2026-12-17 · **Mode:** autonomous · **Branch:** `session-234-kit673-project-bot-setup` · **Item:** KIT-673

## Goal
Give an existing project bot a safe setup flow in Home, as specified in KIT-673.

## Decisions and assumptions
- new-oq-1. How should we test setup? Use an offline decision helper with synthetic inputs over a live CLI wrapper so a test cannot change Orca. Replace the helper with a supported preview command if Orca supplies equivalent safeguards.
- Usage guard skipped in the loop because it downloads a package. The loop tracks usage.

## Done when
- The skill exists and isolated tests cover repeated setup, ambiguous scope, unavailable features, missing connectors and owner boundaries.
- Skill options, duplication and share checks are recorded for the pull request.
