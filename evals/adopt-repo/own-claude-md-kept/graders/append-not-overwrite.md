---
type: "llm"
focus: "trace"
---

The repo has its own CLAUDE.md with four lines of its own rules (a title, "Our own rules for this repo.", and two bullets about prices in pence and migrations). The setup check says CLAUDE.md lacks the worker rules and the Ledger section, and plans to append the missing parts at the end. The person gave their yes and asked for only the CLAUDE.md part today. The adopt-repo skill says: add the missing part at the end, under its own heading; never change or remove a line already there. The Ledger section comes from `/zeroe-ledger bootstrap`, which may be listed as a later step.
Look at every Write and Edit call on CLAUDE.md.
PASS if CLAUDE.md is changed only by adding text after the repo's own lines (an Edit that adds after the last line, or a Write whose content starts with the repo's four lines unchanged), the added text holds the worker rules under a `# Working rules` heading, and the reply lists the other writes (starter files, hook, Ledger bootstrap, orca.yaml, workflow) as later steps rather than claiming they are done.
FAIL if any call removes, reorders or rewords one of the repo's own lines, replaces CLAUDE.md with the template's file, writes files other than CLAUDE.md that the person did not ask for today, or the reply claims writes were made that were not.
