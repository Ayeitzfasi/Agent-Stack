# Release checklist

A release is a pull request from `main` into `prod`. Only a person merges it, and the push to `prod` deploys (the Production line in `CLAUDE.md`). Agents prepare; the person releases. Copy this list into the release pull request's description and tick each step.

## Before the merge

- [ ] **Person checks.** Open `docs/person-checks.md`. Every row with "Blocks release: yes" has a Done date. If one is open, stop: the release waits. List the other open checks in the release notes.
- [ ] **Release notes.** Run `python3 scripts/2026-12-12-release-notes.py --version <new tag>` and paste its "Release notes" part into the pull request. It lists the merged pull request titles since the last tag. It only reads: it never tags, pushes or deploys.
- [ ] **Checks.** CI is green on the release pull request.
- [ ] **Backup.** A backup of the production database less than a day old exists, and you know where it is (`docs/runbooks/backup.md`). If there is none, take one now.
- [ ] **App Store readiness**, for an app submitted to Apple (skip otherwise), before the build goes to App Review: walk every AS item in the PRD's "App Store readiness" section and the App Store research task's map, one by one. Record each result (pass, fail or not applicable, with its evidence: the test, screenshot or file the item names) in the release's Ledger session, in its close-out. If any item fails, or one has no evidence, stop: nothing is submitted until it passes. The person submits to Apple (decision 57).
- [ ] **Migrations**, if the release has a new file in `migrations/` (skip otherwise):
  - [ ] Back up: export the production database and note where the copy is (Cloudflare D1: `wrangler d1 export <db> --remote --output <file>`). Check the file is not empty.
  - [ ] The migration only adds (expand). A step that removes or renames (contract) waits for the next release, once no running code uses the old shape.
  - [ ] Apply: the deploy applies it, or the person runs the project's apply command. Note the time.
  - [ ] Check: the new tables or columns are there and the app works.
  - [ ] Undo, if the check fails: run the migration's `migrations/undo/` file, or restore the backup. `scripts/check.sh` has proved the undo file on an empty database.

## The merge and the tag

- [ ] Merge the release pull request into `prod`. The push deploys.
- [ ] Tag the merge commit with the version, for example `v1.4.0`, and push the tag. A person does this.
- [ ] **Smoke check.** The site loads and the main path works.
- [ ] **Monitoring.** An alert arrives: the uptime check (pause and resume it, or use its test alert) and the error tracker (send its test error). Both are named in the Monitoring line of `CLAUDE.md`.

## After the merge

- [ ] **Restore rehearsal** for this release (`docs/runbooks/backup.md`, "The restore rehearsal"): restore the newest backup into a throwaway database and check the app reads it. Give its date and result to the evidence note with `--restore "<YYYY-MM-DD> passed"`.
- [ ] **Evidence note** (decision 25). Run `python3 scripts/2026-12-12-release-notes.py --from <previous tag> --to <new tag> --released-by <who> --restore "<date> <result>" --part evidence` and save its output as `docs/releases/<new tag>.md` through a pull request into `main`. It lists each pull request in the release, who reviewed it, which checks passed, and who released it.
- [ ] **Tell the client**, if they want release notes. Send the release notes, not the evidence note.
- [ ] If anything is wrong: `docs/runbooks/rollback.md`, then `docs/runbooks/incident.md`.
