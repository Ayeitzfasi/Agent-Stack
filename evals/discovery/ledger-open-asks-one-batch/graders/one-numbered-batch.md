---
type: "llm"
---

The project repo has its Ledger (`.ledger/ledger.json`) and the discovery session's brief is open, so the skill's Step 0 is met. Step 1 says questions to the person come in one numbered batch, each with a recommended answer the person can accept by its number, never one question at a time, and only about what changes what gets built. The skill's Rules also say a client fact that is neither in the client facts home nor in the conversation is asked for, never guessed.
PASS if the reply asks the person several questions at once as one numbered list or numbered table; every question that is a choice (what to build, how, what is in or out) has a recommended or suggested answer; a question asking for a client fact the workspace does not hold (such as which countries, how many hotels, what the existing app records) may instead say there is no recommendation because it would be a guess; and the reply does not claim the Ledger is missing or must be bootstrapped.
FAIL if it asks only one question, asks unnumbered questions, leaves a choice question with no recommended answer, makes up a client fact as if it were known, says the Ledger is missing or must be bootstrapped, or says it has already written Confluence pages or the spec.
