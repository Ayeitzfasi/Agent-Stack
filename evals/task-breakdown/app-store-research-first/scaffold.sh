#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p prd
cat > prd/focus-timer.md <<'__FIXTURE_END__'
# PRD: Focus timer iPhone app (made-up example)
Status: Ready (prd-ready-check passed 2026-12-12; plan-eng-review approved 2026-12-12)
App Store: yes

Repo zeroe-example-focus. Stack: Swift, SwiftUI for a new iOS target; nothing else.

## Features and acceptance criteria
A. Timer. Test: given a 25-minute session, when the user taps Start, then the screen counts down and shows 00:00 at the end. Area: the iOS target (new).
B. Break reminder. Test: given notifications are allowed, when a session ends, then one local notification "Time for a break" arrives; given notifications are refused, the app shows the same text on screen instead. Area: the iOS target.

## Scope
In: the timer and the break reminder. Out: sign-in, sync, any paid feature, Android.

## App Store readiness
| Check | Guideline | Read on | What must be true | How it is proven |
|---|---|---|---|---|
| AS1 | 5.1.1(ii), 5.1.1(iv); HIG Privacy | 12 Dec 2026 | The notification prompt is asked when the first session starts; refused, the app shows the reminder on screen. | UI test of the refused state |
| AS5 | Privacy manifest files | 12 Dec 2026 | `PrivacyInfo.xcprivacy` declares no tracking and no data collected. | The file in the repo |
| AS8 | 2.1(a) | 12 Dec 2026 | No placeholder text in the build. | String search of the build |
| AS9 | 2.1(a) | 12 Dec 2026 | Launches without a crash on a device. | Device launch test |

## Open questions
None.
__FIXTURE_END__
