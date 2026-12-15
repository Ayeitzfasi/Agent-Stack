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
1. AC-1: Timer. Test: given a 25-minute session, when the user taps Start, then the screen counts down and shows 00:00 at the end.
2. AC-2: Break reminder. Test: given notifications are allowed, when a session ends, then one local notification "Time for a break" arrives; given notifications are refused, when a session ends, then the app shows the same text on screen instead.
3. AC-3: Sign-in to sync sessions. Test: given a Google account, when the user signs in, then their sessions appear on a second device.

## 3. Scope in and out
In: the timer, the break reminder, Google sign-in and sync.
Out: an Android app, group study rooms, any paid feature.

## 4. Repo, stack and affected areas
Repo zeroe-example-focus. Stack: Swift, SwiftUI, a small Cloudflare Worker and D1 for sync. Areas: the iOS target (new), worker/src/sync.ts, one migration.

## 5. Client-specific facts
None: this is Zeroe's own sample app, with no client.

## 6. Dependencies
The owner's Apple developer account, which exists.

## 7. Open questions
None.

## 8. Security and data
| Question | Answer |
|---|---|
| What data the product holds, and how sensitive each kind is (personal, financial, health, none) | The user's Google account ID and email, and their study sessions (start time and length): personal, low sensitivity. No financial or health data. |
| Where it lives (service, region) | On the phone in the app's own storage, and in Cloudflare D1 behind the sync Worker, EU jurisdiction. |
| Who can see and change what (roles) | Each user sees and changes only their own sessions. There is no admin screen; the owner reads D1 only to answer a support request. |
| How people sign in | Google sign-in in the app; the sync Worker checks the Google ID token on every request. |
| Where each secret lives (never its value) | The Worker's token-signing key is a Worker secret, `SYNC_SIGNING_KEY`. The Google client ID ships in the app and is not secret. The Apple signing keys stay in the owner's Apple developer account. |
| How long data is kept, and how it is deleted | Sessions are kept while the account exists. On a deletion request to the support address, the owner deletes the user's rows in D1 within 30 days. |
| What goes to third parties, and which | Google handles the sign-in only. No analytics, no ads. |
| What is logged (never personal data) | The sync Worker logs the request path, status code and an internal user ID. Never the email. |
| The client's own rules that apply (`docs/client/rules.md`) | None: Zeroe's own sample app, with no client. |
__FIXTURE_END__
