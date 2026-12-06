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
