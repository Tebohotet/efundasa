# Data model (Firestore)

All timestamps are Firestore `Timestamp`s set with `serverTimestamp()`.
"Admin" below means role `owner` or `admin` in that organisation.
A member counts only while `status == "active"`.

## Top level

### `users/{uid}`
Personal profile, one per login. Kept minimal (POPIA: collect only what we need).

| Field | Type | Notes |
|---|---|---|
| displayName | string | 1–100 chars |
| email | string | copy of the Auth email |
| photoUrl | string? | optional |
| createdAt, updatedAt | timestamp | |

Read/write: the user themself. No ID numbers, no dates of birth in phase 1.

### `orgs/{orgId}`
| Field | Type | Notes |
|---|---|---|
| name | string | |
| slug | string | short unique name, e.g. `sunrise-academy` (later: `sunrise-academy.efundasa.com`) |
| type | string | `school` \| `church` \| `business` \| `tutor` |
| status | string | `active` \| `suspended` |
| ownerUid | string | |
| branding | map? | `{logoPath, primaryColor}` |
| settings | map? | org-level options. `settings.auth = {methods: [...], allowedEmailDomains: [...]}`; empty = everything allowed. Methods: `password`, `google.com`, `microsoft.com`, `facebook.com`, `phone`, `studentNumber`, `classCode` |
| createdAt, updatedAt | timestamp | |

Created only by platform staff (later by a Cloud Function on sign-up/payment). Admins may edit `name`, `branding`, `settings`, `updatedAt`.

## Inside an organisation: `orgs/{orgId}/...`

### `members/{uid}`
| Field | Type | Notes |
|---|---|---|
| uid | string | must equal the document id; lets the app find "my organisations" with one collection-group query |
| role | string | `owner` \| `admin` \| `teacher` \| `learner` \| `parent` |
| status | string | `invited` \| `active` \| `suspended` |
| displayName | string | shown inside this organisation |
| isMinor | bool | learner under 18; needs a guardian link with consent before being made active |
| grade | string? | e.g. `12` (learners) |
| accountType | string? | `full` (normal login), `anonymous` (joined with a learner class code), `device` (shared classroom PC/tablet, no personal data), `managed` (school-made student-number account) |
| joinedVia | string? | e.g. `joinCode:MATHKZN7`, `invite:ABCDEFGH`, `studentNumber` |
| studentNumber | string? | managed accounts only |
| joinedAt, updatedAt | timestamp | |

- Read: the member themself, admins, teachers.
- Write: admins. `uid`, `accountType`, `joinedVia`, `studentNumber` are set by the server and never changed by the app. Only owners may create/change/delete `owner` or `admin` members. Nobody changes their own member record.
- Anyone may list their *own* member records across all organisations (collection-group query on `uid`).

### `courses/{courseId}`
| Field | Type | Notes |
|---|---|---|
| title | string | 1–200 chars |
| description | string | ≤ 5000 chars |
| status | string | `draft` \| `published` \| `archived` |
| teacherIds | list<uid> | teachers who may edit |
| createdBy | uid | |
| caps | map? | `{phase, grade, subject, term, topic}`, all optional strings |
| price | map? | reserved for later: `{amountCents, currency:"ZAR"}` |
| createdAt, updatedAt | timestamp | |

- Read: admins and all teachers in the org; learners and parents only when `published`. Learners must be enrolled.
- Create: admins, or a teacher who lists themself in `teacherIds`.
- Update: admins, or a teacher in `teacherIds` (cannot change `createdBy`).
- Delete: admins only (prefer `archived`).

### `courses/{courseId}/lessons/{lessonId}`
| Field | Type | Notes |
|---|---|---|
| title | string | |
| order | number | sort order in the course |
| type | string | `text` \| `pdf` \| `video` \| `link` \| `live` |
| body | string? | text lessons (Markdown), ≤ 100 000 chars |
| storagePath | string? | file in Cloud Storage for `pdf`/`video`: `orgs/{orgId}/courses/{courseId}/{lessonId}_{time}.{ext}` |
| externalUrl | string? | `link` lessons, YouTube, etc. |
| meetingUrl | string? | `live` lessons (Google Meet / Zoom / Teams) |
| startsAt | timestamp? | `live` lessons |
| downloadable | bool | allowed for offline use |
| status | string | `draft` \| `published` |
| createdAt, updatedAt | timestamp | |

- Read: admins and teachers; enrolled learners when both course and lesson are published.
- Write: admins and the course's teachers.

### `enrollments/{courseId}_{learnerUid}`
| Field | Type |
|---|---|
| courseId | string |
| learnerUid | string |
| enrolledBy | uid |
| enrolledAt | timestamp |

The document ID is fixed (`courseId_learnerUid`) so rules can check enrolment with one lookup.
- Read: admins, teachers, the learner, the learner's linked parents.
- Write: admins and the course's teachers.

### `progress/{learnerUid}_{lessonId}`
| Field | Type |
|---|---|
| learnerUid | string |
| courseId | string |
| lessonId | string |
| completed | bool |
| completedAt | timestamp? |
| updatedAt | timestamp |

- Read: the learner, admins, teachers, linked parents.
- Create/update: only the learner, only for a course they are enrolled in. Works offline (synced later).
- Delete: nobody.

### `guardianLinks/{parentUid}_{learnerUid}`
| Field | Type | Notes |
|---|---|---|
| parentUid | string | |
| learnerUid | string | |
| learnerDisplayName | string | child's name as the parent should see it (parents cannot read member records) |
| relationship | string | `mother` \| `father` \| `guardian` \| `other` |
| consentGiven | bool | guardian consent for a minor (POPIA) |
| consentRecordedBy | uid | the admin who recorded it |
| consentRecordedAt | timestamp | |
| createdAt | timestamp | |

- Read: admins, that parent, that learner.
- Write: admins only.

### Top-level `joinCodes/{CODE}` (class and device codes)
| Field | Type | Notes |
|---|---|---|
| orgId | string | |
| courseIds | list | courses the code opens |
| purpose | string | `learner` or `device` |
| label | string? | e.g. "Grade 12 A", "Computer lab" |
| createdBy | uid | |
| expiresAt | timestamp | |
| maxUses, uses | number | |
| active | bool | false once switched off |

Created and changed only by Cloud Functions. Readable by owners, admins and teachers of that organisation.

### Top-level `invites/{CODE}`
| Field | Type | Notes |
|---|---|---|
| orgId | string | |
| role | string | `admin` (owners only) \| `teacher` \| `learner` \| `parent` |
| displayName | string | |
| email | string? | lower-case; matched only when the person's email is verified |
| phone | string? | E.164 (`+27...`); matched against phone sign-in |
| isMinor, grade | | copied to the membership |
| guardianOf | map? | `{learnerUid, relationship, consentGiven}` (parent invites) |
| status | string | `pending` \| `accepted` \| `revoked` |
| createdBy, createdAt, expiresAt | | |
| acceptedBy, acceptedAt / revokedBy, revokedAt | | |

- Read: owners and admins of the organisation. Write: Cloud Functions only.

### `auditLog/{id}`
Written only by Cloud Functions (server). Admins can read. Clients can never write.

### `engagement/{learnerUid}` (template T1, D31)
`{ learnerUid, xp, streak, bestStreak, lastActiveDate ('YYYY-MM-DD', SA time), lessonsCompleted, coursesCompleted, badges[], updatedAt }`.
Written only by the `onProgressWritten` trigger. Read by the learner, staff, linked parents and platform staff.
Sub-collection `awarded/{lessonId | course_<courseId>}`: what was already rewarded; server only.

## `appLogs/{id}` (top level, template T1)
`{ level ('info'|'warning'|'error'), message (≤ 2000), source?, stack? (≤ 4000), userId? (must be the writer), orgId?, appVersion?, platform?, at (server time) }`.
Any signed-in app may add; only platform staff read or delete. No personal details in the text.

## Cloud Storage paths

| Path | Read | Write |
|---|---|---|
| `orgs/{orgId}/courses/{courseId}/{file}` | admins, teachers, enrolled learners (course published) | admins, course teachers; PDF/image/audio/video only; max 500 MB video, 50 MB otherwise |
| `orgs/{orgId}/branding/{file}` | any active member | admins; images ≤ 2 MB |

Everything else: denied.

## Phase 2+ (not in rules yet)
Assignments and submissions, grades and reports, notifications, payments, content library (shared Grade 12 content), invitations via Cloud Functions.
