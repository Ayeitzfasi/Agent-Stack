# Agent-Stack open work

**Last reconciled** 18 December 2026 (reconciled sessions 248, 249, 250 and 251, merges a206fcb, f841b0a, 16eaef3 and 91c3529). Session 223 came with the import. Its decisions remain under OQ-831, OQ-832 and OQ-833.

Archive ID floors, KIT-656, OQ-830, V-55, BUG-39

KIT numbers identify work. P numbers are archived plan lines, G and C identify gaps, and W0 refers to an earlier check. Keep these references with their job.

## Open

### One bot per project

[Decision 121](docs/2026-12-06-decisions.md) records the owner’s 16 December choice. One requested project bot manages work in its private Home through the existing `/coordinate` loop. The current manager stays responsible until an owner-requested handover is verified. Only a person releases.

1. **KIT-674 · Prove a completed Codex turn after the kit change** — Open. On `main`, Codex gets skills only with no Zeroe hooks. Claude Code keeps all four. Sessions 235 and 240 added safeguards and packaging. The host that owns the chat has yet to prove a completed Codex turn. Require [complete evidence for one turn](docs/testing/2026-12-17-codex-turn.md) from that host. Finished Codex workers, a fresh terminal, hook approval and the synthetic checks in session 241 do not prove a completed turn.
2. **KIT-678 · Check the legacy Stop failure in Home** — Open. Session 237 protected shared installation and added an offline check (PR #18, 9d750cf). For the legacy package, require a matched successful Stop on a completed turn in the affected Home. Preserve approvals and follow KIT-684.
3. **KIT-684 · Identify the failing Stop source and prove recovery** (high, session 238, new-1) — When authorised evidence from the same server is available, compare discovery and execution for the affected turn. Identify the failing command and confirm its recovery. The isolated handler test cannot attribute the failure.
4. **KIT-685 · Check the skills package on both Macs** (high, session 239, new-1) — The safeguards and integration have merged. With owner approval, start with the [updater](skills/setup-mac/2026-12-15-update-kit.py) in `--check` mode only. A healthy older kit should show a version change without repair. For separately approved trials, pause starts, check each account, fresh and loaded chats and a cold Home resume. Test skill access, unrelated hooks, Claude’s four hooks, written rules, recovery and both copy checks. Verify existing profiles and adopted projects separately.
5. **KIT-702 · Stop the extra blank terminal tab when an agent starts** (medium, 18 Dec 2026, batch follow-up) — `orca worktree create` opens a blank shell, then the worker opens its own chat or terminal. Each agent shows two tabs. Check that only the worker’s tab opens.
6. **KIT-703 · Update the Claude kit when Orca links the profile’s plugins folder** (medium, 18 Dec 2026, batch follow-up) — On a Mac where the Orca Claude profile’s plugins folder links to the main one, [update-kit.py](skills/setup-mac/2026-12-15-update-kit.py) refuses the update or fails. Verify updates with the link in place.
7. **KIT-704 · Check Home effort when Usage selects no Codex model** (low, 18 Dec 2026, timed trial) — Usage `pick` named no Codex model, so `home-start` leaves effort at the account default. Check a Home start where the project and account settings differ. See OQ-918.
8. **KIT-675 · After the release, use testing and feedback to plan the next build** — Live testing is pending. Add staging and user testing, assign an agent to bugs found there and use telemetry and user requests to draft the next product requirements document (PRD) for a person to approve.

**At the next owner-led project bot trial**, verify installed Home support, bot creation, read-only learning, approval before saving, requested setup and scheduled delivery. Exercise handover, a linked worker, a CI wake-up, merge checks and cleanup. Home checks the actual item states (`planned`, `in_progress`, `waiting`) and worker scope. Incomplete lists block progress. A completed repair stays in `fixing` until the coordinator verifies it and moves it to `waiting-checks`.

Keep the same Home for an idle run. Replacing it may leave the run unbound even with queued files. For an owner-requested replacement, verify the checkpoint and Orca’s transfer receipt for the same bot and run. If ownership is unclear, stop without rebinding. See the [Home handover procedure](skills/coordinate/2026-12-17-home-chat.md#owner-requested-home-refresh-after-hook-approval).

### Worker reviews

- **KIT-691 · Clarify reviewer independence** (low, session 245, new-1) — On the next change to [setup-mac](skills/setup-mac/SKILL.md), replace “optional reviewers” with “Reviewers stay read-only and separate from the builder”.
- **KIT-693 · Explain the review setting** (low, session 245, new-3) — On the next [new-project](skills/new-project/SKILL.md) change, name `loop.workerReviews` alongside `loop.mode`.
- **KIT-694 · Test routing for review requests** (medium, session 245, new-4) — On the next [coordinate evaluation](evals/coordinate/) change, test that plain-language requests to switch reviews on or off and to request a review reach `/coordinate`. Only the description text is checked today.
- **KIT-695 · Measure review times** (low, session 245, new-5) — Five worker pull requests under decision 122 have merged (#30 and #32–35). The [18 December trial](docs/KIT_BUILD_STATUS.md) measured four tasks. Time more runs including a longer Codex review before reporting a median.
- **KIT-696 · Distinguish wording edits from rule changes** (low, session 245, new-6) — When a skipped review is returned for wording alone, check whether the size helper can recognise such edits in rule and skill files. Allow a skip only if it can. With `--codex` the helper never returns `docs`.
- **KIT-697 · Enforce the draft hold in terminal mode** (low, session 245, new-7) — At the next merge-check task, seek owner approval for a separate change to check draft status in `merge-check.sh` or the terminal merge step. The written rule and GitHub already hold drafts.

### CI

- **KIT-686 · Watch for another timeout after checkout** (low, 17 Dec 2026, batch follow-up) — Open. On 17 December the `review-pr` job on `main` at `cdb660a` passed its tests, then hung in GitHub’s post-checkout step and hit the time limit. A rerun passed. Investigate only if this happens again.

### Kit descriptions

- **KIT-700 · Align project bot guidance** (low, session 247, new-1) — When the [kit guide](docs/guide/2026-12-12-kit-guide.md) or [starter README](templates/project/README.md) next changes, replace wording that suggests a separate coordinator.
- **KIT-701 · Check the four copies of the kit description** (low, session 247, new-2) — At the next GitHub About change, check the README, both plugin manifests and the marketplace entry against the same description to catch drift.

### Before the first release

**Second Mac, 16 Dec 2026.** The owner confirmed the kit in Claude Code and Codex, both bots and exactly one alert from one notification test. Each Mac reaches the other over Tailscale and Orca is connected both ways. The phone lists both Macs over mobile data. (P1963, P1974, owner step 31, KIT-504, KIT-505, KIT-559, KIT-136)

1. **Try repository creation and the first pushes** — Use `new-project` to create a repository. Have the owner make the first pushes of `main` and `prod`. Both steps remain untried after the [trials in existing repositories](docs/testing/2026-12-16-setup-skills-trial.md). (P1060, G109, KIT-47, KIT-151, KIT-57, KIT-72, KIT-613, KIT-614)
2. **Resume the private project connection** — GitHub did not start checks on the existing project during setup on the second Mac. Only the owner can resolve the failed payment or spending limit. Once cleared, retry the checks and verify the connection.
3. **KIT-668 · Try setup from one message** (medium, session 231, new-2) — At the next owner-led setup, start with [the one message](docs/guide/2026-12-16-second-mac-checklist.md#the-one-message) in a real account. Time the setup, resume after restart and verify the prefixed jscpd version, grouped Orca hooks and version preview with Orca closed.
4. **Finish checking the installed kit** — Verify rules, skills, Ledger paths, account trust and hook timing. Preview an update with Orca open and check that bot edits survive. Verify that a reply resumes work through a practice merge. Offer stale-rule repairs for approval. (KIT-635, KIT-652, KIT-656, KIT-71, G55, G87)
5. **Remove the two test repositories when no longer needed** — The owner agreed to deletion once nothing depends on them. Verify the targets and retain the evidence first. Keep the archive. Any obsolete scratch folder needs separate consent (P673).
6. **Make the first release** — Only the owner creates `prod` and releases. Verify both tools select the branch over a same-name tag, ignore changes found only on `main` and flag stale installs. Record versions and update settings. (KIT-594, KIT-593, KIT-615, G36, G37, owner step 29)

**Checks and owner decisions on 16 Dec 2026**

- The slow Codex policy test ran on this Mac at `1ad3477`. All 553 checks passed, none wrong.
- The owner locked `prod` on GitHub. The rules block deletion and force pushes, require a pull request and allow no bypass. The owner chose no ruleset for `main`.
- Skill evaluations were **not run on this copy**. The owner decided to skip them before the first release.

### The eight left-out tasks

Start after release, no earlier than the week of 21 December 2026. Follow this order.

1. **Overnight running** — Supervise short rounds, locks and recovery before a full night. Check capacity, consent, usage and wake-ups. Compare the morning summary with Git, merges and human checks (KIT-212, KIT-159, C9, owner step 30). (P544, P361, P494, KIT-12, KIT-133, KIT-137, G31, G56, G80, W0-19)
2. **Dead-man alert** — The owner activates an off-Mac service and sets the private heartbeat address. Stop and resume a test signal to verify the phone alert and recovery. (G33, KIT-562, KIT-563)
3. **Separate GitHub identities for bots** — Choose accounts and plan. Prove server protections on a disposable target. Verify that only the project bot merges agent work into `main` in the loop and only people release. Record the actual merger. (P506, KIT-14, G42, G61, KIT-273, owner steps 5 and 7)
4. **Design system library repo** — Build the internal library with guides, tokens, components and checks. Set its profile path and test a real screen and proposals. The owner approves the method, plugin removal and merges. (P1317, G117, owner step 22, KIT-606)
5. **Lost-Mac practice run** — Walk through the [runbook](docs/2026-12-13-lost-mac-runbook.md) on both Macs with the owner. Check the nine unknowns, FileVault, screen lock and Find My without revoking access. (G39, C14, KIT-518)
6. **One project from start to end** — Run a small internal project through the checks below. Record every step that needed a person. (KIT-13, G89, owner step 4)
7. **Retro** — Review delays, missed rules, duplication and the value of Ledger. Update rules from evidence. The owner chooses the next stage. Repeat at stage boundaries. (P644, G44, owner step 34)
8. **Remaining sharing work** — Decide rights, credit and licence terms before distribution. Add approved contributor, reporting and release notes. Address the public archive separately and verify access for the intended audience. (KIT-127, KIT-128, KIT-124)

**Checks for one project from start to end**

- Try the welcome flow on a clean account, time it, update the guide and check bare commands, hints, short help and six plain-language requests including one unmatched request (KIT-231, KIT-214, G121, P440).
- Turn a conversation into a spec, reject missing sign-off, test a change with renewed agreement and replan only affected work. Check quality targets, build from the brief, run a clickable seeded prototype through the design gate and record approval (KIT-16, KIT-238, KIT-218, G1–G3, owner steps 20–21). Exercise the ready-spec queue through merge and check an autonomous choice reaches the summary (KIT-65, P451, P1982).
- Prove workspace setup, secrets and seeds in new workspaces, the duplicate checker and its baseline cleanup. Confirm the known duplicate and sample 20 results privately (KIT-15, KIT-202, KIT-191, G5, G6, G8, G96, owner step 9).
- Test the starter's four failures for dependency risk, licence, types and lint. Verify coverage per acceptance criterion, a grouped Dependabot change and isolated local browser evidence (KIT-165, KIT-178, KIT-234, G10–G12, G101). Check active hours and tokens against a worker session, excluding idle time (P329).
- Prove release evidence, monitoring, incident and bug handling, human release and a rollback rehearsal on a test project (KIT-188, G24–G29, C10, owner steps 11–12, 14–15, 17–18). If opted in, verify three documentation pages against three merges, business rules, reasons and requesters (KIT-276, G100).

### After the first release — maintenance

- **KIT-659 · Remove both retired guards** (session 224, PR #1). Replace the permission check in `post-review.sh` before removing `2026-12-06-guard-hard-rules.sh` and `2026-12-15-codex-guard-adapter.sh` from `hooks/`. Follow the PR #1 inventory for tests, CI jobs, reviewers, evaluations and docs. Preserve the independent push and registration checks.
- **KIT-660 · Check remaining coordinator-only wording** (medium, session 225, new-1). KIT-658 covered the starter, skills and maps in session 229. At the next rules refresh, check the remaining Contract and migration references to merge-check in the Ledger skill against core rule 8 (PR #3).
- **KIT-663 · Review three moderate audit findings in the starter’s development packages** (medium, session 226, new-3). Check these at the next starter refresh. Session 227 corrected the setup output and run instructions.
- **KIT-664 · Correct the saved adoption plan** (session 227). In `evals/adopt-repo/own-claude-md-kept/scaffold.sh`, replace the old promise to leave the README alone and count the append.
- **KIT-669 · Explain what declining Find My Mac means** (medium, session 231, new-3) — At the next revision of the [protection guide](docs/2026-12-13-mac-secrets-list.md) and [lost Mac runbook](docs/2026-12-13-lost-mac-runbook.md), explain that remote lock and erase are unavailable when the owner declines Find My.

### Later

- **Context graph** (P1993, KIT-278, G118, owner step 23). Before client ingestion obtain an authorised security sign-off on the source integration and choose the feed. Use the two schemas for separate operations and customer stores in an isolated demonstration. Leave the existing database alone. Start with full-text search, measure storage, review inferences from ten approved sources, link change records and evaluate semantic search later. Route `new-project` inputs through the project bot.
- **Dashboard** (P2038). When events exist, provide read-only fleet, engineer, project, owner inbox, metrics and onboarding views.
- **Move to Zeroe's GitHub** (P2042, G13, G38, C13, owner step 32). Owner settles access, costs and transfer. Update install addresses and prove another engineer can go from a blank Mac to a merged task with a handoff.

**Maintenance when the relevant work comes up**

These follow-ups add no release gates.

| When | Follow-up | References |
|---|---|---|
| Client work | Confirm policy, audit lead, scope and dates. Check control references, missing PRD answers, secret and dependency failures, and release evidence. Cost daily backups and rehearse an isolated restore under a day old. Get approval for close-out cleanup, including transcripts. The owner sends weekly updates (G47, owner steps 25 and 33). | KIT-605, KIT-561, KIT-566, G41, KIT-560, KIT-573, KIT-574, KIT-279, KIT-280, G40 |
| Mobile or tool trial | Check App Store requirements and a planted change. The owner handles Xcode, simulator and device access (owner steps 10 and 24). Check licences and maintenance before trying Serena or context-mode. Compare tokens per merge against the baseline. | KIT-216, P1218, KIT-169, KIT-489, G104 |
| Tickets or publishing | Verify connector permissions, creator mapping, first-write approval and merged status. Limit helpers to opted-in pages and the approved service. Carry pending specs forward and show owner holds. | KIT-247, KIT-542, G116, KIT-108, KIT-520, KIT-131, KIT-243, KIT-244 |
| Usage and estimates | From 18 December compare the second report with account readings and the archived baseline. Report savings and gaps. Check both Macs for missing files, ten tasks per size, real start limits, holds, 95–99% usage and alternate-account wake-up. | KIT-23, KIT-24, KIT-268, G102, W0-17, KIT-500, G4, KIT-4, KIT-74, KIT-80, KIT-267, W0-12 |
| Recovery and capacity | Exercise handover, replies, retries, account identity, trust, workspace detection, flags and cleanup. Validate minimal usage samples, timing, malformed readings, resets and receiver load. Include Codex in stall limits and recheck capacity on repairs and restarts. | KIT-8, KIT-66, KIT-111, KIT-487, G78, KIT-70, KIT-82, KIT-69, KIT-75, KIT-76, KIT-463, KIT-77, KIT-79, KIT-81, KIT-84, KIT-85, KIT-86, KIT-643, KIT-156, KIT-157, KIT-158, KIT-175, KIT-237, P334 |
| Dispatch and watchers | Check held Git environments, log protection, locks and concurrent trimming. Separate port, database and migration conflicts. Support human dependencies. Validate scope, effort, branch, title and Ready status, then test requeue after correction. | KIT-174, KIT-461, KIT-19, G15, KIT-160, KIT-40, KIT-112, KIT-113, KIT-87, KIT-130 |
| Setup changes | Fetch released settings. Document local trust and preserve edited bot instructions. Restore the worker sidebar if Orca supports it. | KIT-230, KIT-636, KIT-637, KIT-640, KIT-639 |
| CI and release | Independently verify scanner and workflow changes, moved files and uncertain workflow referrals. Test release wording, shell portability, install scripts, relative worktrees, job balance and test cleanup. | KIT-149, KIT-152, KIT-498, KIT-545, KIT-546, P286, KIT-162, KIT-179, KIT-307, KIT-543, KIT-557 |
| Coordinator or Ledger | Share helpers and model defaults, read state once and retire aliases safely. Reserve decisions at dispatch. Simplify reconciliation and verify refusal and reversal. Check scope, follow-ups, lessons cursor and breakdown coverage including account-start tests. | KIT-50, KIT-68, KIT-465, KIT-532, KIT-249, KIT-284, KIT-476, KIT-630, KIT-616, KIT-299, KIT-300, KIT-612, KIT-642 |
| Requested reviews | Verify design settings, missing tools, screen parsing, provider choice and fresh head evidence after waits. Align risk levels, renames, rules, starter scope and legacy watcher labels. Report unreadable state. Keep client details and untrusted filenames out of posts. | KIT-27, KIT-48, KIT-49, G106, KIT-260, KIT-44, KIT-118, KIT-603, KIT-655, KIT-94, KIT-95, KIT-97, KIT-464, KIT-173, KIT-272, KIT-627 |
| Canaries and reviewers | Share CI inputs. Recheck pending jobs, workflow coverage and line numbers. Prove browser isolation and thorough settings. Grade real reports in all ten reviewer cases and investigate the clean security case. | KIT-595, KIT-596, KIT-597, KIT-499, KIT-654, KIT-271, KIT-138, KIT-143, KIT-144, KIT-625 |
| Evaluation tooling | Verify Codex setup, scoring, result format and usage interruptions. Distinguish provider errors from case failures and reviewer contests. Isolate changed hooks and personal state. Exercise edited prompts and graders. | KIT-653, KIT-295, KIT-617, KIT-618, KIT-619, KIT-297, KIT-298, KIT-626, KIT-628 |
| Case maintenance | Tighten routing and notes-only tests. Revisit seven inconclusive comparisons, judge and watcher stability, App Store wording, signed specs, discovery and repeated readiness. Cover new skills, duplicate criteria and empty tasks. Share fixtures, graders, parsing and cleanup. | P258, KIT-474, KIT-492, KIT-501, KIT-512, KIT-513, KIT-531, KIT-591, KIT-598, KIT-599, KIT-621, KIT-46, KIT-620, KIT-629 |

## Decided by the project manager

**OQ-831 · Where should the wording of a request live?** (16 Dec 2026, archive session 223, new-oq-1)

- Options were the project's private run folder or a per-project note in shared memory.
- Save `request-<id>.md` in the private run folder. Orca announces shared edits to every chat, so a shared note would expose the request to other projects.
- To undo, change the save and lookup instructions together to use another project-private store.

**OQ-832 · What confirms that a worker started?** (16 Dec 2026, archive session 223, new-oq-2)

- Options were a reply to the start allowance, a status message or the completion report.
- Reply to the allowance once the dispatch is recorded or a hold is confirmed. A reply wakes the asker. Recording the dispatch first lets the capacity check count the new worker.
- To undo, change coordinate steps b and g and the allocation instructions together.

**OQ-833 · When should the run limit differ from three workers?** (16 Dec 2026, archive session 223, new-oq-3)

- Options were to follow an explicit owner limit or lower the limit for memory pressure, or to raise it automatically from one reading.
- Follow the owner's limit and lower it for memory pressure. All projects on the Mac share the free-memory floor, so one reading cannot justify a raise.
- To undo, restore three workers through the existing procedure for an idle run's settings.

**OQ-834 · Remove the retired guard now or label it first?** (16 Dec 2026, session 224, coordinator’s round)

- Options were immediate removal or a label followed by removal after release.
- Label it now. `post-review.sh` still runs the guard, and CI and about ten tests name it.
- To undo, revert the label lines in the two scripts.

**OQ-835 · How should G69 check the no-run reply?** (16 Dec 2026, session 225, new-oq-1)

- Run merge-check for every assertion or capture one reply.
- Check the exit code, original prefix and hands-on guidance together so they describe the same invocation.
- To undo, restore the original pipeline and check the suffix separately.

**OQ-836 · Which Ledger tier should the trials use?** (16 Dec 2026, session 226, new-oq-1)

- Choose minimal or full.
- Use full on both branches to cover the journal and supporting files.
- To undo, repeat both trials with minimal.

**OQ-837 · How much should the formatting retry change?** (16 Dec 2026, session 226, new-oq-2)

- Format just Ledger JSON or the entire project.
- Format only the two temporary JSON files. This preserved their values and left existing files alone.
- To undo, restore the compact example in a temporary copy to reproduce the failure.

**OQ-838 · How should the public report cite the trials?** (16 Dec 2026, session 226, new-oq-3)

- Use numeric GitHub API links or account-based web links.
- Use verified numeric links to keep account names out of the report.
- To undo, follow each record’s `html_url` to recover the web link privately.

**OQ-839 · Should bootstrap require Prettier?** (16 Dec 2026, session 227, new-oq-1)

- Require a formatter or supply a formatted example.
- Supply formatted JSON so repositories without Prettier can use it too.
- To undo, restore the compact example when a generator handles formatting.

**OQ-840 · Which push rules should the check flag?** (16 Dec 2026, session 227, new-oq-2)

- Flag every mention or match explicit contradictions only.
- Match complete bans and known guard wording against existing or planned permission. Preferences and conditions should not trigger a warning.
- To undo, broaden the phrases and their tests together.

**OQ-841 · What counts as installation evidence?** (16 Dec 2026, session 228, new-oq-1)

- Give one overall verdict or separate observations by source.
- Separate local measurements, coordinator reports and vendor instructions so the owner can see the gaps.
- To undo, replace the gaps with dated findings from the second Mac.

**OQ-842 · Should the preview reach the running Orca instance?** (16 Dec 2026, session 228, new-oq-2)

- Query real bots or exclude Orca from the trial.
- Exclude Orca to keep real bots outside the rehearsal. The preview stopped at that step.
- To undo, repeat the preview with Orca open during setup.

**OQ-843 · Which branch should Codex follow?** (16 Dec 2026, session 228, new-oq-3)

- Follow `main` or the owner’s releases on `prod`.
- Recommend `prod` after release to limit repeat hook reviews. The trial changed no settings.
- To undo, keep `main` or review a switch back with the coordinator.

**OQ-844 · Does the kit’s own CLAUDE.md need an exception?** (16 Dec 2026, session 229, new-oq-1)

- Add a cross-project exception or keep the local rule.
- Keep the local rule. This repository has a coordinator run and the handoff is mandatory.
- To undo, add the distinction if the file becomes shared project guidance.

**OQ-845 · Is changing the starter’s stop instruction enough?** (16 Dec 2026, session 229, new-oq-2)

- Change only that line or also qualify the CI handoff.
- Limit both to Orca workers because the CI paragraph independently told every reader to leave the pull request open.
- To undo, remove the qualifier if the paragraph moves to a worker-only section.

**OQ-846 · Which preferences can the owner decline?** (16 Dec 2026, session 231, new-oq-1)

- Allow Find My Mac alone or also allow automatic update timing and login items.
- Allow all three because the owner manages these preferences. Sign-ins and required protections remain mandatory.
- To undo, reconsider a choice with `--reset <id>` or narrow the allowed list in a pull request.

**OQ-847 · How should setup check another Codex installation?** (16 Dec 2026, session 231, new-oq-2)

- Require a minimum version or check the commands available in the selected account.
- Probe the five plugin subcommands and required options before writing. A version number alone cannot show which features a bundled build provides.
- To undo, install Orca’s own runtime to restore its priority.

**OQ-848 · What should trigger a new grouped hook approval?** (16 Dec 2026, session 231, new-oq-3)

- Compare visible hosts or hash all the evidence for each review.
- Hash the full list because a host can stay the same when paths or arguments change. Keep uncertain commands flagged.
- To undo, restore individual reviews and invalidate grouped approvals.

**OQ-849 · Which Git address should setup check?** (16 Dec 2026, session 231, new-oq-4)

- Read the local configuration alone or check the effective author.
- Check the effective author so the warning includes inherited settings and overrides.
- To undo, change the warning back to the local check without changing Git settings.

**OQ-850 · How should hook checks recognise repeated settings files?** (16 Dec 2026, session 231, new-oq-5)

- Compare paths or identify files by device and inode.
- Use file identity so aliases count once and distinct files with identical contents still count separately.
- To undo, revert the identity check and compare paths again.

**OQ-851 · What can a bot do without a run?** (17 Dec 2026, session 232, new-oq-1)

- Let the bot claim the project or limit it to a draft.
- Allow read-only learning and a draft. An unchecked claim could create two managers.
- To lift the hold, verify Home registration through the loop from session 233.

**OQ-852 · Can daily upkeep save notes automatically?** (17 Dec 2026, session 232, new-oq-2)

- Save each refresh automatically or ask the owner to review each change.
- Keep approved daily refreshes read-only. Require separate approval to save so stale or injected material cannot silently change instructions.
- To undo, revise the save step only if the owner changes the approval policy.

**OQ-853 · How should we test learning without a real bot?** (17 Dec 2026, session 232, new-oq-3)

- Build a simulator or use the route verifier in temporary checkouts with written scenarios.
- Use the verifier and scenarios to exercise the real ownership checks with synthetic evidence.
- Replace the paper exercise with an owner-led trial when authorised.

**OQ-854 · Should Home run a separate loop?** (17 Dec 2026, session 233, new-oq-1)

- Build a second loop or reuse the existing round.
- Reuse the round so Home and terminal work share the same limits, checks and Ledger.
- To undo, revert the Home entry point and use terminal rounds only.

**OQ-855 · Does a missing terminal handle establish a vacancy?** (17 Dec 2026, session 233, new-oq-2)

- Infer a vacancy or require explicit transfer and match the Home, repository ID and generation.
- Require the transfer and all three matches. A live chat can have a null handle.
- To undo, suspend transfers until Orca provides an equivalent ownership check.

**OQ-856 · How should Home resume work?** (17 Dec 2026, session 233, new-oq-3)

- Poll continuously or end the turn and resume on a report or scheduled wake-up.
- Use native worker reports and one item-linked CI wait per pull request head with a deadline. This keeps one consumer for each report.
- To undo, remove the wait and use authorised manual wake-ups.

**OQ-857 · Can a replacement Home take an unbound run?** (17 Dec 2026, session 233, new-oq-4)

- Bind the run again or require Orca to transfer ownership and provide a matching receipt.
- Require native transfer after an owner-approved checkpoint. The CLI hides the coordinator chat ID and cannot condition a bind on the expected generation. Rebinding could displace another manager.
- To undo, remove the refresh command and keep a fixed Home ID.

**OQ-858 · How much of an item or worker list can Home trust?** (17 Dec 2026, session 233, new-oq-5)

- Combine multiple pages or require a single complete page.
- Hold on partial results or a continuation. One complete page keeps start counts and item checks consistent.
- To lift the limit, verify that all pages refer to the same snapshot before combining them.

**OQ-859 · How should we test requested setup?** (17 Dec 2026, session 234, new-oq-1)

- Wrap live Orca commands or compare synthetic observations offline.
- Use the offline planner so tests cannot change Orca.
- Replace it when a native preview covers the same checks.

**OQ-860 · Where should schedules run and deliver results?** (17 Dec 2026, session 234, new-oq-2)

- Inherit destinations, send external copies or specify Home for both.
- Set both destinations to the verified Home so event results also stay in the owner’s chat.
- To add other destinations, require explicit authorisation and tests that read back the saved choices.

**OQ-861 · Which settings may the bot change?** (17 Dec 2026, session 234, new-oq-3)

- Change global preferences or use the supported repository visibility override where permitted.
- Limit changes to that override and give the owner steps for interface preferences. Global changes would affect unrelated projects.
- To undo, restore the previous override or switch value.

**OQ-862 · Where should setup check management rights?** (17 Dec 2026, session 236, new-oq-1)

- Add a second inventory or reuse `/project-bot`.
- Reuse the skill because it already checks conflicts, evidence and consent.
- To undo, revert the setup references to the skill.

**OQ-863 · How should older bot setup commands behave?** (17 Dec 2026, session 236, new-oq-2)

- Remove the command, rewrite marked files or keep the command without making changes.
- Keep it without writes. Older updaters call the new copy and edited files can still carry markers.
- To undo, revert the compatibility and updater changes together after review.

**OQ-864 · How should a stale chat resume?** (17 Dec 2026, session 236, new-oq-3)

- Reset the chat or check a fresh terminal and require a supported `/coordinate` handover for replacement.
- Check the terminal and require handover. The old Home cannot receive mail after replacement.
- Withdraw the optional new-chat step if continuity cannot be verified.

**OQ-865 · Where should agents read the core rules?** (17 Dec 2026, session 235, new-oq-1)

- Copy the policy into `AGENTS.md` or require the full section in `CLAUDE.md`.
- Use matching pointers to keep one project copy. Independently loaded bot and worker instructions still carry the full text.
- To undo, restore the previous instruction files together.

**OQ-866 · Should updates refresh marked bot profiles?** (17 Dec 2026, session 235, new-oq-2)

- Compare profile contents before refreshing or keep the installer from session 236.
- Keep the installer and its tests. Leaving profiles alone protects local edits and preserves runtime checks.
- To undo, reintroduce refresh only through a separately approved change.

**OQ-867 · How should recovery handle interrupted work?** (17 Dec 2026, session 235, new-oq-3)

- Resume automatically or list work in the current run.
- Use the run records for a scoped inventory. Treat observations older than 90 seconds as uncertain because the worker may have stopped.
- To undo, revert the recovery helper and its skill guidance together.

**OQ-868 · Which revision should copy checks compare against?** (17 Dec 2026, session 235, new-oq-4)

- Compare with the latest `main`, the pull request base or the pre-push commit.
- Use the base or pre-push commit. The old comparison missed a deliberate copy when `main` advanced. The coordinator included both starter instruction files, the starter checks and the release test to keep each workflow self-contained.
- To undo, restore the previous workflows and tests through a human-reviewed revert pull request.

**OQ-869 · How should recovery establish Home ownership?** (17 Dec 2026, session 235, new-oq-5)

- Reconstruct authority from handles or reuse the coordinate verifier.
- Verify the project, chat, bot, run and generation before and after reading. This catches a transfer during the read.
- To undo, withdraw the inventory command and leave coordinate unchanged.

**OQ-870 · How should recovery read a long inventory?** (17 Dec 2026, session 235, new-oq-6)

- Refuse any continuation or follow validated cursors.
- Read all item and worker pages so deferred attempts remain visible. Hold partial results, missing identities and pending starts. Never replay a launch.
- To undo, refuse continuations again if the API changes.

**OQ-871 · What demonstrates legacy Stop recovery?** (17 Dec 2026, session 237, new-oq-1)

- Rely on startup, repeat approval or require positive evidence from a completed turn.
- Preserve approvals and require the matched Stop result because execution checks the bundle again.
- To undo, replace this requirement if Codex supplies an equivalent end-of-turn check.

**OQ-872 · How should setup protect a busy installation?** (17 Dec 2026, session 237, new-oq-2)

- Warn once or enforce the updater’s process check twice.
- Check before installation and again under the shared locks. A warning allowed the busy fixture to change.
- To undo, replace both checks through a revert and follow-up change if Codex offers an atomic idle check.

**OQ-873 · How should setup diagnose Stop failures?** (17 Dec 2026, session 237, new-oq-3)

- Read histories, start a server or compare supplied event metadata offline.
- Compare offline. A live listing can create legacy trust state.
- To undo, revert the optional comparison if native diagnostics cover it.

**OQ-874 · How can the test tell that the handler ran?** (17 Dec 2026, session 238, new-oq-1)

- Accept silence or check an invocation marker, exit status and output.
- Require all three checks because a skipped command can also be silent.
- To undo, replace the marker with equivalent positive evidence if the handler changes.

**OQ-875 · How should the investigation test Stop without an event request?** (17 Dec 2026, session 238, new-oq-2)

- Continue probing the app server or use an isolated fixture.
- Use the fixture. Listing cannot trigger Stop and two confined probes returned no reply.
- To undo, replace the comparison model with a supported isolated host test when available. Keep the command checks.

**OQ-876 · Where should package discovery run?** (17 Dec 2026, session 239, new-oq-1)

- Use the installed kit, a simulation or a disposable home.
- Run real inventory in a confined home and report simulation separately. This avoids real accounts, approvals and turns.
- To undo, discard the fixtures after each run and revisit installed discovery during owner-approved trials.

**OQ-877 · Which package should move to integration?** (17 Dec 2026, session 239, new-oq-2)

- Omit hooks, use empty arrays, supply an empty inline map or export a separate tree.
- Use the inline map. Omission and arrays failed compatibility tests. A single extra manifest preserves marketplace, revision and local comparisons. Keep the separate export as a tested fallback.
- To undo, pause consumers, revert through a pull request and verify restoration of the former source.

**OQ-878 · How should tests represent the shipped package?** (17 Dec 2026, session 240, new-oq-1)

- Generate a manifest, filter resources or export the entire committed tree.
- Export HEAD so a missing shipping file fails the test. Remove the manifest only in a disposable legacy control.
- To undo, revert the builder and manifest together to restore the research fixture.

**OQ-879 · How should setup repair the same revision?** (17 Dec 2026, session 240, new-oq-2)

- Overlay the cache or back up and replace the kit store.
- Replace after backup. Git tree checks catch changed bytes and modes at the same commit, while local comparisons retain uncommitted edits.
- To undo, revert the installer and updater changes together.

**OQ-880 · Which unrelated hooks should count as unchanged?** (17 Dec 2026, session 240, new-oq-3)

- Compare totals, absolute display numbers or ordered command and trust records.
- Compare ordered records. Counts hide definition changes and removing hooks can shift display numbers.
- To undo, restore strict numbering if the runtime guarantees stable numbers.

**OQ-881 · Should the turn checker extend the legacy verifier?** (17 Dec 2026, session 241, new-oq-1)

- Share one command or provide separate offline commands.
- Keep separate commands because the required Zeroe hook counts conflict. Reuse identity and sanitised input checks.
- To undo, revert the new checker directory and guide together.

**OQ-882 · What makes the turn evidence complete?** (17 Dec 2026, session 241, new-oq-2)

- Infer completeness from completion or require independent observations from the owning host.
- Require one complete event stream, matching context, diagnostics, reference inventory and expected counts. Notifications alone cannot establish ownership or exclude lost events.
- To undo, replace the wrapper when an authenticated host export supplies these facts.

**OQ-883 · Which handlers can the checker attribute?** (17 Dec 2026, session 241, new-oq-3)

- Infer ambiguous ownership or accept a limited set of handlers.
- Accept only uniquely matched synchronous commands outside plugins with clean results. Run events lack the plugin identity needed for wider attribution.
- To undo, extend support when protocol evidence and tests establish ownership.

**OQ-884 · Where should receipt tests get their data?** (17 Dec 2026, session 242, new-oq-1)

- Read installed data or use synthetic Git stores with confined discovery.
- Use synthetic stores to reproduce failures without exposing private installation state.
- To undo, revise the fixtures against the tagged implementation when the format changes.

**OQ-885 · Which generated receipts can the comparison exclude?** (17 Dec 2026, session 242, new-oq-2)

- Reject all extra files, ignore a filename or validate each receipt.
- Exclude only a size-limited, untracked root receipt after checking its exact five fields, configured URL and ref, empty sparse paths and full Git HEAD. This avoids false repairs while preserving integrity checks.
- To undo, revert the exception through a pull request to reject all extra files again.

**OQ-887 · Which copy of Codex may coordinator tools select automatically?** (17 Dec 2026, session 243, new-oq-1)

- Try the terminal search path for all launches, allow it for selected callers or require Orca’s copy.
- Require Orca’s copy. Setup probes cannot establish the account, permissions and sandbox behaviour that restarts, control checks, trial merges, handoffs and reviews rely on. Keep explicit installer and check runner inputs unchanged.
- To allow another copy, verify its account and sandbox separately in the shared resolver and repeat the live checks for that release before enabling launches.

**OQ-888 · When can legacy routing rely on saved proof?** (17 Dec 2026, session 243, new-oq-2)

- Trust the saved flag alone, run Codex on each read or compare the saved identity.
- Match the executable path and exact version to the selected Orca copy and its numeric release folder. This rejects stale evidence without running Codex during discovery.
- To undo, revert the comparison and its fixtures together. The old flag cannot establish trust in a terminal copy.

**OQ-889 · What can the hook warning say about Orca?** (17 Dec 2026, session 244, new-oq-1)

- Describe configured events or assume the script delivered a status message.
- Describe the events. Settings show when Claude Code is configured to call the script but cannot confirm a computed destination or successful delivery.
- To undo, restore the generic warning in place of the event description.

**OQ-890 · Should input helpers split the Orca review?** (17 Dec 2026, session 244, new-oq-2)

- Label the helpers separately or group them with the expected Orca script.
- Keep scanning the helpers but omit their separate labels alongside that script. Separate labels split one review into two on this Mac.
- To undo, remove the helper exception in `app_name`.

**OQ-891 · How can Codex run read-only reviews?** (18 Dec 2026, session 245, new-oq-1)

- Use native subagents, the review adapter or no automatic reviews.
- Use the adapter. Native subagents inherit full access. A short trial caught the intended issue and left the checkout unchanged.
- To undo, return Codex to reviews on request in the worker rules.

**OQ-892 · How should the builder select reviewers?** (18 Dec 2026, session 245, new-oq-2)

- Add path rules or use the existing size helper.
- Use the helper and the design reviewer’s screen list so file selection rules stay in one place.
- To undo, change the reviewer selection step in the worker rules.

**OQ-893 · Where should the review switch live?** (18 Dec 2026, session 245, new-oq-3)

- Create a separate store or reuse run settings.
- Keep `settings.worker_reviews` in the existing run state to avoid a second store. Support `init --reviews`, the `reviews` command and the `loop.workerReviews` profile default. Include the setting in each worker spec.
- To undo, remove the command and spec line and always run applicable reviews.

**OQ-894 · How often should the coordinator return a finding?** (18 Dec 2026, session 245, new-oq-4)

- Return it until fixed or return it once.
- Return it once. Decide and log any recurrence under step c to avoid an endless loop. Reviews cannot authorise a merge.
- To undo, revise “Once per finding” in the coordinator’s rare cases, step d.1.

**OQ-895 · How should contested findings and unrun reviews be handled?** (18 Dec 2026, session 245, new-oq-5)

- Return them to the builder or accept them with a record.
- Accept a reasoned contest or an honest `not run` as the task allows. Record it in the round log and owner’s summary.
- To undo, change “Accepted” in rare cases, step d.1.

**OQ-896 · Which size helper flags apply?** (18 Dec 2026, session 245, new-oq-6)

- Use the same flags everywhere or select them by worker and repository.
- Use `--codex` for Codex workers to retain security review. Add `--kit` only when the plugin manifest on `origin/main` names `zeroe-agentic`.
- To undo, change step 2 of the review instructions in the worker rules.

**OQ-897 · Where should the long suites finish?** (18 Dec 2026, session 245, new-oq-7)

- Complete the coordinate and guard suites locally or leave full runs to CI.
- The coordinator stopped the partial local runs because CI covered both suites for this change.
- To repeat the full verification locally, run both test scripts to completion.

**OQ-898 · Which changes qualify for a review skip?** (18 Dec 2026, session 245, new-oq-8)

- Accept any wording change or require size `docs` without `--codex`.
- Require `docs` using the coordinator’s check. QA found conflicting rules and wording in skills or rules can change behaviour.
- To undo, broaden the skip in both the worker rules and rare cases, step d.1.

**OQ-899 · Where should the draft hold be enforced?** (18 Dec 2026, session 245, new-oq-9)

- Rely on written instructions alone or enforce them in Home too.
- Make `home-merge` require `isDraft` to be exactly `false`. This makes the hold testable as requested and covers missing data.
- To undo, remove the Home check and its test together.

**OQ-900 · How should the copy scan handle three intentional copies?** (18 Dec 2026, session 245, new-oq-10)

- Undo the edits or mark the copies.
- Add `jscpd:ignore` markers with reasons. The scan flagged required identical wording and the core rules already use this convention.
- To undo, remove the markers.

**OQ-901 · Should CI skip whole jobs or just guard scripts?** (18 Dec 2026, session 246, new-oq-1)

- Skip the matrix jobs or keep them running while omitting the scripts.
- Keep the jobs so validation, script counts and the live read still run. Successful jobs satisfy the existing final check.
- To undo, revert the workflow change.

**OQ-902 · Which files trigger guard tests?** (18 Dec 2026, session 246, new-oq-2)

- Include the workflow itself or limit the list to files the tests depend on.
- Use the ten inputs the tests read. These are the guard, adapter, both tests, workspace and profile helpers, hook configuration, core rules hook, session register and pre-push hook. Workflow-only changes still run map validation.
- To undo, edit `guard_inputs` in the workflow.

**OQ-903 · How can CI preserve the live read when guard tests are skipped?** (18 Dec 2026, session 246, new-oq-3)

- Isolate the case in the test or repeat the read in the workflow.
- Have the final guard shard run the same case with the same credentials only on a skip. The test cannot run that case alone and was outside scope.
- To undo, revert the workflow step and restore unconditional guard tests.

**OQ-904 · What should CI do when it cannot identify changes?** (18 Dec 2026, session 246, new-oq-4)

- Skip on uncertainty or run both tests.
- Run both to avoid missing a relevant change on a missing commit, unexpected checkout or event, or failed diff. Count both paths of a rename.
- To undo, revert the workflow’s change detection.

**OQ-905 · When should the description edits land relative to PR #27?** (18 Dec 2026, session 247, new-oq-1)

- Commit immediately and resolve conflicts later or draft first and wait.
- Draft first, then rebase and commit after PR #27 merged. The task required this order because the newer review wording touched the same files.
- No reversal is needed for the completed sequencing step.

**OQ-906 · Did the wording-only review skip still apply?** (18 Dec 2026, session 247, new-oq-2)

- Follow the original skip or apply decision 122 after it merged.
- Run QA, reuse and security reviews. The manifests gave size `rules`, so the coordinator’s check would reject a skip. See V-56.
- No reversal is needed for the reviews. Their edits affected wording only.

**OQ-907 · How much should the plugin descriptions include?** (18 Dec 2026, session 247, new-oq-3)

- Retain a third sentence or match the two GitHub About sentences.
- Match About to meet the two-sentence limit. Keep reviews, setup and release details in the README.
- To undo, revert the three description lines.

**OQ-908 · Which wording should survive the overlap with PR #27?** (18 Dec 2026, session 247, new-oq-4)

- Keep the earlier stage rows or use the new project bot wording.
- Use the new rows because they cover the same review steps. Retain the principle from PR #27 with “project bot” for consistency.
- To undo, revert the README edits from session 247.

**OQ-910 · How should an ordinary task request high effort?** (18 Dec 2026, session 248, new-oq-1)

- Bypass Usage checks or pass the project choice as the reason for high effort.
- Pass the reason so every task uses the same validator and rules list.
- To undo, remove the reason. Usage will again refuse high effort for ordinary tasks.

**OQ-911 · Which settings should Home trust during recovery?** (18 Dec 2026, session 248, new-oq-2)

- Trust the saved request or compare it with the actual Orca launch.
- Verify the model and effort before recording them because settings can change while a start is pending. Older pending launches used the account default.
- To undo, remove the comparison and trust the request.

**OQ-912 · How should Home recover a registered worker missing its effort?** (18 Dec 2026, session 248, new-oq-3)

- Change the shared State writer or keep the launch intent until Home saves the effort and reason.
- Keep the intent so recovery stays within Home. Allow `home-record` to finish only the same verified dispatch.
- Remove this recovery step when State can save effort during registration.

**OQ-913 · How can reviewers tell which tests ran?** (18 Dec 2026, session 249, new-oq-1)

- Use job conclusions or check the reviewed commit’s job logs for exact script markers.
- Use markers because a successful job can skip tests. A mixed group ran if any mapped script ran. The live read alone does not count as a guard test. Leave unclear results unknown.
- Replace the log reader when the workflow publishes results for each script.

**OQ-914 · Who follows up when a worker reports a draft?** (18 Dec 2026, session 250, new-oq-1)

- Have the watcher nudge the worker or leave follow-up to the coordinator.
- Keep the watcher silent for reported or settled dispatches. Coordinator step d already returns drafts to the same worker, so a second message could duplicate work.
- To transfer responsibility to the watcher, remove the referral to step d.

**OQ-915 · How much of the documentation skill should change?** (18 Dec 2026, session 251, new-oq-1)

- Edit the instructions alone or include the renderer and tests.
- The coordinator approved all three because the renderer produces the change record.
- To restore the previous output, revert the renderer and tests together.

**OQ-916 · What should an empty or unreadable Reviews section show?** (18 Dec 2026, session 251, new-oq-2)

- Reuse older review lines or show `not recorded`.
- Show `not recorded` to avoid attributing stale results to a new review. Extract only the four known roles, verdicts and rounds from the pull request.
- To allow older lines for an empty section, change the fallback in `review_record` and its empty-section test.

**OQ-917 · Should a pipe in a review bullet split columns?** (18 Dec 2026, session 251, new-oq-3)

- Split the bullet like a table row or keep the verdict before the pipe.
- Keep the verdict so finding text cannot replace it. Read table rows by cell, accept commits in parentheses and ignore fenced examples.
- To restore the draft behaviour, revert the parser changes and their three regression checks.

**OQ-918 · How should the timed trial set worker effort?** (18 Dec 2026, trial for sessions 248–251)

- Use Home with the account default or start the workers directly at high effort.
- The project manager chose direct starts at high because Usage named no Codex model and Home could not guarantee the trial’s effort level.
- To undo, resume Home starts. KIT-704 tracks the case with no selected model.

## Decided by the owner

**OQ-886 · Which workers may proceed while the completed-turn check remains unproved?** (17 Dec 2026, reconciliation through session 242)

- Options were Claude workers, Codex workers or waiting.
- The owner allowed Codex workers for this reconciliation, KIT-667 (other Codex callers) and KIT-677 (Orca hook wording) so these tasks can proceed while KIT-674 remains open.
- To undo, pause Codex starts again.

**OQ-909 · Who could merge the workflow change in PR #29?** (18 Dec 2026, session 246)

- The owner could merge it personally or ask the project manager to merge it.
- The owner approved the workflow change by asking the project manager to merge PR #29. This approval applied only to that pull request.
- To undo the change, submit a workflow revert for owner approval.

## Resolved (carried for the resolution trail)

- **Hands-on merges (task label)** — RESOLVED (session 225, merged 16 Dec 2026). Decision 120 and core rule 8 cover work without a coordinator run. Merged as PR #3, merge commit ad54040.
- **KIT-209 · Try both setup skills** — RESOLVED (session 226, merged 16 Dec 2026). Tested `adopt-repo` and `new-project` in disposable repositories. Creation and first pushes remain untested. Merged as PR #2, merge commit 1ca37e3.
- **KIT-657 · Correct the setup problems** — RESOLVED (session 227, merged 16 Dec 2026). Fixed KIT-661 and KIT-662. Also clarified expected output and linked the full run command from both skills for KIT-663. Merged as PR #4, merge commit be97aed.
- **KIT-661 · Adoption plan (session 226, new-1)** — RESOLVED (session 227, merged 16 Dec 2026). The plan now counts the README append and shows direct-push conflicts before approval. See BUG-40. Merged as PR #4, merge commit be97aed.
- **KIT-662 · Starter checks (session 226, new-2)** — RESOLVED (session 227, merged 16 Dec 2026). Formatted the Ledger example and corrected the starter guide’s account of Vitest and Playwright. See BUG-41. Merged as PR #4, merge commit be97aed.
- **KIT-658 · Align merge guidance** — RESOLVED (session 229, merged 16 Dec 2026). Scoped the starter, house conventions, reverts and maps to decision 120. See KIT-660 for the remaining Ledger wording. Merged as PR #6, merge commit 80bc6b8.
- **KIT-665 · Explain Codex refresh and hook review** — RESOLVED (session 230, merged 16 Dec 2026). The [upgrade guide](docs/2026-12-13-kit-upgrade-procedure.md#when-codex-refreshes-the-kit-by-itself) explains why following `main` can trigger another review at startup and when to switch to `prod`. Merged as PR #8, merge commit 1a29295.
- **KIT-666 · Start Mac setup with one message** — RESOLVED (session 231, merged 16 Dec 2026). The expanded task includes the session 228 preview issue. Version checks now continue with Orca closed. See BUG-42 through BUG-47 for the fixes and KIT-668 for the real trial. Merged as PR #9, merge commit 55b54f7.
- **KIT-670 · Create a project bot** — RESOLVED (session 232, merged 16 Dec 2026). Decision 121 and the learning skill cover one requested bot and owner-reviewed changes to private `SOUL.md` and `MEMORY.md` files. Merged as PR #13, merge commit a87605d.
- **KIT-671 · Run the loop from Home chat** — RESOLVED (session 233, merged 16 Dec 2026). Home reuses the round for linked starts, reports, checks, eligible merges into `main` and cleanup. Merged as PR #14, merge commit 4b14e7b.
- **KIT-673 · Set up Orca on request** — RESOLVED (session 234, merged 16 Dec 2026). Setup previews and verifies the exact approved change without asking twice. Sign-ins, permissions and trust stay with the owner. Merged as PR #12, merge commit 867dca1.
- **KIT-672 · Move setup and guidance to project bots** — RESOLVED (session 236, merged 16 Dec 2026). Setup, new projects and adoption use one verified Home. Legacy commands leave existing bots alone. Merged as PR #15, merge commit d334d5b.
- **KIT-676 · Explain skipped bot checks during an update** — RESOLVED (session 236, merged 16 Dec 2026 UTC). PR #15, merge commit d334d5b, removed the bot check and its warning. Checked on `main` at 05d42b8 on 17 Dec. The [updater](skills/setup-mac/2026-12-15-update-kit.py) contains no “bots were not checked” message and says bots and trust stay unchanged.
- **KIT-679 · Investigate Stop failures offline** — RESOLVED (session 238, merged 17 Dec 2026). PR #17, merge commit 872fa33, tested the handler independently. KIT-684 tracks attribution and recovery.
- **KIT-680 · Prove package discovery offline** — RESOLVED (session 239, merged 17 Dec 2026). PR #19, merge commit 07f93fa, tested two variants in disposable homes. KIT-685 tracks the trials on both Macs.
- **KIT-681 · Package the Codex skills and check upgrades** — RESOLVED (session 240, merged 17 Dec 2026). PR #21, merge commit 232607a, added the manifest and tested setup, repair and rollback offline. KIT-674 remains open.
- **KIT-682 · Check turn evidence offline** — RESOLVED (session 241, merged 17 Dec 2026). PR #20, merge commit bc9c3c7, added the checker and synthetic tests. The owning host still needs to supply evidence.
- **KIT-683 · Validate marketplace receipts** — RESOLVED (session 242, merged 17 Dec 2026). PR #22, merge commit 05d42b8, corrected false repair and rollback in offline Git tests. See BUG-49.
- **KIT-667 · Check other Codex callers** (session 231, new-1) — RESOLVED (session 243, merged 17 Dec 2026). PR #25, merge commit cd2a9e0, kept Orca’s copy as the only automatic choice. When it is missing or unsafe, the tools stop with instructions to install Codex in Orca and repeat the control checks. See BUG-50.
- **KIT-677 · Describe Orca’s own hooks in plain language** — RESOLVED (session 244, merged 17 Dec 2026). PR #23, merge commit a093ce0, grouped the hooks on this Mac and explained when Claude Code calls Orca. The warning asks the owner to check what the script sends and where before approving it.
- **KIT-688 · Have building agents run their own reviews** — RESOLVED (session 245, merged 18 Dec 2026). PR #27, merge commit 4789c20, implemented decision 122 for Claude Code and Codex. Workers report independent reviews before marking a draft ready.
- **KIT-689 · Run guard tests only when needed** — RESOLVED (session 246, merged 18 Dec 2026). PR #29, merge commit 693e96d, made guard and adapter tests conditional while keeping the live read on every run. See OQ-909.
- **KIT-690 · Describe the current kit** — RESOLVED (session 247, merged 18 Dec 2026). PR #30, merge commit 71ac294, aligned the README and plugin descriptions with the one-bot-per-project model and documented the review flow in the README.
- **KIT-687 · Pass the project’s effort level to Codex workers started from Home** — RESOLVED (session 248, merged 18 Dec 2026). PR #32, merge commit a206fcb, added effort selection and launch verification when Usage picks a model. See KIT-704 for the remaining default.
- **KIT-699 · Report skipped guard tests accurately** (session 246, new-1) — RESOLVED (session 249, merged 18 Dec 2026). PR #35, merge commit f841b0a, distinguishes skipped guard and adapter scripts from executed scripts and unknown results.
- **KIT-698 · Count drafts as unfinished** (session 245, new-8) — RESOLVED (session 250, merged 18 Dec 2026). PR #33, merge commit 16eaef3, requires a ready pull request and `worker_done` for the watcher to count work as complete.
- **KIT-692 · Read the full review record** (session 245, new-2) — RESOLVED (session 251, merged 18 Dec 2026). PR #34, merge commit 91c3529, reads `## Reviews` first and uses older sources only if the section is absent.
