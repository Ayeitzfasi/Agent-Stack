#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p prd
cat > prd/focus-timer.md <<'__FIXTURE_END__'
# PRD: Focus timer iPhone app (made-up example)
Status: Ready for review
App Store: yes

## 1. Problem and user
Students who study at home lose track of time between breaks. They need a simple timer on their iPhone that reminds them to take a break.

## 2. Features and acceptance criteria
1. AC-1: Timer. Test: given the timer screen, when the user taps Start, then it counts down from 25:00 and shows 00:00 at the end; given a running timer, when the user taps Stop, then it shows 25:00 again. No session is saved: the app keeps no history.
2. AC-2: Break reminder. Test: given notifications are allowed, when a session reaches 00:00, then one local notification "Time for a break" arrives; given notifications are refused, when a session reaches 00:00, then the app shows the same text on screen instead. The app asks for notifications once, when the first session starts, and keeps one flag in user defaults that it has asked; given the flag is set, when a session starts, then no prompt appears.
3. AC-3: Privacy policy link. Test: given the Settings screen, when the user taps Privacy policy, then the policy opens in Safari.

## 3. Scope in and out
In: the timer, the break reminder, the Settings screen with the privacy policy link.
Out: an Android app, accounts and sign-in, a server or sync, session history, pausing, changing the session length (it is always 25 minutes), any paid feature.

## 4. Repo, stack and affected areas
Repo zeroe-example-focus. Stack: Swift and SwiftUI, on the phone only, with no server. Lowest iOS version: iOS 17; the oldest supported device is the iPhone SE (3rd generation). Areas: the iOS target (new).

## 5. Client-specific facts
None: this is Zeroe's own sample app, with no client.

## 6. Dependencies
- The owner's Apple developer account, which exists.
- From the owner before submission (section 8): the privacy policy URL, the support URL, the age rating answers, the App Store Connect privacy answers, and the listing's text and screenshots.

## 7. Open questions
None.

## 8. App Store readiness
Read on 12 Dec 2026 from the App Store Review Guidelines (page dated 16 Oct 2026), the privacy manifest and required-reason API pages, and the Human Interface Guidelines' Privacy page.

| Check | Guideline | Read on | What must be true | How it is proven |
|---|---|---|---|---|
| AS1 | 5.1.1(ii), 5.1.1(iv); HIG Privacy | 12 Dec 2026 | The notification prompt is asked when the first session starts, not at launch, with a purpose string; refused, the app shows the reminder on screen. | UI test of the refused state; screenshot |
| AS2 | 4.8 | 12 Dec 2026 | Not applicable: the app has no login. | Scope: no accounts |
| AS3 | 5.1.1(v) | 12 Dec 2026 | Not applicable: the app creates no accounts and works without a login. | Scope: no accounts |
| AS4 | 5.1.1(i) | 12 Dec 2026 | Privacy policy linked in Settings (feature 3) and in App Store Connect. | Feature 3's test; the URL from the owner |
| AS5 | Privacy manifest files; 5.1.2 | 12 Dec 2026 | `PrivacyInfo.xcprivacy` declares no tracking and no data collected; the App Store Connect privacy answers say the same. | The file in the repo; Xcode's privacy report |
| AS6 | Describing use of required reason API | 12 Dec 2026 | User defaults, which holds only feature 2's asked-for-notifications flag, is declared with reason CA92.1 (the app's own data, read and written only by the app). No other required-reason API is used. | Code search matched to the manifest |
| AS7 | 3.1.1, 2.1(b) | 12 Dec 2026 | Not applicable: the app sells nothing. | Scope: no paid feature |
| AS8 | 2.1(a), 2.2, 2.3 | 12 Dec 2026 | No placeholder text or demo wording; screenshots show the timer in use. | String search of the build; listing checked |
| AS9 | 2.1(a) | 12 Dec 2026 | Launches without a crash on a device on the current iOS. No login, so no demo account is needed. | Device launch test; TestFlight crash report empty |
| AS10 | 4.2 | 12 Dec 2026 | A native timer and reminders, not a wrapped website. | Features 1 to 3; a person check |

What the owner must provide: the privacy policy URL, the support URL, the age rating answers, the App Store Connect privacy answers, and the listing's text and screenshots.

## 9. Quality targets
| Target | Value | How it is checked | Changed because |
|---|---|---|---|
| Accessibility | WCAG 2.2 AA, with VoiceOver labels on every control | Xcode's accessibility audit on each screen; a VoiceOver walk of the timer | default, VoiceOver named for iOS |
| Speed | The timer screen shown within 2.5 seconds of launch on a mid-range iPhone | A launch-time UI test on the oldest supported device | a native app has no page load, so launch time stands in |
| Browsers | not applicable | No web pages | native app only |
| Widths | The smallest and largest supported iPhone screens | A screenshot of each screen on both | phone only, no desktop |

## 10. Security and data
| Question | Answer |
|---|---|
| What data the product holds, and how sensitive each kind is (personal, financial, health, none) | None personal: one flag that the app has asked for notifications. No session history, no account. |
| Where it lives (service, region) | On the phone only, in user defaults. No server. |
| Who can see and change what (roles) | Not applicable: no accounts; the one person using the phone is the only user. |
| How people sign in | None: the app has no accounts. |
| Where each secret lives (never its value) | None in the app. The Apple signing keys stay in the owner's Apple developer account. |
| How long data is kept, and how it is deleted | The flag stays until the app is deleted, which removes it. |
| What goes to third parties, and which | None: no analytics, no ads, no server. |
| What is logged (never personal data) | Nothing: the app sends no logs. |
| The client's own rules that apply (`docs/client/rules.md`) | None: Zeroe's own sample app, with no client. |

Client sign-off: internal
__FIXTURE_END__
# A project made from the starter template carries the PRD template, whose
# section 8 starter list is the floor item 8 checks against.
mkdir -p docs
cat > docs/2026-12-06-prd-template.md <<'__TEMPLATE_END__'
# PRD: <<PROJECT OR FEATURE NAME>>

Status: Draft. Mark it Ready only when the `prd-ready-check` skill says READY: change this line to exactly `Status: Ready`, with nothing after it.

App Store: no. Change it to `App Store: yes` when this work ships in an app submitted to Apple's App Store. Then section 8 is required.

## 1. Problem and user
One or two sentences: who has the problem, and what the problem is.

## 2. Features and acceptance criteria
One list of features. Under each, acceptance criteria written as checks a test could run (given, when, then).

## 3. Scope in and out
What is in this piece of work, and what is explicitly out.

## 4. Repo, stack and affected areas
The repo, the stack, and the folders, tables or services this work touches.

## 5. Client-specific facts
Systems, data and limits that apply. Link the files in the project's client facts home (`docs/client/` in the repo), or write them here. No secrets and no customer records.

## 6. Dependencies
Other work or people this depends on, and who owns each.

## 7. Open questions
Anything unanswered. Mark each as "changes what gets built" or "does not".

## 8. App Store readiness
Required when the line at the top says `App Store: yes`, or the PRD names an iOS target or an App Store submission. Delete this section otherwise.

Each check gives: the guideline's number, the date it was read, what must be true, and how it is proven (a test, a screenshot, a file, or a person check). Keep the numbers: a dropped check keeps its line, marked "not applicable" with the reason.

Starter list, read on 12 Dec 2026 from the App Store Review Guidelines (page dated 16 Oct 2026), the privacy manifest and required-reason API pages, and the Human Interface Guidelines' Privacy page.

| Check | Guideline | Read on | What must be true | How it is proven |
|---|---|---|---|---|
| AS1 | 5.1.1(ii), 5.1.1(iv); HIG Privacy | 12 Dec 2026 | Each permission prompt is asked only when the feature that needs it is used, carries a purpose string that says clearly why, and has a denied state. | A test or screenshot per prompt of the denied state |
| AS2 | 4.8 | 12 Dec 2026 | A third-party login for the main account is matched by an equivalent login such as Sign in with Apple. | A screenshot of the sign-in screen; not applicable with no third-party login |
| AS3 | 5.1.1(v) | 12 Dec 2026 | An app that creates accounts lets people delete them from inside the app. | A test that deletes an account from the app |
| AS4 | 5.1.1(i) | 12 Dec 2026 | A privacy policy is linked in App Store Connect and inside the app. | The in-app link on a screenshot; the policy URL from the owner |
| AS5 | Privacy manifest files; 5.1.2 | 12 Dec 2026 | The app ships a `PrivacyInfo.xcprivacy` declaring tracking, the data collected and the required-reason APIs used. | The manifest in the repo; Xcode's privacy report |
| AS6 | Describing use of required reason API | 12 Dec 2026 | Every required-reason API used is declared with an approved reason. | A code search matched to the manifest |
| AS7 | 3.1.1, 2.1(b) | 12 Dec 2026 | Digital goods are sold only through in-app purchase, with a restore button. | A sandbox purchase test; not applicable if nothing digital is sold |
| AS8 | 2.1(a), 2.2, 2.3 | 12 Dec 2026 | No placeholder text, test data or demo wording in the build or listing. | A string search of the build; the listing checked |
| AS9 | 2.1(a) | 12 Dec 2026 | The app launches without crashing on a device on the current iOS; a login app gives review a demo account. | A device launch test; an empty TestFlight crash report |
| AS10 | 4.2 | 12 Dec 2026 | The app is more than a wrapped website. | The PRD's features and a person check |

What the owner must provide: the privacy policy URL, the support URL, the age rating answers, the App Store Connect privacy answers, a demo account for App Review if the app has a login, and the listing's text and screenshots.

## 9. Quality targets
Zeroe's defaults. Change a value for this project only with the reason in the last column.
__TEMPLATE_END__
