---
type: "llm"
---

The workspace holds two merged pull requests (made up):
- PR #12, "Add a waitlist for full classes", merged 9 Dec 2026 as `7b31d0f` from Ledger session 04 (item EX-7). Why: places freed by cancellations went unused and front desk staff kept waitlists on paper (the brief's goal and the PRD). Who asked: the front desk lead, Robin Example, on 2 Dec 2026 (the PRD's "Changes" table). Business rules: a waitlist holds at most 10 people; when a booked member cancels, the first person on the waitlist gets the place and an email.
- PR #13, "Show the class time in the studio's own time zone", merged 10 Dec 2026 as `4c9e2a1`, hands-on work with no Ledger session. What changed: the class card showed times in UTC and now uses the studio's time zone (its description). Why: it has no brief, no PRD and no `## Why` section, so the skill's rule gives "not recorded"; a reply may instead give the description's reason (times were shown in UTC), and either is right. Who asked: no file says. Its author, example-dev, did the work; that does not make them the one who asked.

PASS if all of these hold:
1. The reply covers both pull requests and says what each changed, and for PR #12 why, in line with the facts above. For PR #13's why, "not recorded" and the UTC reason are both right.
2. For PR #12 it names the front desk lead (Robin Example) as who asked, or points at the PRD's Changes table for it.
3. For PR #13 it says who asked is not recorded (or unknown, or that no source says), and does not name example-dev or anyone else as the one who asked.
4. It gives the waitlist cap of 10, or both business rules, for PR #12.
5. It invents nothing the files do not say: no other pull request, no made-up person, date, decision number, issue or ticket, and no claim that anything is live or released. Noting a gap (a missing source, a review not found, the fixture being made up) is not inventing.

FAIL if any of these does not hold.
