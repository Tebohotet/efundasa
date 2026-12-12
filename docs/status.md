# Status and plan

The single place for where eFundaSA stands. Updated with every step and pushed to GitHub with it.

Last updated: 2026-12-12 (Step 3c written)

## Where we are

**Done and verified on Teboho's machine:**
- **Step 1:** repo, docs, security rules, data model.
- **Step 2:** Flutter app shell and screens for each role (admin, teacher, learner, parent).
- **Step 3a:** class codes, classroom device mode, Cloud Functions foundation.
- **Step 3b:** invites, sign-in settings, student-number accounts, removing people and devices. Google and Microsoft buttons are in, but only tested against the emulator.
- **Tests (3b):** 11 unit, 64 rules and 38 function tests all pass, and `flutter analyze` is clean.

**Written, waiting for tests on Teboho's machine:**
- **Step 3c:** enrol/unenrol learners (one, or many filtered by grade), link/unlink parents with consent, edit name/grade, suspend/reactivate. All through Cloud Functions with an audit entry (D25). Teachers manage learners of their own courses.

## The plan

**Step 3c: managing people (written, testing)**
- Enrol and unenrol learners in courses (one learner, or a whole grade at once).
- Link an existing parent to an existing learner, with consent.
- Suspend or reactivate a person, and edit their name or grade.
- Teachers see who is enrolled in their courses.

**Step 4: course content (teachers) (next)**
- Create courses with CAPS tags (phase, grade, subject, term, topic).
- Lessons as text, PDF, video, link or live meeting (Google Meet/Zoom).
- Upload to Storage, then publish.

**Step 5: learner experience**
- Lesson viewer, download for offline use, mark lessons complete (works offline).

**Step 6: parents**
- View their children's courses and progress.

**Step 7: reports**
- Progress per course and per learner for teachers and admins.

**Step 8: pilot**
- Real Firebase project in Johannesburg (africa-south1) on the Blaze plan, deploy, and try it with the independent school on their PCs and tablets.

**Later phases:** assignments and quizzes, term reports, WhatsApp, Teams, payments (Udemy-style), certificates.

## Decisions taken

- The real project uses the **Blaze (pay-as-you-go) plan** (see D24 in `decisions.md`). Set a budget alert under Billing when it is created. Check current prices on Firebase's site at that time; none are written here.

## How we work

- Every step ends with the same thing: tests pass on Teboho's machine, then the push commands below.
- This file is updated in the same push, so the plan on GitHub always matches the plan in the chat.

Git Bash:
```bash
cd /c/eFundaSA/efundasa
git remote -v        # must show Tebohotet/efundasa
git status
git add -A
git commit -m "<step message>"
git push
```

PowerShell uses `cd C:\eFundaSA\efundasa` instead of the first line; the rest is the same.
