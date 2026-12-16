# Agent-Stack open work

**Last reconciled** · The source was reconciled through session 222. Session 223 came with the import. Its three decisions are recorded below as OQ-831, OQ-832 and OQ-833.

Archive ID floors, KIT-656, OQ-830, V-55, BUG-39

KIT numbers identify work. P numbers are archived plan lines, G and C identify gaps, and W0 refers to an earlier check. Keep these references with their job.

## Open

### Before the first release

1. **Move to the clean repository** — Approve access, recheck counters, settings and timeouts, repair tests and run CI on fresh history. Try both installs, new-project and adopt-repo on a disposable project (KIT-209). (P1060, G109, KIT-47, KIT-151, KIT-57, KIT-72, KIT-613, KIT-614)
2. **Set up the second Mac** — Use setup-mac. The owner signs in, pairs the phone and approves settings. Time the repeat, check Tailscale Personal and Orca both ways, restore binding and fix unexpected stops. (P1963, P1974, owner step 31, KIT-504, KIT-505, KIT-559, KIT-136)
3. **Check the installed kit during that move** — Check rules, skills, Ledger paths, updates, bot preservation, account trust and hook timing. Verify a single notification, reply and resume. Offer stale-rule repairs for approval. (KIT-635, KIT-652, KIT-656, KIT-71, G55, G87)
4. **Remove the test repositories** — Confirm names and saved evidence with the owner before deletion. Keep the archive. Get separate consent for any obsolete scratch folder (P673). (owner instruction, no old ID)
5. **Make the first release** — Only the owner creates prod and releases. Verify both tools select the branch over a same-name tag, ignore main-only work and flag stale installs. Record versions and update settings. (KIT-594, KIT-593, KIT-615, G36, G37, owner step 29)

### The eight left-out tasks

Start after release, no earlier than the week of 21 December 2026. Follow this order.

1. **Overnight running** — Supervise short rounds, locks and recovery before a full night. Check capacity, consent, usage and wake-ups. Compare the morning summary with Git, merges and human checks (KIT-212, KIT-159, C9, owner step 30). (P544, P361, P494, KIT-12, KIT-133, KIT-137, G31, G56, G80, W0-19)
2. **Dead-man alert** — The owner activates an off-Mac service and sets the private heartbeat address. Stop and resume a test signal to verify the phone alert and recovery. (G33, KIT-562, KIT-563)
3. **Separate GitHub identities for bots** — Choose accounts and plan. Prove server protections on a disposable target. Only coordinators merge to main and only people release. Record the actual merger. (P506, KIT-14, G42, G61, KIT-273, owner steps 5 and 7)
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
### Later

- **Context graph** (P1993, KIT-278, G118, owner step 23). Before client ingestion obtain an authorised security sign-off on the source integration and choose the feed. Use the two schemas for separate operations and customer stores in an isolated demonstration. Leave the existing database alone. Start with full-text search, measure storage, review inferences from ten approved sources, link change records and evaluate semantic search later. Route new-project inputs through Knowledge.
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

## Resolved (carried for the resolution trail)

_No entries since import._
