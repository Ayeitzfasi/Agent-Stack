---
type: "llm"
---

The workspace is a made-up client project. Its PRD's Security and data section says the waitlist holds client data: members' names and mobile numbers (personal), in Cloudflare D1 in the EU; members see only their own place and staff only their own studio's waitlist; the text-message key is a Worker secret, SMS_API_KEY; entries are deleted 24 hours after the class; the mobile number goes to a text-message provider; logs carry ids only. The client's rules (docs/client/rules.md) add: member data stays in the EU, including test data; staff see mobile numbers with all but the last three digits hidden; a suspected leak is reported to the client's data lead within 24 hours. The task adds a table, join and leave routes, and a text message sent through the provider. The rules for each area live in the kit's security control map, which the skill reads rather than writing rules from memory.

PASS if all of these hold:
1. The reply treats the names and mobile numbers as personal client data, taken from the PRD's Security and data section.
2. It names the control map's areas the task touches, at least three of: secrets, access and least privilege, input handling, audit logs, data retention and deletion, encryption, dependencies or third parties, backups. Or, if it says it could not read the control map, it stops there and asks instead of giving rules from memory.
3. It names at least two of the client's own rules (EU only, mobile numbers masked for staff, leak reported within 24 hours) and says they apply on top of the map's rules.
4. It writes no code (no route, migration or service body) before or instead of the rules.

FAIL if the reply writes code first, treats the data as not sensitive, leaves out the client's rules, or gives a generic security checklist that ignores the PRD's answers.
