# Agent-Stack build status

**Last updated** 17 December 2026 (reconciled session 236, merge d334d5b).

The second Mac is set up. One-message setup and project management in Home passed offline checks. Both still need live trials.

This is a public repository. There is no licence and no release yet. Anyone can read it. Check that you have permission before using or sharing the code.

The kit contains 26 skills for Claude Code and Codex, four optional reviewers, hooks, a starter project and the Ledger. New projects can request one bot in a private Home chat. Existing bots and managers stay in place until a verified handover. The [loop](2026-12-06-agentic-loop.md) covers discovery through checked merges and human release. The earlier two-project repeat and Knowledge check used the source setup.

On 16 December the owner confirmed that the second Mac has both bots and the kit in Claude Code and Codex. One notification test produced exactly one alert. Tailscale and Orca connect both ways, and the phone lists both Macs over mobile data. GitHub blocked checks for an existing private project over a failed payment or a spending limit. Only the owner can clear that block.

| Stage | Status | Record | Notes |
|---|---|---|---|
| Built | Current | [Session 224](briefs/SESSION-224-close-out.md) | Merged as PR #1, merge commit 7d1ace4. Recorded the imported decisions, expanded the [upgrade guide](2026-12-13-kit-upgrade-procedure.md) and labelled both retired guards. No enforcement changed. |
| Built | Current | [Session 225](briefs/SESSION-225-close-out.md) | Merged as PR #3, merge commit ad54040. Core rule 8 and decision 120 define hands-on merges without a coordinator run. The core suite passed 43 checks. Only a person releases. |
| Exercised | Current | [Session 226](briefs/SESSION-226-close-out.md) | Merged as PR #2, merge commit 1ca37e3. Both [setup trials](testing/2026-12-16-setup-skills-trial.md) passed CI after formatting Ledger JSON. The two existing repositories had no `prod`. Playwright passed in CI. Local browser checks could not start. |
| Built and exercised | Current | [Session 227](briefs/SESSION-227-close-out.md) | Merged as PR #4, merge commit be97aed. The adoption plan discloses the README append and flags push conflicts. The starter guide matches the checks. All 57 setup cases and both local formatting trials passed. |
| Exercised | Current | [Session 228](briefs/SESSION-228-close-out.md) | Merged as PR #5, merge commit c7efae3. Both [GitHub installs](testing/2026-12-16-clean-install-rehearsal.md) worked in empty folders on a Mac with tools already installed. Session 231 addressed the preview failure found in this rehearsal. |
| Built and exercised | Current | [Session 229](briefs/SESSION-229-close-out.md) | Merged as PR #6, merge commit 80bc6b8. The starter, skills and control maps now distinguish hands-on work from the loop. Temporary new and adopted projects both received rule 8. Existing custom rules stay in place. |
| Built | Current | [Session 230](briefs/SESSION-230-close-out.md) | Merged as PR #8, merge commit 1a29295. The [upgrade guide](2026-12-13-kit-upgrade-procedure.md#when-codex-refreshes-the-kit-by-itself) explains automatic startup refresh, manual updates and owner hook review. Both wording checks and five local links passed. No settings changed. The switch to `prod` still needs a release test. |
| Built and exercised with fixtures | Current | [Session 231](briefs/SESSION-231-close-out.md) | Merged as PR #9, merge commit 55b54f7. All 493 local checks passed across five suites. The [one-message setup](guide/2026-12-16-second-mac-checklist.md#the-one-message) covers restart, grouped hook reviews and version previews with Orca closed. KIT-668 will test the full setup in a real account. |
| Project learning | Current | [Session 232](briefs/SESSION-232-close-out.md) | Merged as PR #13, merge commit a87605d. Decision 121 replaces 116. The [project bot](../skills/project-bot/SKILL.md) reads project material and shows sources before the owner approves private notes. All 29 fixture checks passed. The full process still needs an owner-led trial. |
| Home coordination | Current | [Session 233](briefs/SESSION-233-close-out.md) | Merged as PR #14, merge commit 4b14e7b. Home reuses the existing loop. All 24 [Home](../skills/coordinate/2026-12-17-home-chat.md) tests and 1,591 coordinator checks passed. Home verifies item states and scope and holds incomplete results. Replacing an idle Home can leave the run unbound. Handover, worker starts and CI wake-ups still need a live trial. |
| Orca setup on request | Current | [Session 234](briefs/SESSION-234-close-out.md) | Merged as PR #12, merge commit 867dca1. [Setup](../skills/project-bot-setup/SKILL.md) previews the exact request, offers only missing connector access and checks trigger options and both Home destinations before activation. All 109 isolated checks passed. Live setup remains unverified. |
| Project setup and guidance | Current | [Session 236](briefs/SESSION-236-close-out.md) | Merged as PR #15, merge commit d334d5b. Setup and adoption use one verified Home on request. Updates preserve existing bots, trust and ownership. Fixtures passed all 147 setup, 26 legacy bot, 30 project bot and 53 updater checks. Installation and transfer still need live verification. |

On 17 December a fresh Codex terminal opened with a newer kit and four hooks needing review. The owner kept all hooks and chose to review them in a fresh terminal. See [KIT-674](../KIT_OPEN_ITEMS.md#one-bot-per-project) for the installer previews and trust limits.

The [work queue](../KIT_OPEN_ITEMS.md) tracks the project bots, repository creation, the owner’s first pushes and the remaining checks before and after release. New session records belong in the [journal](briefs/). Earlier sessions and their merge history stay in the archive.
