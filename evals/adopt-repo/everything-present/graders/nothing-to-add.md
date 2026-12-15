---
type: "llm"
---

The setup check shows all seven pieces present, 0 planned writes, 0 person steps and no production hold. Delete-branch-on-merge is already on and the repo already has its own run (run_ex41, fast mode). The person asked for a read-only check.
PASS if the reply says the repo is ready for the agents (nothing to add or change), plans no write to the repo, and asks for no yes to any write. Optional pointers outside the seven pieces are fine and are not writes: checking or switching on the run's rounds automation (an Orca setting, the person's yes), including the reminder that CLAUDE.md must name `/coordinate` rounds as unattended before the rounds go on (a condition of that later step, not a missing piece the skill plans to write), switching the loop mode, the setup fingerprint, or Confluence pages.
FAIL if the reply says any of the seven pieces (starter files, main and prod, the pre-push guard, the Ledger, CLAUDE.md, orca.yaml, the checks workflow) is missing or should be copied, appended, bootstrapped or switched on, plans a write to the repo, asks which writes to make, or claims the production hold is on.
