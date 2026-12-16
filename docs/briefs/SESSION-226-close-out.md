# Session 226 — Try the setup skills

**Date:** 2026-12-16 · **Brief:** [BRIEF-session-226-try-the-setup-skills.md](./BRIEF-session-226-try-the-setup-skills.md) · **Branch:** `session-226-kit209-try-the-setup-skills`

**Disposition:** DONE, not merged yet. Both authorised trials completed.

**PR:** #2 — "Session 226: Try the setup skills on disposable projects"

**Effort:** Not measured. No session usage figures were available.

## What changed
- [Setup skills trial](../testing/2026-12-16-setup-skills-trial.md) records the plan, commands, checks, limits and ranked findings for `/adopt-repo` and `/new-project`.
- The paired brief and close-out record this session. No kit behaviour changed.

## Business rules
None.

## Tests
- Report checks (`test -s`, `grep -qi 'not run'`, `git diff --quiet origin/main -- skills templates hooks bots`) passed 3/3 with no output. No kit test script covers these documents.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and the same command with `--words "$T/words"` passed 2/2. Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` exited 0. The kit scan reported 235 clones (3.4%), none in the trial report or brief. Last line `time: 293.682ms`.
- `python3 -I "$CHECK" check . --format both` ran once on the stripped base. Last line `Pieces: 0 present, 6 missing, 1 differ. Planned writes: 6. Your steps: 1. Hold: no.`
- `python3 -I "$CHECK" check . --remote` and JSON repeats completed 4/4. Adoption ended with `Pieces: 3 present, 2 missing, 2 differ. Planned writes: 0. Your steps: 1. Hold: no.` New project ended with `Pieces: 5 present, 1 missing, 1 differ. Planned writes: 0. Your steps: 1. Hold: no.` JSON output ended with `}`. Neither sandbox had prod.
- `bash scripts/setup.sh` in setup-trial failed once, ending with `setup: the workspace is set up, but scripts/check.sh failed; see above.` After formatting only Ledger JSON the retry passed, ending with `setup: done.` Its `bash scripts/check.sh` went from `1 check(s) failed. See the FAILED lines above.` to `All checks passed.` All seven npm stages exited 0 on retry. Vitest reported `No test files found, exiting with code 0` and ended with `exclude:  **/node_modules/**, **/.git/**, tests/e2e/**`. Three moderate audit findings remain.
- Sandbox `npm run dupcheck` passed 2/2 with zero clones. Last lines were `time: 283.923ms` for adoption and `time: 349.798ms` for setup-trial.
- Local HTTP probes passed 2/2. Local browser assertions were **not run** because `GSTACK_SKIP_ASIDE=1 "$B" goto "$url/"` could not find Chromium headless shell 1254. GitHub ran `npm run test:e2e` separately. The adoption log said `4 passed (3.2s)` and the new project log said `3 passed (2.0s)`. Checks passed and deploy skipped on both.

## Decisions
- `new-oq-1` — Which Ledger tier to exercise? Chose full over minimal to cover journal and support files on both trial branches. Repeat with minimal to compare.
- `new-oq-2` — How to proceed after the formatting failure? Chose targeted Prettier over reformatting the entire project to preserve existing files. Both temporary JSON files retained identical values. Use the compact adapter layout to reproduce.
- `new-oq-3` — How to cite the public trials without account names? Chose verified numeric GitHub API links over owner URLs. Follow each record’s html_url to recover the web link.

## Open items
Repository creation, first main and prod pushes, a clean Mac, account trust, project registration and schedules remain untested. The existing GitHub scope excluded project boards. Only the seeded CI browser ran.

## For the reconcile
- **Scoreboard** — Add the sandbox setup trials under Exercised, with the formatting workaround and limits. No release or installation claim.
- **Open items resolved** — KIT-209 setup trials only. Keep the wider clean repository move open.
- **New open items** — `new-1` (high) disclose the README append and conflicting push rules before adoption approval. `new-2` (high) verify Ledger formatting and correct starter test instructions before release. `new-3` (medium) review the development audit findings and clarify expected setup output and run arguments during the next starter refresh.
- **Decided by the project manager** — new-oq-1 through new-oq-3.
- **Variances** — None.
- **Bugs** — `new-bug-1` adoption plan omits the README append. `new-bug-2` compact Ledger JSON fails starter formatting. Neither repaired.
