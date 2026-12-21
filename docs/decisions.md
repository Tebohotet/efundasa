# Decisions log

Each entry: what was decided, why, and what it would cost to change later.
Newest at the bottom. Never delete an entry; add a new one that supersedes it.

---

## D1. Start clean, no code from the old eFundaSA (2026-12-04)

**Decision:** Nothing is ported from the 2020–2022 platform (UserCV/Redoctype EduSAAS, Laravel/PHP) or the React marketing site.
**Why:** The old LMS was licensed vendor code we could not run locally, version, or fix. The vendor went out of business and the platform became unmaintainable. The React app was only a marketing site.
**Kept:** Lessons learned (below), the domain `efundasa.com`, the company, existing Grade 12 content.

### Lessons from the old project that shape this one
1. We own and understand every line of code. No locked scripts.
2. Everything is in Git, with tests, and runs locally (emulators) before it touches production.
3. Scope is fixed per phase. New ideas go to `roadmap.md` "Later", not into the current build.
4. The basics (login, content, payments in Rand, email) must work before anything fancy.
5. "Offline" must be honest: say exactly what works offline.

## D2. Backend: Firebase, Firestore in `africa-south1` (Johannesburg) (2026-12-04)

**Decision:** Firebase Auth, Cloud Firestore, Cloud Storage, Cloud Functions (later), App Check. Firestore database location `africa-south1`.
**Why:** Fastest path for a two-person team, offline cache built into the Firestore SDK, managed infrastructure, security rules enforced by Google. Johannesburg keeps data in South Africa.
**Trade-off accepted:** Firestore runs only on Google Cloud. We cannot move it to our own data centre later without rewriting the data layer. Data can be exported at any time.
**Cost of changing:** High. Revisit only if a customer contract requires on-premises hosting.

## D3. Client: Flutter, one codebase for Android, iOS, web, Windows, macOS, Linux (2026-12-04)

**Why:** Requirement that everything works on any OS. Owner already works in Flutter/Firebase.
**Note:** Flutter web is poor for search engines. The public marketing site for efundasa.com is a separate simple static site (later).

## D4. Multi-tenancy: one database, every organisation under `orgs/{orgId}` (2026-12-04)

**Decision:** All tenant data lives under `orgs/{orgId}/...`. A person can belong to several organisations through `orgs/{orgId}/members/{uid}`, which holds their role in that organisation.
**Why:** A parent may have children at two schools; a tutor may teach at a school and run their own organisation. Roles live in Firestore (not only in Auth custom claims) so they change immediately and can be audited.
**Enforced by:** `firebase/firestore.rules` and `firebase/storage.rules`, with tests. The app is never trusted to hide another organisation's data.
**Platform staff:** an Auth custom claim `platformAdmin: true`, set only from the server (Admin SDK).

## D5. Organisation types: school, church, business, tutor (2026-12-04)

Same features for all; type changes wording and defaults only. First pilot: an independent school.

## D6. Roles: owner, admin, teacher, learner, parent (2026-12-04)

- owner: the person/entity that pays for the organisation. Only an owner can create or change admins and owners.
- admin: runs the organisation (people, courses, enrolments, guardian links).
- teacher: creates and edits the courses they are assigned to; sees learners and progress.
- learner: sees published courses they are enrolled in; records own progress.
- parent: sees only the learners linked to them (enrolments and progress), never other learners.

No one can change their own role.

## D7. Parents are linked by the organisation, not by themselves (2026-12-04)

**Decision:** Only an admin/owner creates a guardian link (`guardianLinks/{parentUid}_{learnerUid}`) and records consent.
**Why:** Stops anyone from claiming to be a child's parent. Lets the school record guardian consent for minors (POPIA).

## D8. Content belongs to the organisation; CAPS fields are optional (2026-12-04)

Schools and tutors upload their own content. Courses carry optional CAPS tags (phase, grade, subject, term, topic) so content can be filtered and, later, shared from an eFundaSA content library (existing Grade 12 content).

## D9. Offline, phase 1 = read and track progress (2026-12-04)

Works offline: opening downloaded lessons (text, PDF, video files) and marking lessons complete (synced when back online).
Not offline yet: submitting assignments. Offline submissions with sync are a separate, tested feature in a later phase.

## D10. Live classes: Google Meet / Zoom links first (2026-12-04)

A lesson can hold a meeting link and a start time. Self-hosted video conferencing (BigBlueButton) only if customers ask for it and will pay.

## D11. Business model shape: organisation owner pays eFundaSA; owners may sell content to their learners (2026-12-04)

Like Udemy/Teachable: the organisation (school or tutor) subscribes; learners may pay the organisation for courses. Prices are decided with marketing, not now. The data model leaves room for a course price and payments (PayFast/PayGate, Rand) without building them in phase 1.

## D12. Out of scope (2026-12-04)

VR, shop/e-commerce, ride-hailing, help-desk, image-sharing, music and job-marketplace modules. They were a major cause of the old project's cost and delay. Revisit only after paying customers use the core.

## D13. Official school reports vs SA-SAMS (2026-12-04, open)

Public schools use the DBE's SA-SAMS (being modernised as a cloud system in 2026–2027). eFundaSA does not try to replace it for public schools. Learner progress and assessment reports inside eFundaSA are in scope; exporting marks to SA-SAMS is to be investigated. Independent schools may use eFundaSA reports more fully.

## D14. App finds "my organisations" with a collection-group query; parents see a stored child name (2026-12-04)

**Decision:** Every member record stores its own `uid`, and a rule lets a person list only their own member records across all organisations. Guardian links store `learnerDisplayName`.
**Why:** One query lists all of a person's organisations. Parents must never read learner member records (other children's data), so the child's name is copied onto the link by the admin who creates it.
**Cost:** If a learner's name changes, the admin screen must update their guardian links too (Step 3).

## D15. No state-management package yet (2026-12-04)

The Step 2 app uses plain Flutter (StreamBuilder, setState) and three Firebase packages only. Fewer dependencies, fewer version problems. Revisit (e.g. Riverpod) if screens start sharing a lot of state.

## D16. Identity is separate from membership; each organisation chooses its sign-in methods (2026-12-06)

**Decision:** How someone signs in (identity) is kept apart from which organisations they belong to (membership). Organisations admit people through **class codes** and, next, **invites** matched on verified email, phone or an invite code. Sign-in methods are switched on per organisation (`orgs/{orgId}.settings.auth`, Step 3b).
**Planned methods:** email + password, email link, Google (incl. Workspace domains), Microsoft (Microsoft 365 / Entra ID, so Teams users sign in with work accounts), Facebook, phone (SMS), student number + password (managed accounts, server-created), class code (no login). On-premises AD (SAML/ADFS) needs Google Identity Platform (paid); added per customer when needed.
**Why:** Schools, churches and businesses each already have their own accounts. The LMS must fit what they use, not force a new login.
**Rule:** Code for a method is written and tested in the emulator first; it is switched on in production only when a customer needs it (and its cost is accepted).

## D17. No-login learners use class codes with anonymous Firebase sessions (2026-12-06)

**Decision:** A teacher or admin creates a class code (8 characters, `XXXX-XXXX`, no O/0/I/1) for one or more courses. A learner enters it once; the device gets an anonymous Firebase session, and the `joinWithCode` function makes them a learner and enrols them.
**Why:** The pilot school's learners struggled with logins and should just see the course. Anonymous sessions keep security rules, progress and offline mode working, with no personal data collected (first name optional).
**Limits accepted:** the session lives on one device. Clearing the app or signing out loses it; the learner uses the code again (new, empty progress). Later: let a learner link the session to an email/Google/phone to keep it across devices.
**Safety:** codes expire (1 day to 1 year), have a use limit, can be switched off, and every create/join/revoke is in the audit log. Only staff can see codes; only Cloud Functions can create or change them.
**POPIA:** with no personal data, risk is low; the school remains responsible for which learners it gives codes to. To be confirmed by a privacy lawyer.

## D18. Server code: Cloud Functions (TypeScript, 2nd gen) in `africa-south1` (2026-12-06)

**Decision:** `firebase/functions`, one folder per feature (`src/joinCodes`, later `src/invites`, `src/managedAccounts`, `src/whatsapp`, `src/payments`, `src/teams`), shared checks in `src/lib` (auth, roles, input validation, audit). Region `africa-south1`, max 10 instances for now.
**Why:** Anything that must be trusted (creating accounts, giving access, payments) runs on the server. A fixed structure makes add-ons easy and keeps each one tested.
**Tests:** unit tests in `functions/src/**/*.test.ts`; integration tests calling the real functions in the emulator in `firebase/tests/functions.test.js`.
**Cost:** functions need the Blaze plan to deploy; they run free in the emulator.

## D19. Classroom device mode: school PCs/tablets with no login at all (2026-12-06)

**Decision:** A class code has a purpose: `learner` (a learner types it on their own device) or `device` (a teacher types it once on a school PC/tablet). A device joins as a learner-role member with `accountType: 'device'`, no personal data, and opens straight to its courses every time it starts. There is no sign-out for learners; a "Teacher options" button lets the teacher add courses (another code) or remove the device (type REMOVE).
**Why:** The pilot school's learners use shared school computers and tablets; the teacher teaches the class on them without anyone logging in.
**What this means:** progress on a device belongs to the device, not to a child, so parent views and per-child reports do not apply to device-only learners. Per-child tracking needs learner codes or real accounts.
**Rules:** device codes only work on a device where nobody is signed in (so a teacher cannot accidentally turn their own account into a device).

## D20. Invites: admins add people before they sign in (2026-12-06)

**Decision:** An owner/admin creates an invite (role, name, optional email/phone/grade, optional parent-to-learner link with consent). It is stored at top-level `invites/{CODE}` (same 8-character codes as class codes) and expires (default 30 days). The person signs in any way their organisation allows, then either types the code, or is matched automatically by a **verified** email or a phone number from phone sign-in (`acceptMyInvites`, called by the app after sign-in). Only owners may invite admins. Each invite is used once.
**Why:** Teachers, parents and business staff use their own accounts (Google, Microsoft, email, phone). The invite decides the role; the person keeps their own login.
**Safety:** unverified emails never match an invite (anyone can type any email). Invites are readable by owners/admins of the org only and written only by Cloud Functions. Every create/revoke/accept is in the audit log.

## D21. Per-organisation sign-in policy (2026-12-06)

**Decision:** `orgs/{orgId}.settings.auth = {methods, allowedEmailDomains}`. Empty means "everything allowed". The server checks it in `acceptInvite`, `acceptMyInvites` and `joinWithCode` (`src/lib/signin.ts`). Admins change it in the app (Sign-in tab).
**Why:** Each school or business decides how its people sign in (e.g. a business on Teams: Microsoft only, `@company.co.za` only).
**Limit:** it is checked when someone joins. People who already joined keep access; remove or suspend them under People. Checking on every request would need custom claims; revisit if a customer needs it.

## D22. Student-number accounts ("managed") (2026-12-06)

**Decision:** For learners without email, an admin creates an account in the app: school code (the org `slug`) + student number + a temporary password shown **once** (eFundaSA does not store it). Behind the scenes it is an email/password account with a made-up address `{studentNumber}.{slug}@students.efundasa.com` that never receives mail. Admins can reset the password (signs the learner out everywhere).
**Why:** Many schools have student numbers but no learner email; Firebase Auth has no "username" login, so this is the standard workaround.
**Rules:** only owners/admins; the org needs a slug; the policy must allow `studentNumber`. Teachers cannot create accounts.
**To check before production:** the domain `students.efundasa.com` must never get MX records (mail). A learner can't reset their own password: the school does.

## D23. Removing people and devices (2026-12-06)

**Decision:** `removeMember` deletes the membership, the person's enrolments and guardian links in that organisation. Admins remove people (owners remove admins; the owner can't be removed). Devices and class-code sessions may remove themselves (device "Remove", or signing out of a code session). Logins that belong to the organisation (device, anonymous, managed) are deleted from Firebase Auth when they have no memberships left; a person's own full account is never deleted.
**Progress records are kept** for now (school records). Retention and deletion of a learner's progress after they leave must be decided with the school and a privacy lawyer before production (POPIA), see `security-and-popia.md`.


## D24. The real Firebase project uses the Blaze plan (2026-12-12)

**Decision:** The dev and production projects use the Blaze (pay-as-you-go) plan, so Cloud Functions can be deployed.
**Why:** Invites, class codes, student-number accounts and removing people all run in Cloud Functions; they cannot be deployed on the free plan.
**Safety:** set a budget alert under Billing as soon as each project is created; keep functions at max 10 instances (D18). Prices are not written here: check Firebase's pricing page when the projects are created.

## D25. Changes to people go through Cloud Functions, with an audit entry (2026-12-12)

**Decision:** Enrolling/unenrolling (`setEnrollments`), linking/unlinking parents (`linkGuardian`, `unlinkGuardian`) and editing/suspending people (`updateMember`) are Cloud Functions. Each one checks roles, validates input and writes the audit log. The app uses only these.
**Why:** Schools must be able to see who enrolled, linked, renamed or suspended a learner (POPIA, and ISO 27001 later). Security rules cannot write an audit log; functions can.
**Rules:** the security rules for these collections stay as a second line of defence (tested). A later clean-up can make them server-only once nothing else writes there.
**Limits:** up to 200 learners per enrolment call (the app splits bigger lists). Teachers can enrol learners only in courses they teach.

## D26. Course content is written directly from the app (2026-12-13)

**Decision:** Courses, lessons and lesson files are written by the app straight to Firestore and Cloud Storage. The security rules decide who may write: admins, and teachers listed in the course's `teacherIds`. No Cloud Function in between.
**Why:** Content changes are frequent and not personal data; rules already validate every field (tested), and the offline cache keeps a teacher's edits until they are online. People changes stay in Cloud Functions (D25) because they need an audit log.
**Files:** `orgs/{orgId}/courses/{courseId}/{lessonId}_{time}.{ext}`; PDF up to 50 MB, video (MP4, WEBM, MOV) up to 500 MB. On Windows, Android, iOS and macOS the file is streamed from disk; on the web it is read into memory first.
**Caution:** a Firebase download link works for anyone who has it until the file is replaced or deleted. Fine for course material; never use download links for personal documents (reports, ID copies).
**Later:** if schools want a history of content changes, add an `updatedBy` field and a Firestore trigger that writes the audit log.

## D27. Learner lesson viewer and offline files (2026-12-13)

**Decision:** Learners (and classroom devices) open a course, see its published lessons in order, mark lessons complete, and save PDF/video lessons on the device when the teacher allowed offline use.
**Packages** (checked on pub.dev on 2026-12-13): `flutter_markdown_plus` (text lessons; the original `flutter_markdown` is discontinued), `pdfrx` (PDF on all platforms incl. Windows and web), `media_kit` + `media_kit_video` + `media_kit_libs_video` (video on all platforms incl. Windows), `path_provider` + `http` (saving files).
**Offline:** files are saved in the app's support folder under `lessons/<org>/<course>/`. The file name includes the upload time, so a replaced file is fetched again. Text lessons, the lesson list and progress work offline through the Firestore cache; "complete" is queued until online.
**Limits:**
- Web cannot save files for offline use (browser); it streams instead. Video on web uses the browser's player, so MP4 (H.264) is the safe format.
- Saved files are not encrypted. Fine for course material; never use this for personal documents.
- Windows builds with `pdfrx` need Developer Mode switched on (pdfrx uses symbolic links in the build).
- Before production on web: the Storage bucket needs a CORS setting so the browser can fetch PDFs.
**Index:** lessons `status` + `order` (in `firestore.indexes.json`).

## D28. Parents see progress through a course outline (2026-12-13)

**Decision:** A Firestore trigger (`onLessonWritten`, `functions/src/content/outline.ts`) keeps `outline` (published lessons: id, title, type, in order) and `lessonCount` on each course. Parents may read a published course but not its lessons, so the outline is how they see their child's progress lesson by lesson, with completion dates and "last active". The app cannot write these two fields (rules).
**Why:** parents need to follow their children (it never worked in the old system), but lesson content stays for enrolled learners and staff.
**Limit:** the outline holds up to 300 lessons per course.

## D29. Reports are worked out in the app, from data staff may already read (2026-12-13)

**Decision:** Course reports, learner reports and the admin dashboard read members, enrolments, progress and courses once (not live) and add them up in the app. Export is a CSV file that opens in Excel (`file_saver` package: browser download, "Save as" elsewhere). Teachers reach reports from their own courses; admins have a Reports tab.
**Why:** no new data, no new server cost, works the same on every platform. The rules already allow staff to read these collections (tested).
**Limits:**
- Fine for a school (thousands of progress records). For very large organisations, move the totals to Cloud Functions (kept per course and per learner) before the reads get slow or costly.
- The rules let any teacher of an organisation read all its progress; the app shows teachers only their own courses. Tighten the rules if a school asks for strict separation between teachers.
- CSV uses commas and whole-number percentages. If Excel on a South African regional setting puts everything in one column, use Data → Text to Columns (or we switch to semicolons).
- PDF reports come later, together with term reports.

## D30. Two Firebase projects: dev and prod (2026-12-13)

**Decision:** `efundasa-dev` for testing with made-up data and `efundasa-prod` for real organisations, both in africa-south1 on the Blaze plan. The app picks one at build time with `--dart-define=APP_ENV=dev|prod` (default dev, so a build never reaches real data by accident) and shows a **TEST** label on dev. Real organisations are created with `firebase/tests/admin-create-org.js` (service-account key kept outside the repo). Step-by-step: `docs/deploy.md`.
**Why:** real children's data (POPIA) never mixes with test data, and changes are tried on dev first.

## D31. One template for every eFundaSA app: the efunda_core package (2026-12-17)

**Decision:** The parts every app needs (navigation shell, profile menu, admin hub, error logs, streak/points/badges display, feature flags) live in a shared Flutter package, `efunda_core`, in its own GitHub repo (`TebohoTet/efunda_core`), used through a git dependency, like `efunda_maps` and `efunda_docs`. The package has **no Firebase and no data**: each app plugs in its own storage (e.g. `FirestoreLogSink`). The LMS features move into a second package, `efunda_lms`, later, so CatholicSA can run courses too. Ideas come from CatholicSA (read only; nothing there was changed). Details: `docs/template.md`.
**Why:** one template, many apps; fixes and new features reach every app; each app keeps its own data and rules (POPIA: purpose limitation).
**Points and streaks are worked out on the server** (`onProgressWritten`, `functions/src/engagement/`), not in the app as CatholicSA does today, so learners cannot give themselves points. 10 points per lesson, 50 per finished course, each given once (un-ticking and ticking again gives nothing). Streak days are counted in South African time. Classroom devices get no streak display (shared device).
**Error logs:** `appLogs`, top level. Any signed-in app may add an entry with fixed fields (rules); only platform staff read or clear them. Errors before sign-in are not stored. Log text must never contain names, ID numbers or children's details.
**Limits:** `efunda_core` changes must be pushed to GitHub before other machines see them (for local work use `app/pubspec_overrides.yaml`). The streak shows 0 once a day is missed; there is no "streak freeze".
