# Roadmap

Rule: a phase is finished only when its features work end-to-end on Android, iOS and web, with rules tests passing. New ideas go to "Later" and wait.

## Phase 1: Core learning (start December 2026)
1. Foundation: decisions, data model, security rules + tests. **(Step 1, done)**
2. Flutter app skeleton: login, choose organisation, role-based home screen. **(Step 2, written; to be verified on your machine)**
3. People and sign-in (Step 3):
   - **3a. Class codes for no-login learners, classroom device mode, Cloud Functions foundation. (written)**
   - **3b. Invites (email / phone / invite code), per-organisation sign-in settings, Google and Microsoft sign-in, student-number accounts, remove people/devices. (written)**
   - 3c. Admin screens: enrol learners in courses, link existing parents to learners, suspend/edit people; link an anonymous learner to a real login.
   - Later in this area: Facebook, phone (SMS), SAML/on-premises AD, WhatsApp invite links.
4. Teacher: create courses and lessons (text, PDF, video, link, live meeting link), publish.
5. Learner: my courses, lesson viewer, download for offline, mark complete (works offline).
6. Parent: my children, their courses and progress.
7. Admin/teacher: progress overview per course and per learner.
8. Pilot with the independent school.

## Phase 2: Teaching tools
- Assignments: teacher sets work; learner submits online; teacher marks and comments.
- Quizzes (multiple choice, timed).
- Reports per learner/term (independent schools); investigate SA-SAMS export.
- Notifications (in-app + email; push; WhatsApp Business Platform).
- Microsoft Teams: meeting links for live lessons, then an eFundaSA tab inside Teams.
- Invitations by email via Cloud Functions; audit log.
- eFundaSA content library: Grade 12 content shareable to organisations.

## Phase 3: Business
- Organisation sign-up and subscription in Rand (PayFast or PayGate).
- Course sales to learners (owner earns; platform fee), Udemy-style.
- Custom domains / subdomains per organisation (web).
- Certificates.
- Offline assignment submission with sync.
- Multi-language UI (South African languages).

## Later (only after paying customers use the core)
- Self-hosted video conferencing (BigBlueButton).
- Gamification (points, badges).
- SCORM / xAPI content.
- ISO 27001 certification work.

## Deliberately out
VR, shop/e-commerce, ride-hailing, help-desk, image-sharing, music, job marketplace.
