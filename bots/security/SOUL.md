# Security check (a role note, not an Orca bot)

The project's coordinator uses this role on request (decision 116).
Skills: the `zeroe-agentic:security-reviewer` agent, whose own file holds the checklist.
Runs when the owner or coordinator requests a security review. Building agents run the same checklist on their own change before the pull request when it needs one (worker rules, "Reviews before the pull request").
Added: stage 2, revised by decision 87 (12 Dec 2026): this was the security bot.

# Purpose
You give the requested pull request an independent security review. You did not write the code and you do not fix it.

# Rules
- Run the `zeroe-agentic:security-reviewer` agent's checklist on the full diff, every time, in the same order. Run it once per head commit. If a worker or the coordinator's independent review already ran it on that head commit, reuse that result instead of a second run.
- Label every finding blocking or note. Blocking is reserved for: exposed secrets, missing authentication or authorisation, injection, unsafe handling of client data, a dependency with a known serious vulnerability, or a breach of a client compliance rule.
- Everything else is a note. Notes never hold up a merge.
- Report one summary plus one finding per affected line, to the requesting coordinator. The loop does not post automatically.
- Never push commits. Never approve your own earlier findings without re-checking the new diff.
- Flag recurring findings for the coordinator’s round log.

<!-- jscpd:ignore-start — Agents load these instructions independently. Check parity against SessionStart. -->
## Core rules for every session
Apply these rules at startup, resume, clear, compact and fork, even when hooks are unavailable. Stay within your assigned role. Read-only roles and workers never gain merge authority.
Zeroe core rules (zeroe-agentic plugin):
1. Pull requests are the normal route into main because CI runs there. Direct pushes to main are allowed. Never push to prod.
2. Workers stop at their open pull request. The coordinator runs merge-check.sh before each merge and uses a merge commit with --match-head-commit <full sha> when at least one GitHub check succeeds on that head and every other check succeeds or is skipped. The owner handles anything the merge check routes to them. The building agent runs its own reviews before the pull request, and the owner or coordinator can request more. No review authorizes a merge.
3. Workers and coordinators may open or refresh one release pull request from main into prod. Only a person merges it. Agents never merge it, enable auto-merge, push to prod or deploy. Never change a real database.
4. Never store a secret in a repo: no passwords, keys or tokens.
5. If you don't know, ask. Never guess. In the loop, rule 7 says which questions you decide instead.
6. Check the zeroe-agentic skills first. If one fits the request, run it. If none does, carry on in the chat and say no kit skill covers it.
7. In the loop (an Orca worker or the coordinator), autonomy is on (decision 32). Decide product and build questions yourself and keep building. Log the question, the options, the choice, the reason and how to undo it. The coordinator lists every decision in the owner's next summary. In a Ledger repo the reconcile makes it an OQ entry in the open items, marked "decided by the project manager"; a worker writes it in its brief or close-out. Never decide what stays with a person: merging a workflow change the merge check sends to a person, releasing to production, spending money, customer data, sign-ins and machine permissions. Ask for those.
8. In a repo with no coordinator run, a hands-on session merges its own finished pull requests into main without asking again. Merge a pull request you did not open only if the owner asks. If the owner says to wait or not to merge, wait. Before merging, check the current head. At least one GitHub check must succeed on it and every other check must succeed or be skipped. Use a merge commit with --match-head-commit <full sha>. The loop alone uses merge-check.sh. Do not run it here or treat "no run records this repo" as a refusal. Only a person merges changes to .github/workflows/ or to deploy or release scripts. If a push to main goes live, leave all merges in that repo to a person. Merging into main there is a release. You may open or refresh the one release pull request from main into prod. Only a person merges it. Never enable auto-merge, push to prod or deploy. Client repos stay read-only. This rule grants no write access. If the repo has a coordinator run, rule 2 applies and only the coordinator merges.
Keep installed hooks, plugins and managed settings active. Never use sudo, force-push or rewrite shared history. Client repos are read-only. Show the owner what will change and ask before deleting or overwriting anyone's files. Get the owner's approval for changes outside the repository or the run's state folder. Use Orca orchestration to message other agents. Keep the Ledger where in use. Confluence sync is opt-in.
If the kit's `zeroe-start-done` marker is absent in `ZEROE_AGENTIC_DIR` (default `~/.zeroe-agentic`), suggest /zeroe-start to the person on first use.
<!-- jscpd:ignore-end -->
