# Going live: Firebase projects, deploy, pilot

Two projects (decision D30):

| Alias | Project id | Used for |
|---|---|---|
| `dev` | `efundasa-dev` | Testing with made-up data. The app shows a **TEST** label. |
| `prod` | `efundasa-prod` | The pilot school and every real organisation after it. |

If Google says a project id is taken, pick another (e.g. `efundasa-prod-za`) and change it in `firebase/.firebaserc`
and in the commands below.

Do part A for **dev first**, test it, then repeat for **prod**.

---

## A. Firebase console (you, in the browser)

1. https://console.firebase.google.com → **Add project** → id `efundasa-dev`. Google Analytics: not needed (off).
2. **Upgrade to Blaze** (bottom left, "Spark" → Upgrade). Needed for Cloud Functions.
3. **Budget alert:** Google Cloud console → Billing → Budgets & alerts → Create budget for this project, with email
   alerts. Check current prices on https://firebase.google.com/pricing at that time.
4. **Firestore:** Build → Firestore Database → Create database → **Production mode** →
   location **africa-south1 (Johannesburg)**. The location can never be changed.
5. **Storage:** Build → Storage → Get started → same location **africa-south1** → Production mode.
6. **Authentication:** Build → Authentication → Get started → Sign-in method → enable
   **Email/Password** and **Anonymous** (class codes and classroom devices).
   Google and Microsoft later (Microsoft needs an Azure app registration; see decisions D16/D21).
7. Authentication → Settings → **Password policy**: at least 8 characters (the app asks for 8).

## B. Connect the app (you, Git Bash)

Install the tools once:
```bash
npm install -g firebase-tools
dart pub global activate flutterfire_cli
firebase login
```

Connect, once per project (answer the questions if it asks; choose the platforms android, web, windows):
```bash
cd /c/eFundaSA/efundasa/app
flutterfire configure --project=efundasa-dev  --out=lib/firebase_options_dev.dart  --platforms=android,web,windows
flutterfire configure --project=efundasa-prod --out=lib/firebase_options_prod.dart --platforms=android,web,windows
flutter analyze
```
The two generated files hold public app settings (not secrets); they are committed.
If `flutterfire configure` rejects a flag, run it without `--platforms` and pick the platforms in its menu.

## C. Deploy the server (you, Git Bash)

First, once per project, the **chat location key** (efunda_chat seals the place each chat message was sent from).
A NEW random key for each project, never copied from dev:
```bash
cd /c/eFundaSA/efundasa/firebase
firebase functions:secrets:get CHAT_LOCATION_KEY --project prod   # "not found"? then set it:
node -e "process.stdout.write(require('crypto').randomBytes(32).toString('base64'))" | firebase functions:secrets:set CHAT_LOCATION_KEY --data-file=- --project prod
```
Never set it again once it exists, and never destroy its versions: a new key makes every location sealed so far
unreadable, including for a lawful release. Secret Manager keeps it; do not copy it anywhere else.

Then:
```bash
cd /c/eFundaSA/efundasa/firebase
firebase deploy --project dev --only firestore:rules,firestore:indexes,storage
FUNCTIONS_DISCOVERY_TIMEOUT=60 firebase deploy --project dev --only functions
```
The first functions deploy asks to switch on several Google Cloud services (Cloud Build, Artifact Registry,
Cloud Run, Eventarc): answer **yes**. It can take 5–10 minutes. Indexes can take a few minutes to build.
On a brand-new project the first deploy often stops part-way ("Could not create bucket", or "Permission denied
while using the Eventarc Service Agent" for onLessonWritten / onProgressWritten). Not a code error: wait 5 minutes
and run the same deploy again until it says "Deploy complete!".

## D. Create the organisation (you, Git Bash)

1. Firebase console → Project settings → **Service accounts** → Generate new private key.
   Save it as `C:\eFundaSA\keys\efundasa-dev.json` (**outside** the repo; never email or commit it).
2. Run:
```bash
cd /c/eFundaSA/efundasa/firebase/tests
export GOOGLE_APPLICATION_CREDENTIALS=/c/eFundaSA/keys/efundasa-dev.json
npm run create-org -- --project efundasa-dev --org test-school --name "Test School" \
  --slug testschool --type school --owner-email you@example.com --owner-name "Teboho Teisi"
```
It prints a temporary password once (if the account is new). Sign in, then "Forgot password" to set your own.

## E. Web app (you, Git Bash)

```bash
cd /c/eFundaSA/efundasa/app
flutter build web --release --dart-define=APP_ENV=dev
cd ../firebase
firebase deploy --project dev --only hosting
```
It prints the address (e.g. `https://efundasa-dev.web.app`). The PDF viewer in the browser downloads the file
from Storage: if a PDF does not open on the web app, the bucket needs a CORS setting (ask me; it needs the
Google Cloud CLI). Windows and Android apps are not affected.

## F. Windows and Android apps (you)

```bash
cd /c/eFundaSA/efundasa/app
flutter build windows --release --dart-define=APP_ENV=prod
flutter build apk --release --dart-define=APP_ENV=prod
```
- **Windows:** copy the whole folder `build\windows\x64\runner\Release` (zip it) to each PC and run `efundasa.exe`.
  If Windows says a `VCRUNTIME140` / `MSVCP140` DLL is missing, install Microsoft's "Visual C++ Redistributable (x64)".
  An installer (MSIX) comes later.
- **Android tablets:** `build\app\outputs\flutter-apk\app-release.apk`. Copy to the tablet and install
  (allow "install unknown apps" once). This build is fine for the pilot; the Play Store needs a proper signing key.
- On each classroom device: open the app → "I have a class or device code" → the teacher's **device code**.

## G. Pilot checklist (prod)

Before the school:
- [ ] Parts A–E done for `efundasa-prod`; budget alert set; key file stored safely; `CHAT_LOCATION_KEY` set (part C).
- [ ] `npm run create-org` for the school (`--type school`, a short school code).
- [ ] Owner signs in, opens **Sign-in** tab: keep email/password, student number, class codes on as the school needs.
- [ ] Invite the teachers (People → Add → Invite a person).
- [ ] Teachers create the courses, upload one PDF and one video, publish.
- [ ] Teacher makes a **device code** for the classroom; one device joins and opens a lesson.
- [ ] Turn the Wi-Fi off on one device: the saved lesson still opens; "Complete" syncs when back online.

- [ ] **Chat** (see part H): the owner checks **School chat settings**; one teacher ↔ parent chat and one class chat
      work; a notification arrives on an Android phone with the app closed.

On the day:
- [ ] Each device joins with the device code (or learners with a class code / student number).
- [ ] After the lesson: Reports tab shows the class's progress; download the CSV.

After:
- [ ] Ask the school what was hard (sign-in, finding lessons, speed) and note it in `docs/status.md`.
- [ ] Still waiting: how long to keep a learner's progress after they leave (POPIA).

## H. Chat (efunda_chat)

Who can chat, as built (the school changes it under the profile menu → **School chat settings**):
- **Teachers and parents** about one learner in one course. The parent must be linked to the learner.
- **Class chats**: a teacher starts one per course from the learners sheet. Learners who are minors join only once a
  parent's consent is recorded.
- **Teacher and learner one-to-one**: off by default; a school admin can turn it on from a grade (default 10).
- **Learners never chat privately with each other.** The school's owners and admins are added to every chat a learner
  is in, **read-only** (safeguarding): they cannot write and get no notifications.
- **Get help** goes to the school's admins first, then eFundaSA support.
- No chat on classroom devices or class-code sessions.

Notifications: Android, iOS and the web. For the web, generate a key (Firebase console → Project settings →
Cloud Messaging → Web Push certificates) and put it in `_webPushKeyProd` in `app/lib/config/env.dart` (it is public).
iPhones also need an APNs key uploaded in Firebase and a Mac build.

**Ask the lawyer before real schools** (the January list): parents' consent for minors, admins reading learners'
chats, how long chats are kept (90 days now), what "Download my chat data" includes, and the location record.
