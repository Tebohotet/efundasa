# eFundaSA app (Flutter)

One codebase for Android, iOS, web, Windows, macOS and Linux.

## What Step 2 does
- Sign in with email and password (no public sign-up; "Forgot password" sends a reset email).
- Lists the organisations you belong to; goes straight in if there is only one.
- A home screen per role:
  - **Owner/Admin:** People (grouped by role) and Courses.
  - **Teacher:** courses assigned to them.
  - **Learner:** enrolled courses with lessons completed.
  - **Parent:** linked children, each with their courses and progress.
- Offline cache switched on: screens already opened keep working without data.

- **Class codes (Step 3a):** "I have a class code" on the login screen lets learners in with no email or password.
  Teachers and admins tap the key icon on a course to create, copy or switch off codes.

Not yet: invites, Google/Microsoft sign-in, creating courses, opening lessons (Steps 3b–5, see `../docs/roadmap.md`).

## Folder layout
```
lib/
  main.dart                     starts Firebase, then the app
  app.dart                      theme (brand blue #0098D1)
  config/env.dart               USE_EMULATORS switch
  firebase_options.dart         PLACEHOLDER until `flutterfire configure`
  services/firebase_bootstrap.dart
  models/models.dart            Membership, Org, Course, Enrollment, Progress, GuardianLink
  data/repository.dart          every Firestore query (each has a rules test)
  widgets/async_views.dart      loading / error / empty helpers
  features/auth/                AuthGate, LoginScreen
  features/orgs/                SignedInRoot, OrgPickerScreen
  features/home/                HomeShell + one home per role
test/roles_test.dart
setup.ps1                       one-time setup
```

## First run (morning checklist)

**1. Rules tests still pass** (the rules changed slightly for the app):
```powershell
cd C:\eFundaSA\efundasa\firebase\tests
npm install
npm test
```
Expect 54 passing. If you get "port taken", a previous emulator is still running: close that terminal or end the `java` process.

**2. Set up the app** (once):
```powershell
cd C:\eFundaSA\efundasa\app
powershell -ExecutionPolicy Bypass -File .\setup.ps1
```
`flutter analyze` at the end must say "No issues found". I could not compile this in my workspace, so if it reports errors, send me the output.

**3. Start the emulators and load demo data** (terminal 1, leave it running):
```powershell
cd C:\eFundaSA\efundasa\firebase\tests
npm run emulators
```
Terminal 2:
```powershell
cd C:\eFundaSA\efundasa\firebase\tests
npm run seed
```
Emulator UI (see the data): http://127.0.0.1:4000

**4. Run the app against the emulators** (terminal 3). Chrome is the easiest first test:
```powershell
cd C:\eFundaSA\efundasa\app
flutter run -d chrome --dart-define=USE_EMULATORS=true
```
Also try `-d windows`. Sign in with each demo account (password `Demo-Pass-2026`):

| Login | You should see |
|---|---|
| admin@demo.test | People tab: 1 owner, 1 admin, 1 teacher, 2 learners, 1 parent. Courses tab: 2 published courses |
| teacher@demo.test | 2 courses (Maths, Physical Sciences) |
| learner@demo.test (Thabo) | 2 courses; Maths shows 1 lesson completed |
| learner2@demo.test (Lerato) | Maths only |
| parent@demo.test (Mrs Mokoena) | Thabo only (not Lerato), with his 2 courses |

Re-running `npm run seed` is safe. Emulator data disappears when you stop the emulators.

### Android emulator note
The Android emulator reaches your PC at `10.0.2.2` (handled in code), but Android blocks plain HTTP by default, which the Auth emulator uses. For a debug build, add `android:usesCleartextTraffic="true"` to the `<application>` tag in `android/app/src/debug/AndroidManifest.xml` (debug only, never release). If the Android build complains about `minSdk`, set `minSdk = 23` in `android/app/build.gradle(.kts)`.

## Later: connect to the real dev project
After creating `efundasa-dev` in the Firebase console:
```powershell
dart pub global activate flutterfire_cli
flutterfire configure --project=efundasa-dev
flutter run -d chrome
```
This replaces `lib/firebase_options.dart`. Real accounts must be created by an admin (Step 3), or for now in the Firebase console, plus a matching `orgs/{orgId}/members/{uid}` document.

## Step 3a: try class codes

One-time:
```powershell
cd C:\eFundaSA\efundasa\app
flutter pub add cloud_functions
cd ..\firebase\functions
npm install
```

Then the usual three terminals (`npm run emulators` now also builds and starts the functions):
1. `cd firebase\tests` → `npm run emulators`
2. `cd firebase\tests` → `npm run seed`
3. `cd app` → `flutter run -d chrome --dart-define=USE_EMULATORS=true`

Checks:
| Do this | Expect |
|---|---|
| Login screen → **I have a class or device code** → `MATH-KZN7`, name "Sipho" | Straight into Sunrise Academy as a learner, Mathematics Grade 12 listed |
| Sign out as Sipho | Warning that you will need the code again |
| Try code `MATH-KZN8` | "That class code does not exist" |
| Log in as teacher@demo.test → key icon on Physical Sciences → **New code** | A new code appears; copy the message |
| Use that new code in a private/incognito window | Learner sees Physical Sciences |
| Teacher → switch the code off → try it again | "This class code has been switched off" |
| Log in as admin@demo.test → People | Sipho listed under Learners with "Joined with class code" |
| In a new incognito window: **I have a class or device code** → `LABS-PC22`, name "Lab PC 1" | "Courses on this device" with both Grade 12 courses; no sign-out button, only a teacher-options icon |
| Close and reopen that window's tab | Opens straight to the courses again (no login) |
| Teacher options → Remove this device → type REMOVE | Back to the login screen |
| Admin → People | "Classroom devices" section lists Lab PC 1 |
| Teacher → key icon → New code → **School devices** | Device setup code created, shown with a devices icon |

## Step 3b: try invites and student numbers (emulator)
1. Student number: on the login screen pick **Student number** → school code `sunrise`, student number `2026001`, password `Demo-Pass-2026`.
2. Invite: tap **Got an invite? Create an account**, make any account (e.g. `new@demo.test`), then **I have an invite code** → `NVTE-TCH2`. You join as a teacher.
3. Admin (`admin@demo.test`): People → **Add** → Invite a person / Create a student account. Tap a person for Reset password / Remove. **Sign-in** tab: switch methods off and try joining again.
4. Google / Microsoft: in emulator mode on web (Chrome) the Auth emulator shows a fake account picker. On Windows desktop the buttons are hidden (not supported by FlutterFire there).

## Step 3c: try managing people (emulator)
1. Admin (`admin@demo.test`): Courses → people icon on Mathematics → **Enrol learners** → filter Grade 12 → select → Enrol. Remove one with the icon next to the name.
2. People → tap **Lerato Nkosi**: tick/untick courses, **Link a parent** (Mrs Mokoena), **Edit name and grade**, **Suspend** then **Reactivate**.
3. People → tap **Mrs Mokoena**: her children are listed; **Link a child** or remove a link.
4. Teacher (`teacher@demo.test`): people icon on a course shows its learners; enrol/remove works for their own courses only.

## Step 4: try course content (emulator)
First add the new packages once: `flutter pub add firebase_storage file_picker url_launcher`
1. Teacher (`teacher@demo.test`): **New course**: title, Grade 12, Term 1, start typing a subject, Create. The course editor opens.
2. **Add lesson**: try each type. Text (write some lines), PDF (choose a small PDF, watch the progress bar, then **Open**), Video (a small MP4), Link (a YouTube link), Live class (meeting link + date and time).
3. Drag lessons to reorder; tap **Draft/Published** on a lesson; delete one.
4. Menu (⋮): **Publish** the course, **Back to draft**, **Archive**, **Edit details**.
5. Admin (`admin@demo.test`): Courses tab → tap a course to open the same editor; **New course** lets you pick the teachers.
Files go to the Storage emulator (see them at http://127.0.0.1:4000/storage).

## Step 5: try the learner view (emulator)
First add the new packages once:
`flutter pub add flutter_markdown_plus pdfrx media_kit media_kit_video media_kit_libs_video path_provider http`
On Windows desktop, pdfrx needs Developer Mode on (Settings → System → For developers), then restart.
1. As teacher, upload a small PDF and a small MP4 to Mathematics Grade 12 (Step 4), publish them, tick "Allow offline use".
2. Sign in as learner (`learner@demo.test`) or with the device code `LABS-PC22`. Tap **Mathematics Grade 12**.
3. Open each lesson: text, PDF, video, link (opens the browser), live class (Join). Use **Complete and next**; the ticks and the "x of y lessons completed" line update.
4. Windows/Android: tap the download icon (or **Save … for offline use**), stop the emulators, and open the PDF/video again: it still opens. Web streams only.

## Step 6: try the parent view (emulator)
1. Start the emulators and run `npm run seed` (the seed now also fills each course's lesson outline through the new function).
2. As learner (`learner@demo.test`), complete one or two lessons in Mathematics Grade 12.
3. Sign in as parent (`parent@demo.test`). Under **My children** you see Thabo's courses with "x of y lessons completed" and "last active today". Tap a course: every lesson with a tick and the date it was completed.

## Step 7: try reports (emulator)
First add the new package once: `flutter pub add file_saver`
1. Admin (`admin@demo.test`): new **Reports** tab: learners, active this week, courses, devices, and a line per course. Tap Mathematics Grade 12 for the course report.
2. In the course report: sort by any column, tick **Only learners inactive for 7+ days**, tap a learner for their report across courses.
3. Tap the download icon: a CSV file (opens in Excel). In Chrome it downloads; on Windows a "Save as" dialog opens.
4. Teacher (`teacher@demo.test`): open a course → the new chart icon (**Report**) shows the same course report.
5. People → tap a learner → **Progress report**.
