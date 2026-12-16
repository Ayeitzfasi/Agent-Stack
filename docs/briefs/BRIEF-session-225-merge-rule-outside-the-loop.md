# BRIEF — Session 225: Hands-on merges outside the loop

**Date:** 2026-12-16 · **Mode:** autonomous · **Branch:** `session-225-handson-merge-rule-outside-the-loop` · **Item:** hands-on

## Goal
Define when the owner's yes lets a hands-on session merge outside the loop. Follow the hands-on task spec for decision 120 and keep releases with a person.

## Decisions and assumptions
- None beyond the task spec.
- The loop tracks usage. Skip the separate guard because it downloads a package.

## Done when
- Rule 8, decision 120 and the hands-on guide agree. The loop keeps its exit code and explains which rule applies.
- Compare the core rules, guard and coordinate tests before and after. Check the diff for duplicates and private data.
- Report other merge instructions under Open and flag the pull request for the owner's yes.
