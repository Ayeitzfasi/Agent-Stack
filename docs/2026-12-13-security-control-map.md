# Security control map: SOC 2 and ISO 27001

This is the one list of security rules an agent follows when it builds or reviews software. Each rule names the parts of SOC 2 and ISO/IEC 27001:2022 it supports. Later steps read this file: the `secure-build` skill, the PRD's "Security and data" section, and the security reviewer's checklist. They copy from here, so the rules at build time and at review time stay the same.

## What the two standards are

- **SOC 2** is a report an independent auditor writes about a company. The auditor checks the company's controls against the AICPA's **Trust Services Criteria** (the AICPA is the American body for accountants). The criteria come from 2017. In 2022 the AICPA revised the "points of focus", the examples under each criterion, and left the criteria themselves as they were. Every SOC 2 covers **Security**, the common criteria numbered `CC`. A company can add Availability (`A`), Confidentiality (`C`), Processing Integrity (`PI`) and Privacy (`P`). A Type 1 report looks at one day. A Type 2 report looks at a period, often 6 to 12 months.
- **ISO/IEC 27001:2022** is an international standard for running an information security management system: the policies, risk process and reviews a company keeps up. A certification body audits it. Its **Annex A** lists 93 controls in four groups: organisational (5.x), people (6.x), physical (7.x) and technological (8.x). This map writes them as `A.8.24` and so on.

A **control** is a thing a company does on purpose to keep a risk small, for example "every change is reviewed before it goes live". Both standards judge controls **over time**, not one piece of code. An auditor wants proof that a control worked every time during the period. That proof is called **evidence**.

### What the loop can cover, and what needs a person

- **The loop can cover** the engineering controls: how code is written, reviewed, tested, merged and released, and the evidence those steps leave behind (pull requests, reviews, checks, merge commits).
- **A person at Zeroe must own** the company side: the security policy, a named owner, risk assessment, staff screening and training, supplier reviews, physical security, incident duties to clients and regulators, and the audit itself. No agent can do these.

The owner decides whether to start an audit or pay for a service. See [project follow-ups](../KIT_OPEN_ITEMS.md#later).

## How to read each section

- **Rules**: one line each. A reviewer can hold a diff against each one and say pass or fail.
- **SOC 2**: the criterion number and the start of the criterion's own text. The criteria have no official short titles, so the text stands in for one.
- **ISO 27001**: the Annex A control number and its title.
- **Today**: where the loop already does it, by file, hook, workflow or skill.
- **Limits** cover the boundaries that still apply. The queue holds outstanding work.

Every reference was checked against the sources at the end. A reference that could not be checked is marked `(unverified)`. A client's own rules sit on top of this map (the security reviewer's item 6).

---

## 1. Secrets

A **secret** is anything that grants access: a password, an API key, a token, a private key or a connection string with a password in it.

**Rules**
- No secret, key or token in any file in the repo, tests and docs included; the code reads it from the environment.
- Only `.env.example` is committed, with names and made-up values; `.env` and `.env.*` stay in `.gitignore`.
- No secret in a log line, an error message, a test fixture or a pull request description.
- A production secret lives only in the `production` environment limited to `prod`, never in repository secrets or a workflow file (decision 37).
- A development secret lives only in `~/.zeroe-agentic/secrets/<repo>/` on the Mac; a file in the repo names it and says where it lives, never its value.
- A worker that finds a secret in the repo stops and reports it; it does not copy, move or use it.

**SOC 2**
- CC6.1: "The entity implements logical access security software, infrastructure, and architectures over protected information assets to protect them from security events…"
- CC6.7: "The entity restricts the transmission, movement, and removal of information to authorized internal and external users and processes…"

**ISO 27001**
- A.5.17 Authentication Information
- A.8.12 Data Leakage Prevention
- A.8.4 Access to Source Code

**Today**
- The share scan (`skills/coordinate/2026-12-12-share-scan.py`) runs in CI (`.github/workflows/2026-12-06-checks.yml`) on every pull request into `main` or `prod` and refuses an added line shaped like a secret.
- `CLAUDE.md`'s safety rules: "Never store a secret in this repo"; the core-rules hook repeats it at every session start.
- house-conventions: never commit secrets or `.env` files; never log tokens or keys.
- The starter template: `.gitignore` ignores `.env`; `.env.example`; `scripts/setup.sh` links `.env` from the Mac's secrets folder and stops on a missing one; `docs/2026-12-12-secrets.md` lists names only; the workflow names secrets as `secrets.NAME` and keeps production values in the `production` environment.
- The security reviewer's item 1 checks the requested diff for secrets.

**Limits**
- The scanner reads one line at a time. Short, split or unprefixed secrets may escape detection. Its bundled word list contains only test values.

## 2. Access and least privilege

**Least privilege** means each person, agent or program gets only the access its job needs, and no more.

**Rules**
- Every new route, function or query checks who is calling and what they may see, before it reads or changes data.
- A role or permission is denied by default; the code grants it on purpose, never by leaving a check out.
- A workflow asks for the narrowest `permissions:` it needs, `contents: read` unless it must write.
- A workflow pins each third-party action to a full commit hash.
- Workers stop at open pull requests. The coordinator runs merge-check before merging. Only the owner releases to production.
- An agent never signs in to a real account; test accounts come from `scripts/seed/`.

**SOC 2**
- CC6.1: "The entity implements logical access security software, infrastructure, and architectures over protected information assets…"
- CC6.2: "Prior to issuing system credentials and granting system access, the entity registers and authorizes new internal and external users…"
- CC6.3: "The entity authorizes, modifies, or removes access to data, software, functions, and other protected information assets based on roles, responsibilities, or the system design and changes, giving consideration to the concepts of least privilege and segregation of duties…"

**ISO 27001**
- A.5.15 Access Control
- A.5.18 Access Rights
- A.8.2 Privileged Access Rights
- A.8.3 Information Access Restriction
- A.8.5 Secure Authentication
- A.5.3 Segregation of Duties

**Today**
- Claude Code and Codex share written rules. The plugin no longer registers the hard-rules guard (decision 115).
- The pre-push hook (`hooks/pre-push`) refuses `prod`.
- `CLAUDE.md`'s worker rules: no installs, no machine settings, no sign-ins, nothing outside the repo.
- The kit's CI workflow and the template's workflow set `permissions: contents: read` and pin `actions/checkout` to a commit hash.
- Decision 37: production deploy secrets only in a `production` environment limited to `prod`.
- The security reviewer's item 2 checks access on every new route, function or query.

**Limits**
- Pre-push is local. The owner manages host protections, access reviews and removals.

## 3. Input handling

**Input** is anything that comes from outside the code: a form, a URL, a file, a webhook, another system's reply.

**Rules**
- Every input from a user or an outside system is checked for type, length and allowed values before it is used.
- Queries are parameterised (`?` or `$1`); SQL is never built by joining strings with input.
- No input reaches a shell command, a file path or `eval` without a fixed allow-list.
- Output shown on a page is escaped by the framework; no raw HTML from input.
- An error shown to a user leaks no stack trace, query or internal path.

**SOC 2**
- CC6.6: "The entity implements logical access security measures to protect against threats from sources outside its system boundaries."
- CC7.1: "To meet its objectives, the entity uses detection and monitoring procedures to identify (1) changes to configurations that result in the introduction of new vulnerabilities, and (2) susceptibilities to newly discovered vulnerabilities."
- PI1.2, only when Processing Integrity is in the report: "The entity implements policies and procedures over system inputs, including controls over completeness and accuracy…"

**ISO 27001**
- A.8.26 Application Security Requirements
- A.8.28 Secure Coding

**Today**
- house-conventions: "Queries are always parameterised… Never build SQL by joining strings with input."
- The security reviewer's item 3 (input validated before a query, command, file path or page) and item 7 (errors do not leak internals).

**Limits**
- Workers use the secure-build skill to apply these rules.

## 4. Encryption in transit and at rest

**In transit** means while data moves over a network. **At rest** means while it is stored on a disk or in a database.

**Rules**
- Every network call to or from the app uses HTTPS or TLS; no plain `http://` address outside `localhost`.
- No code turns off certificate checks.
- Data is stored only in services that encrypt at rest; the PRD's "Security and data" section names the service.
- No hand-written cryptography; use the platform's or a maintained library's.
- Passwords are stored only as a slow salted hash from a maintained library, never as plain text or a fast hash.

**SOC 2**
- CC6.1: "…protected information assets to protect them from security events…"
- CC6.7: "…and protects it during transmission, movement, or removal to meet the entity's objectives."

**ISO 27001**
- A.8.24 Use of Cryptography
- A.5.14 Information Transfer

**Today**
- Nothing in the loop checks for this yet. The default stack's hosting platform serves HTTPS, but no rule or check holds a diff to it.

**Limits**
- Document providers and encryption at rest in the PRD.

## 5. Audit logs that hold no personal data

An **audit log** records who did what and when. **Personal data** is anything that identifies a person: a name, an email address, a phone number, an IP address tied to a user.

**Rules**
- A log line records what happened, when and how many; never a password, token, key, session cookie, personal data, customer record or whole request body.
- A user is named in a log only by an internal ID, never by name, email or phone.
- An action that changes access, money or client data writes a log line with the actor's ID, the action and the time.
- The error tracker strips personal data before it sends.

**SOC 2**
- CC7.2: "The entity monitors system components and the operation of those components for anomalies that are indicative of malicious acts, natural disasters, and errors…"
- C1.1, only when Confidentiality is in the report: "The entity identifies and maintains confidential information to meet the entity's objectives related to confidentiality."

**ISO 27001**
- A.8.15 Logging
- A.8.16 Monitoring Activities
- A.8.11 Data Masking
- A.5.34 Privacy and Protection of PII

**Today**
- house-conventions, "Errors and logging": never log passwords, tokens, keys, session cookies, personal data, customer records or whole request bodies.
- The template's `CLAUDE.md` `Monitoring:` line: the error tracker strips personal data before it sends (Sentry's `sendDefaultPii: false` and a `beforeSend` that drops user, request body and cookies).
- The security reviewer's item 4: personal or client data is not logged.
- The incident runbook (`templates/project/docs/runbooks/incident.md`): no personal data in the write-up.

**Limits**
- Require an audit event for changes to access, money or client data.

## 6. Dependencies

A **dependency** is someone else's code the project uses, such as an npm package or a GitHub Action.

**Rules**
- A new package is needed, maintained and has no known high or critical vulnerability; the pull request says why it is needed.
- Every package's licence is on `licences-allowed.txt`; GPL and AGPL fail.
- Installs come only from the lockfile (`npm ci`), with install scripts off (`--ignore-scripts`).
- Every dependency and action is pinned: an exact version in the lockfile, a full commit hash for an action.
- No package is copied into the repo by hand to dodge these checks.

**SOC 2**
- CC7.1: "…(2) susceptibilities to newly discovered vulnerabilities."
- CC6.8: "The entity implements controls to prevent or detect and act upon the introduction of unauthorized or malicious software…"
- CC9.2: "The entity assesses and manages risks associated with vendors and business partners."

**ISO 27001**
- A.8.8 Management of Technical Vulnerabilities
- A.5.21 Managing Information Security in the ICT Supply Chain
- A.8.7 Protection Against Malware

**Today**
- The template's `scripts/check.sh` runs `npm audit --audit-level=high` and a licence check against `licences-allowed.txt`; CI runs it on every pull request.
- The template's `.github/dependabot.yml`: weekly npm and GitHub Actions update pull requests.
- The template's `scripts/setup.sh` installs with `npm ci --ignore-scripts`.
- The duplicate-code check (`npm run dupcheck`, jscpd pinned) runs in CI and a Stop hook.
- The security reviewer's item 5 checks new or upgraded packages.

**Limits**
- The owner enables Dependabot. People review suppliers.

## 7. Separate development, test and production

**Development** is where code is written, **test** is where it is tried, and **production** is what real users use.

**Rules**
- Work merges into `main`; only a person releases `main` to `prod` (decision 23).
- No development or test code path reads a production secret or writes to a production database.
- Test and seed data are made up; never a client record, never a copy of production data.
- Sample and demo data never touch a remote database.
- An agent tests only on `localhost` or a pull request's preview, with gstack's headless browser and seed accounts.

**SOC 2**
- CC8.1: "The entity authorizes, designs, develops or acquires, configures, documents, tests, approves, and implements changes to infrastructure, data, software, and procedures to meet its objectives."
- CC6.1: "…over protected information assets…"

**ISO 27001**
- A.8.31 Separation of Development, Test and Production Environments
- A.8.33 Test Information

**Today**
- The `main` and `prod` branches in every repo (decision 23); the pre-push hook refuses pushes to `prod`.
- The template's workflow deploys only from `prod`, in the `production` environment (decision 37).
- The template's `scripts/seed/`: made-up data only; development secrets only on the Mac, never production keys.
- house-conventions: sample and demo data never touch a remote database.
- `CLAUDE.md`'s browser rule (decision 101): gstack's headless browser, `localhost` or the preview, seed accounts.
- No hosted preview or staging site for now (decision 102); sites are tested on `localhost`.

**Limits**
- Use localhost. Staging is deferred under decision 102.

## 8. Change management

**Change management** is how a change gets from an idea to production with nobody able to skip a step.

**Rules**
- Direct pushes to `main` are allowed. Prefer pull requests for CI. Never push to `prod`.
- One task, one branch, one pull request; the description says what changed, why and how it was checked.
- Merge only after at least one GitHub check succeeds on the current head and all others succeed or are skipped. Match the full head SHA. In a repo with a coordinator run, merge-check must route the merge to the coordinator. Without a run, hands-on sessions follow core rule 8 and leave merges that change workflows, deploy scripts or release scripts to a person. Only a person merges into `prod`.
- The merge is a merge commit made with `--match-head-commit <full head sha>`, so the green commit is the merged one.
- The owner handles forks, non-main targets and workflow changes flagged by merge-check.
- Only a person releases to production.
- A change is undone through a revert pull request, never by rewriting history.

**SOC 2**
- CC8.1: "The entity authorizes, designs, develops or acquires, configures, documents, tests, approves, and implements changes…"
- CC3.4: "The entity identifies and assesses changes that could significantly impact the system of internal control."

**ISO 27001**
- A.8.32 Change Management
- A.8.25 Secure Development Life Cycle
- A.8.29 Security Testing in Development and Acceptance
- A.8.9 Configuration Management
- A.5.3 Segregation of Duties

**Today**
- `CLAUDE.md`'s safety rules and "Branches and pull requests".
- The pre-push hook protects `prod`. The coordinator follows the merge steps in `/coordinate`.
- CI on every pull request and on every push to `main` (`.github/workflows/2026-12-06-checks.yml`; the template's `2026-12-06-checks-and-release.yml`).
- `skills/coordinate/2026-12-06-merge-check.sh` routes changes to the coordinator or owner. The building agent runs its own reviews before the pull request (the worker rules, "Reviews before the pull request"), and more are available on request. No review authorizes a merge.
- The Ledger: a brief before and a close-out after each task (`docs/briefs/`).
- The `revert-task` skill undoes a merged task through a revert pull request.

**Limits**
- Only a person releases to prod.

## 9. Data retention and deletion

**Retention** is how long data is kept. **Deletion** is removing it for good when that time is up or the person asks.

**Rules**
- Every kind of personal or client data the work stores has a retention period, written in the PRD's "Security and data" section.
- Data past its retention period, or asked to be removed, is deleted by code or a written step, not left for someone to remember.
- Deletion covers copies too: caches, exports, logs and the error tracker.
- No new field holding personal data is added without a line in the PRD saying why it is needed and how long it is kept.

**SOC 2**
- C1.1, Confidentiality: "The entity identifies and maintains confidential information to meet the entity's objectives related to confidentiality."
- C1.2, Confidentiality: "The entity disposes of confidential information to meet the entity's objectives related to confidentiality."
- P4.2, Privacy: "The entity retains personal information consistent with the entity's objectives related to privacy."
- P4.3, Privacy: "The entity securely disposes of personal information to meet the entity's objectives related to privacy."

**ISO 27001**
- A.8.10 Information Deletion
- A.5.33 Protection of Records
- A.5.34 Privacy and Protection of PII

**Today**
- Client facts in `docs/client/` hold no secrets and no customer records (template `CLAUDE.md`).
- The PRD template's App Store section asks for account deletion for App Store apps (AS items).
- Nothing else in the loop sets or checks retention.

**Limits**
- Use the PRD for retention by data type. A person sets periods subject to the client contract.

## 10. Backups

A **backup** is a copy of data kept so it can be brought back after a loss. A backup counts only if it has been restored once to prove it works.

**Rules**
- Every production database has a backup the hosting platform takes, or a written step that takes one.
- A release that changes the schema takes a backup first and checks the file is not empty.
- Every migration has an undo file, and `scripts/check.sh` proves it on an empty database.
- A restore is rehearsed at least once per project before it holds client data.
- A backup holds no secret in plain text and sits only where production data may sit.

**SOC 2**
- A1.2, Availability: "The entity authorizes, designs, develops or acquires, implements, operates, approves, maintains, and monitors environmental protections, software, data back-up processes, and recovery infrastructure to meet its objectives."
- A1.3, Availability: "The entity tests recovery plan procedures supporting system recovery to meet its objectives."

**ISO 27001**
- A.8.13 Information Backup

**Today**
- The template's `docs/release-checklist.md`: back up the production database before a migration and check the file is not empty; undo with the migration's undo file or the backup.
- The template's `scripts/check.sh` applies, undoes and re-applies every migration on an empty database.
- The rollback runbook (`templates/project/docs/runbooks/rollback.md`).
- The backup runbook (`templates/project/docs/runbooks/backup.md`) is the builder: what is backed up (the database, uploaded files, the secrets list by name only), D1's Time Travel plus a daily export kept off Cloudflare, and the restore rehearsal into a throwaway database.
- The template's release checklist: before the merge, a backup less than a day old exists; after the merge, the restore rehearsal for the release, its date and result in the evidence note (`scripts/2026-12-12-release-notes.py --restore`, "not recorded" when missing).

**Limits**
- Keep restore tests isolated and under owner oversight.

## 11. Incident reporting

An **incident** is production broken, wrong or exposed: down, erroring, leaking data or showing wrong data. A **security event** is something that might be an incident, for example a secret found in a repo.

**Rules**
- An agent that sees a possible security event (a leaked secret, client data where it should not be, an unknown access) stops and reports it to its coordinator at once; it does not try to hide or fix it quietly.
- The coordinator puts it on the owner's list the same round.
- Only the owner tells the client.
- If a release caused it, roll back first, then find the cause.
- A short write-up within a day, with no personal data, and a bug for the cause whose fix starts with a failing test.

**SOC 2**
- CC7.3: "The entity evaluates security events to determine whether they could or have resulted in a failure of the entity to meet its objectives (security incidents) and, if so, takes actions to prevent or address such failures."
- CC7.4: "The entity responds to identified security incidents by executing a defined incident response program to understand, contain, remediate, and communicate security incidents, as appropriate."
- CC7.5: "The entity identifies, develops, and implements activities to recover from identified security incidents."
- CC2.3: "The entity communicates with external parties regarding matters affecting the functioning of internal control."

**ISO 27001**
- A.6.8 Information Security Event Reporting
- A.5.24 Information Security Incident Management Planning and Preparation
- A.5.25 Assessment and Decision on Information Security Events
- A.5.26 Response to Information Security Incidents
- A.5.27 Learning From Information Security Incidents
- A.5.28 Collection of Evidence

**Today**
- The template's incident runbook (`docs/runbooks/incident.md`) and rollback runbook (`docs/runbooks/rollback.md`), the bug issue template (`.github/ISSUE_TEMPLATE/bug.md`) and the `Monitoring:` line: from "Template: release, rollback, incidents, monitoring and bugs".
- The worker rules: a worker raises a blocker with an orchestration escalation; the `needs-you` skill puts it on the owner's list.
- The lost or stolen Mac runbook (`docs/2026-12-13-lost-mac-runbook.md`).

**Limits**
- Report events immediately. People own contract and regulatory notifications.

---

## Evidence

An auditor asks for proof that each control worked every time. The loop already leaves this behind for change management, with no extra step:

- **A pull request per change**, with what changed, why and how it was checked.
- **The checked head** and its CI results, with the building agent's own reviews under `## Reviews` and any requested review reports.
- **Checks**: the CI run on the pull request and on `main` after the merge.
- **A merge commit**, made by the coordinator with `--match-head-commit`, which marks the task in history.
- **A person-only release**: only a person merges `main` into `prod`.
- **The Ledger**: a brief before and a close-out after each task.

Per release, the template adds one **evidence note** (decision 25): the pull requests in the release, who reviewed each, which checks passed and who released it. `scripts/2026-12-12-release-notes.py --part evidence` writes it, and the release checklist saves it as `docs/releases/<tag>.md` through a pull request into `main`.

## How the map is used

These readers apply the same rules to requirements, implementation, the building agent's own reviews, requested reviews and CI.

1. **PRD**: the PRD template gets a "Security and data" section, and `prd-ready-check` fails a PRD without it.
2. **Build**: a `secure-build` skill, loaded with house-conventions before any code, carries the rules above.
3. **Review**: the security reviewer, run by the building agent before the pull request or on request, checks the diff against these rules, and each finding names the control it breaks.
4. **Guardrails**: the starter template's workflow runs a secret scan and a dependency check on every pull request.

## Sources

All read on 13 Dec 2026.

- **AICPA, "2017 Trust Services Criteria (With Revised Points of Focus – 2022)"**, landing page: https://www.aicpa-cima.com/resources/download/2017-trust-services-criteria-with-revised-points-of-focus-2022. The PDF needs an AICPA sign-in, so it was not read.
- **The criterion texts quoted above** come from a public reproduction of the 2017 Trust Services Criteria in the open-source project strongdm/comply: https://raw.githubusercontent.com/strongdm/comply/master/example/standards/TSC-2017.yml. Each quoted text is word for word from that file.
- **That the 2022 revision changed the points of focus and not the criteria**: Linford & Company, "Trust Services Criteria", https://linfordco.com/blog/trust-services-critieria-principles-soc-2/ (page updated 22 Oct 2026).
- **ISO/IEC 27001:2022 Annex A titles**: ISMS.online, "ISO 27001:2022 Annex A Controls", https://www.isms.online/iso-27001/annex-a-2022/. It lists all 93 controls, 5.1 to 8.34. ISO's own page (https://www.iso.org/standard/27001) refused the fetch, and ISO sells the standard's text.

How far each source was checked: every SOC 2 text and ISO title in this map matched its source above. The SOC 2 texts were checked against a reproduction, not the AICPA's own PDF, and the ISO titles against a reproduction, not ISO's text. A person with an AICPA sign-in or a bought copy of ISO/IEC 27001:2022 should check them once before an audit.
