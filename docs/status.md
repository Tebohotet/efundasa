# Status and plan

The single place for where eFundaSA stands. Updated with every step and pushed to GitHub with it.

Last updated: 2026-12-13 (Step 8 prepared)

## Where we are

**Done and verified on Teboho's machine:**
- **Step 1:** repo, docs, security rules, data model.
- **Step 2:** Flutter app shell and screens for each role (admin, teacher, learner, parent).
- **Step 3a:** class codes, classroom device mode, Cloud Functions foundation.
- **Step 3b:** invites, sign-in settings, student-number accounts, removing people and devices. Google and Microsoft buttons are in, but only tested against the emulator.
- **Step 3c:** enrol/unenrol learners (one, or many filtered by grade), link/unlink parents with consent, edit name/grade, suspend/reactivate. All through Cloud Functions with an audit entry (D25). Teachers manage learners of their own courses.
- **Step 4:** teachers and admins create courses with CAPS tags (grade, phase, term, subject, topic) and teachers; add, edit, reorder, publish and delete lessons (text, PDF, video, link, live class); upload files with a progress bar; publish, unpublish or archive a course (D26). Uses file_picker 13.
- **Step 5:** learners and classroom devices open a course, view text, PDF and video lessons, mark complete (offline too) and save files for offline use (D27). Brand logo, colours and app icons from the old site.
- **Step 6:** parents see each linked child's courses with "x of y lessons completed", last activity, and a lesson-by-lesson page with completion dates (D28). Course outline kept by a Cloud Function trigger.
- **Step 7:** reports. Course report (every learner: progress, last active, filter inactive 7+ days, sort), learner report (all courses), admin Reports tab (learners, active this week, courses, devices, one line per course), CSV export for Excel (D29). Uses file_saver 0.4.
- **Tests:** 11 unit, 81 rules (73 Firestore + 8 Storage) and 48 function tests all pass, and `flutter analyze` is clean (2026-12-13).

**Prepared, waiting for Teboho (Firebase console and deploy):**
- **Step 8:** two projects (dev, prod) in africa-south1 on Blaze (D30); app switches with `APP_ENV`; organisation setup script; web hosting; Windows and Android builds; pilot checklist. Follow `docs/deploy.md`.

## The plan

**Step 3c: managing people (done)**
- Enrol and unenrol learners in courses (one learner, or a whole grade at once).
- Link an existing parent to an existing learner, with consent.
- Suspend or reactivate a person, and edit their name or grade.
- Teachers see who is enrolled in their courses.

**Step 4: course content (teachers) (done)**
- Create courses with CAPS tags (phase, grade, subject, term, topic).
- Lessons as text, PDF, video, link or live meeting (Google Meet/Zoom).
- Upload to Storage, then publish.

**Step 5: learner experience (done)**
- Lesson viewer, download for offline use, mark lessons complete (works offline).

**Step 6: parents (done)**
- View their children's courses and progress.

**Step 7: reports (done)**
- Progress per course and per learner for teachers and admins.

**Step 8: pilot (prepared: follow docs/deploy.md)**
- Real Firebase project in Johannesburg (africa-south1) on the Blaze plan, deploy, and try it with the independent school on their PCs and tablets.

**Later phases** (everything the old system had, see `old-system-features.md`):
- Course structure and tools: sections/modules, categories, clone, learner notes, free tags.
- Communication: announcements, course updates, discussions, messages, bulk email, WhatsApp, push.
- Assessments: assignments, quizzes, gradings, term reports.
- Achievements: badges and certificates.
- Content import: SCORM packages.
- Payments (Udemy-style): pricing, sales, invoices, payouts.
- Organisation branding and public page; self sign-up and subscription plans.
- Teams integration for businesses.

## Waiting on

- How long to keep a learner's progress after they leave (POPIA): waiting for the school and a lawyer.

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
