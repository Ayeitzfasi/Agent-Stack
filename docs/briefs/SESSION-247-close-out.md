# SESSION-247 — Describe the kit as it works today — Close-out

**Date:** 2026-12-18 · **Brief:** [`BRIEF-session-247-describe-the-kit.md`](./BRIEF-session-247-describe-the-kit.md) · **Branch:** `session-247-kit690-describe-the-kit`
**Disposition:** **DONE**, not merged yet. Wording only, rebased onto main after PR #27 merged.
**PR:** #30 — "Session 247: KIT-690, describe the kit as one bot per project"
**Effort:** not measured: this session cannot see its own usage totals.

## What changed
- `README.md`: a new opening says what the kit is (matching the GitHub About box) and who it is for. It has seven "How work flows today" steps, including the agents' own reviews on an early draft pull request, which can be switched off.
- `README.md`: the first chart now follows one "Idea" through the flow, and the sentences after it match. A second chart shows one agent's build steps, with the reviews, quick tests and GitHub checks as a fork and join.
- `README.md`: "coordinator" is now "project bot" wherever it describes today's loop. The Coordinator row is folded into the Project bot row. The Self-check, Propose, Check and Fix rows of the stage table follow decision 122. The principles line keeps #27's wording, with "project bot".
- `.claude-plugin/plugin.json`, `.codex-plugin/plugin.json`, `.claude-plugin/marketplace.json`: description text only, the two About-box sentences. No other field changed.
- `docs/briefs/`: this session's brief and close-out.

## Business rules
None

## Tests
- `jq empty .claude-plugin/plugin.json .codex-plugin/plugin.json .claude-plugin/marketplace.json`: 1 passed, 0 wrong. Last line: none; it exits 0 and prints nothing.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD`: 1 passed, 0 wrong. Last line: `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `python3 -I tests/codex-package/2026-12-17-test-package.py` (reads the plugin manifests): 18 passed, 0 wrong. Last line: `18 passed, 0 wrong`
- `npx --yes --ignore-scripts jscpd@5.4.3 --baseline-from-ref origin/main --fail-on-new-clones 0 --fail-on-empty --no-tips --reporters silent .`: 1 passed, exit 0, no new clones. Last line: `Duplications detection: Found 231 exact clones with 2678(3.07%) duplicated lines in 637 (12 formats) files.`
- Mermaid rendering: not run on this Mac, because no renderer is installed and installing one is out of bounds. Both charts use only syntax the earlier chart rendered with (quoted labels, `-->|label|`, `{}` nodes), and the QA reviewer checked node ids and labels by reading. GitHub's pull request file view shows the render.
- Guard and coordinate tests: not run, as the task says. CI runs them.

## Reviews
The size helper (`--kit`) gave size `rules` (the plugin manifests), level `full`, effort `medium`, reviewers QA and reuse, plus security. No screen file, so no design review. All three reviewed commit b045a2d.
- `security-reviewer`: `PASS`, 1 note (not-run checks, now run above).
- `reuse-reviewer`: `PASS`, 4 notes. Fixed: the paragraph after chart 1 no longer repeats term definitions (50e59c7). Open: the About-box sentence lives in four files; the kit guide's coordinator wording; jscpd now run locally.
- `qa-reviewer`: `PASS (0 blocking, 1 test marked "not run")`, 6 notes. Fixed in 50e59c7: security and design run when the change needs them; the agent's tests sit beside the reviews in step 5; the heading is now `##`. Kept as the owner asked: chart 2's close-out at "mark ready", and "rules and data, then screens, then tests". Both are the owner's wording in the chart request.
- No reviewer blocked, so no recheck ran. 50e59c7 only narrows wording to match decision 122 and was not reviewed again.

## Decisions
- `new-oq-1`: wait for PR #27? Options: commit now and fix conflicts later, or draft now and commit after #27 merges. Choice: draft, wait, rebase, then commit, as the spec ordered. Reason: same files, and #27's wording is newer. Undo: none needed.
- `new-oq-2`: run reviews although the spec said "Reviews: skipped, wording only"? Options: skip as the spec said, or follow decision 122, which merged after the spec was written and allows a skip only at size `docs`. Choice: run QA, reuse and security, since the helper said `rules`. Reason: the coordinator checks a skip with the same helper, so a skip would have been sent back. Undo: none needed; the reviews changed only wording.
- `new-oq-3`: the plugin descriptions are the About-box sentences exactly, so they drop #27's review sentence, `/zeroe-start` and "only the owner releases to prod". Options: keep a third sentence, or match the About box in one or two sentences. Choice: match it, as the spec limits them to two sentences. The README carries the rest. Undo: revert the three description lines.
- `new-oq-4`: where conflicts with #27 overlapped, I kept the newer rows in the stage table (they cover #27's points and use "project bot"). In the principles line I kept #27's sentence with "project bot". Undo: revert README.md.

## Open items
- `new-1`: `docs/guide/2026-12-12-kit-guide.md` and `templates/project/README.md` still describe a separate coordinator in places. Outside this task's file list.
- `new-2`: the About-box description is kept by hand in four places: the README, both plugin manifests and the marketplace entry, plus GitHub. A small check could keep them identical.
- Chart 2 shows the close-out at "mark ready", matching the draft flow, while the worker rules still say `/zeroe-ledger close` runs before the pull request opens. The rule could say when the close-out lands in the draft flow.

## For the reconcile
**Scoreboard:** the README and plugin descriptions node → **Current** at the reconcile: they describe one bot per project and agents' own reviews.
**Open items resolved:** KIT-690
**New open items:** `new-1` — Replace the separate-coordinator wording in the kit guide and the starter README · severity: low. Newcomers read two setups. **Trigger:** the next change to either file. `new-2` — Check that the four copies of the kit's one-line description match · severity: low. They can drift apart. **Trigger:** the next About-box change.
**Decided by the project manager:** `new-oq-1`, `new-oq-2`, `new-oq-3`, `new-oq-4`
**Variances:** `new-v-1` — the spec said to skip reviews; decision 122, merged during the task, required them (`new-oq-2`).
**Bugs:** none
