# BRIEF — Session 252: Start each agent with one tab

**Date:** 2026-12-18 · **Mode:** autonomous · **Branch:** `session-252-kit702-no-blank-agent-tab` · **Item:** KIT-702

## Goal
Keep the agent tab and avoid an extra shell for both starts in the KIT-702 dispatch.

## Decisions and assumptions
- The dispatch gives the order of options. Check the installed CLI before choosing and record the choice at close.
- Usage guard skipped in the loop because it downloads a package. The loop tracks usage.

## Done when
- Home chat tests cover the fresh shell, occupied terminals and a failed close.
- The share scan passes and the reviewed pull request has green checks.
