# PRD: <<PROJECT OR FEATURE NAME>>

Status: Draft. Mark it Ready only when the `prd-ready-check` skill says READY: change this line to exactly `Status: Ready`, with nothing after it.

App Store: no. Change it to `App Store: yes` when this work ships in an app submitted to Apple's App Store. Then section 8 is required.

## 1. Problem and user
One or two sentences: who has the problem, and what the problem is.

## 2. Features and acceptance criteria
One list of features. Under each, acceptance criteria written as checks a test could run (given, when, then).
Each criterion starts with its ID, `AC-<n>:`, numbered through the whole PRD (`AC-1:`, `AC-2:`, and on, not restarting under each feature). The end-to-end test for a criterion is named after its ID (`tests/e2e/AC-3.spec.ts`).

## 3. Scope in and out
What is in this piece of work, and what is explicitly out.

## 4. Repo, stack and affected areas
The repo, the stack, and the folders, tables or services this work touches.

## 5. Client-specific facts
Systems, data and limits that apply. Link the files in the project's client facts home (`docs/client/` in the repo; the discovery skill writes it and knowledge-extraction keeps it filled), or write them here. No secrets and no customer records.

## 6. Dependencies
Other work or people this depends on, and who owns each.

## 7. Open questions
Anything unanswered. Mark each as "changes what gets built" or "does not".

## 8. App Store readiness
Required when the line at the top says `App Store: yes`, or the PRD names an iOS target or an App Store submission. Delete this section otherwise.

No one can promise Apple will never reject an app: the review is Apple's and its rules change. This section lists every written rule that applies, as numbered checks, and says how each is proven. The project's first task, the App Store research task, reads Apple's current pages again, adds the checks this app needs, marks those that do not apply as "not applicable" with the reason, and lists what the owner must provide. The release checklist walks every check before each submission.

Each check gives: the guideline's number, the date it was read, what must be true, and how it is proven (a test, a screenshot, a file, or a person check). Keep the numbers: a dropped check keeps its line, marked "not applicable" with the reason.

Starter list, read on 12 Dec 2026 from the App Store Review Guidelines (page dated 16 Oct 2026), the privacy manifest and required-reason API pages, and the Human Interface Guidelines' Privacy page. The research task re-reads each and updates the dates.

| Check | Guideline | Read on | What must be true | How it is proven |
|---|---|---|---|---|
| AS1 | 5.1.1(ii), 5.1.1(iv); HIG Privacy | 12 Dec 2026 | Each permission prompt (camera, location, photos, contacts, notifications, tracking and the rest) is asked only when the feature that needs it is used, carries a purpose string that says clearly why, and has a denied state: the app keeps working and offers another way where it can (for example, typing an address when location is refused). Paid features never depend on granting access. | A test or screenshot per prompt of the denied state; the purpose strings listed |
| AS2 | 4.8 | 12 Dec 2026 | If a third-party or social login (Google, Facebook and the like) sets up the user's main account, an equivalent login is also offered that collects only name and email, lets the user hide their email, and does not track for advertising without consent. Sign in with Apple meets this. | A screenshot of the sign-in screen with both options; not applicable if the app has no third-party login |
| AS3 | 5.1.1(v) | 12 Dec 2026 | If the app lets people create an account, it lets them delete it from inside the app. An app without significant account features works without a login. | A test that deletes an account from the app; a screenshot of the path to it |
| AS4 | 5.1.1(i) | 12 Dec 2026 | A privacy policy is linked in App Store Connect and inside the app, easy to find, and says what data is collected and how, its uses, third-party sharing, retention and deletion, and how to withdraw consent or ask for deletion. | The in-app link on a screenshot; the policy URL from the owner |
| AS5 | Privacy manifest files; 5.1.2 | 12 Dec 2026 | The app, and each third-party SDK that needs one, ships a `PrivacyInfo.xcprivacy` that declares tracking (`NSPrivacyTracking`, with `NSPrivacyTrackingDomains` when true), the data types collected, and the required-reason APIs used. The App Store Connect privacy answers match it. | The manifest file in the repo; Xcode's privacy report matching the App Store Connect answers |
| AS6 | Describing use of required reason API | 12 Dec 2026 | Every required-reason API the app or an SDK uses (categories today: user defaults, file timestamp, system boot time, disk space, active keyboards) is declared in `NSPrivacyAccessedAPITypes` with an approved reason that matches what the app does. Since 1 May 2024 App Store Connect refuses an upload without them. | A search of the code and SDKs for the APIs, matched line by line to the manifest; a clean upload |
| AS7 | 3.1.1, 2.1(b) | 12 Dec 2026 | Digital goods and unlocked features (subscriptions, premium content, a full version) are sold only through in-app purchase, never by a licence key, QR code or outside payment; purchases that can be restored have a restore button; every purchase works in review. | A sandbox purchase and restore test; not applicable if nothing digital is sold |
| AS8 | 2.1(a), 2.2, 2.3 | 12 Dec 2026 | No placeholder text, empty pages, test data, "beta" or "demo" wording, or broken links in the build or its store listing; screenshots show the app in use. | A search of the build's strings for placeholder words; the listing checked against the build |
| AS9 | 2.1(a) | 12 Dec 2026 | The app launches without crashing on a real device on the current iOS, and the main flows run without obvious faults; a login app gives App Review a demo account and a live back end. | A launch and main-flow test on a device; the crash report from TestFlight empty |
| AS10 | 4.2 | 12 Dec 2026 | The app is more than a wrapped website: it has its own features, content and interface. | The PRD's features, and a person check before the first submission |

What the owner must provide (the research task completes this list): the privacy policy URL, the support URL, the age rating answers, the App Store Connect privacy answers, a demo account for App Review if the app has a login, and the listing's text and screenshots.

## 9. Quality targets
Zeroe's defaults (G3), checked by `prd-ready-check` item 9. Change a value for this project only with the reason in the last column.

| Target | Value | How it is checked | Changed because |
|---|---|---|---|
| Accessibility | WCAG 2.2 AA | An automated accessibility check on each screen, plus a keyboard-only walk of the main flows | default |
| Speed | The largest content shown within 2.5 seconds on a mid-range phone | A mobile performance run against the local build | default |
| Browsers | The last two versions of Chrome, Safari, Edge and Firefox | The main flows run in each | default |
| Widths | Phone and desktop: 375 px and 1280 px wide | A screenshot of each screen at both widths | default |

A target that does not apply (for example, no screens at all) stays in the table, marked "not applicable" with the reason.

## 10. Security and data
Decision 25, checked by `prd-ready-check` item 12. Answer each line; "none" is an answer. Workers build to these answers and the control map's rules through the `secure-build` skill.

| Question | Answer |
|---|---|
| What data the product holds, and how sensitive each kind is (personal, financial, health, none) | <<ANSWER>> |
| Where it lives (service, region) | <<ANSWER>> |
| Who can see and change what (roles) | <<ANSWER>> |
| How people sign in | <<ANSWER>> |
| Where each secret lives (never its value) | <<ANSWER>> |
| How long data is kept, and how it is deleted | <<ANSWER>> |
| What goes to third parties, and which | <<ANSWER>> |
| What is logged (never personal data) | <<ANSWER>> |
| The client's own rules that apply (`docs/client/rules.md`) | <<ANSWER>> |
