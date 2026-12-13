# eFundaSA

A plug-and-play learning platform for South African schools, churches, businesses and tutors.
Many organisations share one deployment. Each organisation keeps its own content, people and progress apart from every other organisation.

Owner: Teboho Teisi

**Where we are and what's next:** [docs/status.md](docs/status.md)

## Repository layout

```
efundasa/
  README.md                 this file
  docs/
    decisions.md            every architecture decision, with the reason (read this first)
    data-model.md           Firestore collections, fields and who may read/write them
    roadmap.md              what is in each phase, and what is deliberately left out
    security-and-popia.md   security rules of thumb and POPIA notes
  firebase/
    firebase.json           Firebase config (rules, indexes, emulators)
    .firebaserc             project aliases (dev / prod)
    firestore.rules         Firestore security rules (the real security boundary)
    firestore.indexes.json  composite indexes
    storage.rules           Cloud Storage security rules
    functions/              Cloud Functions (TypeScript): server code that must be trusted
    tests/                  rules tests, functions tests, demo data (all run against the emulators)
  app/                      Flutter app (see app/README.md)
```

## Step 1 status: foundation

- [x] Decisions recorded (`docs/decisions.md`)
- [x] Data model (`docs/data-model.md`)
- [x] Firestore and Storage security rules
- [x] Rules tests (45/45 passing on 2026-12-04; 54 after Step 2 changes)
- [ ] Firebase projects created (you do this, see below)

## Step 2 status: app skeleton
- [x] Flutter code: login, organisation picker, home per role (`app/`)
- [x] Demo data for the emulators (`firebase/tests/seed-emulator.js`)
- [x] Verified on your machine

## One-time setup on your machine

You need: Node.js 20+, Java 17+ (for the emulators), Flutter (stable), Git.

```powershell
npm install -g firebase-tools
firebase login
```

### Create the two Firebase projects (in the Firebase console)

1. `efundasa-dev` and `efundasa-prod` (if the IDs are taken, Firebase adds a suffix; update `firebase/.firebaserc`).
2. In each: Build > Firestore Database > Create database > **Production mode** > location **`africa-south1` (Johannesburg)**.
   The location can never be changed after this, so double-check it.
3. Build > Authentication > enable **Email/Password**.
4. Build > Storage > Get started, same region if offered.
5. Upgrade both to the **Blaze** plan (needed later for Cloud Functions). Set a **budget alert** under Billing straight away.

### Run the tests locally

```powershell
cd firebase\functions
npm install            # once
npm test               # unit tests for server code

cd ..\tests
npm install            # once
npm test               # security rules (Firestore + Storage emulators)
npm run test:functions # Cloud Functions called like the app calls them
```

Every test must pass before anything is deployed.

### Deploy rules (dev first, always)

```powershell
cd firebase
firebase deploy --only firestore:rules,firestore:indexes,storage --project dev
```

The first Storage deploy asks permission for Storage rules to read Firestore (cross-service rules). Say yes: the Storage rules use it to check membership and enrolment.

## Rules for this repo

- Never commit secrets: service-account JSON, `.env`, keystores, `key.properties`. `.gitignore` blocks the common ones; still check `git status` before every commit.
- Security changes need a test first.
- Every decision that is hard to undo goes into `docs/decisions.md`.

## Step 3a status: class codes (no-login learners)
- [x] Cloud Functions project (`firebase/functions`): createJoinCode, revokeJoinCode, joinWithCode
- [x] Rules + tests for class codes; 16 function tests, 6 unit tests
- [x] App: "I have a class code", class-code panel for teachers/admins
- [x] Verified on your machine

## Step 3b status: invites, sign-in options, student numbers
- [x] Functions: createInvite, revokeInvite, acceptInvite, acceptMyInvites, createManagedLearner, resetManagedPassword, removeMember; sign-in policy checked in joinWithCode too
- [x] Rules: `invites/` (admins read, server writes); member account fields can't be changed by the app
- [x] Tests: functions.accounts.test.js (new), rules tests for invites/settings, unit tests for sign-in policy
- [x] App: Email / Student number login, Google + Microsoft buttons (web, Android, iOS, macOS), Create account, invite code, email confirmation, admin People (Add, member actions, pending invites), Sign-in tab
- [x] Fixes: device "Remove" and code-session sign-out now remove the membership; class-code spinner
- [x] Verified on your machine
- [ ] Google / Microsoft on a real project (needs provider setup in Firebase console; Microsoft needs an Azure app registration)

## Step 3c status: managing people
- [x] Functions: setEnrollments, linkGuardian, unlinkGuardian, updateMember (all audited)
- [x] Tests: functions.people.test.js
- [x] App: course "Learners" sheet (enrol many by grade, remove), person sheet (edit, suspend, courses, parents/children, reset password, remove)
- [x] Verified on your machine (11 unit, 64 rules, 46 function tests; analyze clean)

## Step 4 status: course content
- [x] App: New course (CAPS tags, teachers), course editor (lessons: text, PDF, video, link, live; reorder; publish/draft; delete), file upload with progress
- [x] Tests: storage.rules.test.js (upload, read, delete of lesson files)
- [x] New packages: firebase_storage, file_picker (v13 API), url_launcher
- [x] Verified on your machine (72 rules tests; analyze clean)

## Step 5 status: learner experience
- [x] App: course page (lessons in order, ticks, progress), lesson viewer (text, PDF, video, link, live), complete and next, save for offline use
- [x] Rules tests: learner lists published lessons in order; marks complete
- [x] New packages: flutter_markdown_plus, pdfrx, media_kit, media_kit_video, media_kit_libs_video, path_provider, http
- [x] Index: lessons status + order
- [x] Verified on your machine (76 rules tests; analyze clean; learner view tested in Chrome)

## Step 6 status: parents
- [x] Function: onLessonWritten keeps the course outline and lesson count (D28)
- [x] App: parent home (children, courses, x of y, last active), child course page (lessons with ticks and dates)
- [x] Tests: functions.content.test.js; rules tests for the outline
- [x] Verified on your machine (78 rules, 48 function tests; analyze clean; parent view tested)

## Step 7 status: reports
- [x] App: course report (sort, inactive filter), learner report, admin Reports tab, CSV export
- [x] New package: file_saver
- [x] Rules tests: staff read the organisation; learners and parents do not
- [x] Verified on your machine (81 rules tests; analyze clean)

## Step 8 status: pilot
- [x] Prepared: `docs/deploy.md`, dev/prod switch (`APP_ENV`), TEST label on dev, `npm run create-org`, web hosting config
- [ ] Firebase projects created (dev, prod), Blaze + budget alert
- [ ] `flutterfire configure` for dev and prod
- [ ] Deployed to dev and tested
- [ ] Deployed to prod; pilot school created
- [ ] Pilot day done

