// Fills the LOCAL emulators with demo people and data so the app can be tried end to end.
// Never point this at a real project: it refuses to run unless emulator hosts are set.
//
// Usage (two terminals, from firebase/tests):
//   1) npm run emulators
//   2) npm run seed
//
// Demo logins (password for all: Demo-Pass-2026):
//   owner@demo.test, admin@demo.test, teacher@demo.test,
//   learner@demo.test, learner2@demo.test, parent@demo.test

import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';

process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';

const PROJECT_ID = 'demo-efundasa';
if (!PROJECT_ID.startsWith('demo-')) throw new Error('Seeding is only allowed on demo projects.');

initializeApp({ projectId: PROJECT_ID });
const auth = getAuth();
const db = getFirestore();

const PASSWORD = 'Demo-Pass-2026';
const ORG = 'sunrise';
const now = FieldValue.serverTimestamp();

const people = [
  { key: 'owner', email: 'owner@demo.test', name: 'Nomsa Owner', role: 'owner' },
  { key: 'admin', email: 'admin@demo.test', name: 'Pieter Admin', role: 'admin' },
  { key: 'teacher', email: 'teacher@demo.test', name: 'Mr Dlamini', role: 'teacher' },
  { key: 'learner', email: 'learner@demo.test', name: 'Thabo Mokoena', role: 'learner', isMinor: true, grade: '12' },
  { key: 'learner2', email: 'learner2@demo.test', name: 'Lerato Nkosi', role: 'learner', isMinor: true, grade: '12' },
  { key: 'parent', email: 'parent@demo.test', name: 'Mrs Mokoena', role: 'parent' },
];

async function ensureUser(p) {
  try {
    return (await auth.getUserByEmail(p.email)).uid;
  } catch {
    return (await auth.createUser({ email: p.email, password: PASSWORD, displayName: p.name, emailVerified: true })).uid;
  }
}

const uids = {};
for (const p of people) uids[p.key] = await ensureUser(p);

// Platform staff claim for the owner account, so the platform-admin path can be tried too.
await auth.setCustomUserClaims(uids.owner, { platformAdmin: true });

await db.doc(`orgs/${ORG}`).set({
  name: 'Sunrise Academy (demo)', slug: 'sunrise', type: 'school', status: 'active',
  ownerUid: uids.owner, createdAt: now, updatedAt: now,
});

for (const p of people) {
  await db.doc(`users/${uids[p.key]}`).set({ displayName: p.name, email: p.email, createdAt: now, updatedAt: now });
  await db.doc(`orgs/${ORG}/members/${uids[p.key]}`).set({
    uid: uids[p.key], role: p.role, status: 'active', displayName: p.name,
    isMinor: p.isMinor ?? false, ...(p.grade ? { grade: p.grade } : {}), joinedAt: now, updatedAt: now,
  });
}

const courses = [
  { id: 'maths12', title: 'Mathematics Grade 12', subject: 'Mathematics' },
  { id: 'physci12', title: 'Physical Sciences Grade 12', subject: 'Physical Sciences' },
];
for (const c of courses) {
  await db.doc(`orgs/${ORG}/courses/${c.id}`).set({
    title: c.title, description: `${c.subject} for Grade 12 learners (demo).`, status: 'published',
    teacherIds: [uids.teacher], createdBy: uids.teacher,
    caps: { phase: 'FET', grade: '12', subject: c.subject, term: '1' },
    // Normally kept by the onLessonWritten function; written here so a re-seed always has it.
    outline: [
      { id: `${c.id}-l1`, title: 'Welcome', type: 'text' },
      { id: `${c.id}-l2`, title: 'Live revision class', type: 'live' },
      { id: `${c.id}-l3`, title: 'Watch: introduction video', type: 'link' },
    ],
    lessonCount: 3,
    createdAt: now, updatedAt: now,
  });
  await db.doc(`orgs/${ORG}/courses/${c.id}/lessons/${c.id}-l1`).set({
    title: 'Welcome', order: 1, type: 'text',
    body: `# Welcome to ${c.title}\n\nThis is a demo text lesson.`,
    downloadable: true, status: 'published', createdAt: now, updatedAt: now,
  });
  await db.doc(`orgs/${ORG}/courses/${c.id}/lessons/${c.id}-l3`).set({
    title: 'Watch: introduction video', order: 3, type: 'link', externalUrl: 'https://www.youtube.com/',
    downloadable: false, status: 'published', createdAt: now, updatedAt: now,
  });
  await db.doc(`orgs/${ORG}/courses/${c.id}/lessons/${c.id}-l2`).set({
    title: 'Live revision class', order: 2, type: 'live', meetingUrl: 'https://meet.google.com/',
    downloadable: false, status: 'published', createdAt: now, updatedAt: now,
  });
}

// Thabo is enrolled in both; Lerato only in maths.
for (const [course, learner] of [['maths12', 'learner'], ['physci12', 'learner'], ['maths12', 'learner2']]) {
  await db.doc(`orgs/${ORG}/enrollments/${course}_${uids[learner]}`).set({
    courseId: course, learnerUid: uids[learner], enrolledBy: uids.admin, enrolledAt: now,
  });
}

// Lesson ids from older seeds (l1..l3) were the same in both courses; remove them and their progress.
for (const c of courses) {
  for (const old of ['l1', 'l2', 'l3']) await db.doc(`orgs/${ORG}/courses/${c.id}/lessons/${old}`).delete();
}
for (const who of ['learner', 'learner2']) {
  for (const old of ['l1', 'l2', 'l3']) await db.doc(`orgs/${ORG}/progress/${uids[who]}_${old}`).delete();
}

await db.doc(`orgs/${ORG}/progress/${uids.learner}_maths12-l1`).set({
  learnerUid: uids.learner, courseId: 'maths12', lessonId: 'maths12-l1', completed: true, completedAt: now, updatedAt: now,
});

// Mrs Mokoena is Thabo's mother (not Lerato's).
await db.doc(`orgs/${ORG}/guardianLinks/${uids.parent}_${uids.learner}`).set({
  parentUid: uids.parent, learnerUid: uids.learner, learnerDisplayName: 'Thabo Mokoena',
  relationship: 'mother', consentGiven: true, consentRecordedBy: uids.admin,
  consentRecordedAt: now, createdAt: now,
});

// Class code for no-login learners: MATH-KZN7 opens Mathematics Grade 12.
await db.doc('joinCodes/MATHKZN7').set({
  orgId: ORG, courseIds: ['maths12'], role: 'learner', label: 'Grade 12 Maths (demo)', grade: '12',
  createdBy: uids.teacher, createdAt: now,
  expiresAt: new Date(Date.now() + 365 * 24 * 60 * 60 * 1000), maxUses: 500, uses: 0, active: true,
});

// Device setup code: type LABS-PC22 once on a school PC/tablet; it then opens both Grade 12 courses.
await db.doc('joinCodes/LABSPC22').set({
  orgId: ORG, courseIds: ['maths12', 'physci12'], role: 'learner', purpose: 'device', label: 'Computer lab (demo)',
  createdBy: uids.teacher, createdAt: now,
  expiresAt: new Date(Date.now() + 365 * 24 * 60 * 60 * 1000), maxUses: 100, uses: 0, active: true,
});

// Student-number account (no email): school code "sunrise", student number 2026001.
const studentUid = await ensureUser({ email: '2026001.sunrise@students.efundasa.com', name: 'Sipho Ndlovu' });
await auth.updateUser(studentUid, { emailVerified: false });
await db.doc(`orgs/${ORG}/members/${studentUid}`).set({
  uid: studentUid, role: 'learner', status: 'active', displayName: 'Sipho Ndlovu', isMinor: true, grade: '12',
  accountType: 'managed', joinedVia: 'studentNumber', studentNumber: '2026001', joinedAt: now, updatedAt: now,
});
await db.doc(`orgs/${ORG}/enrollments/maths12_${studentUid}`).set({
  courseId: 'maths12', learnerUid: studentUid, enrolledBy: uids.admin, enrolledAt: now,
});

// Invite for a new teacher: create any account in the app, then type NVTE-TCH2.
await db.doc('invites/NVTETCH2').set({
  orgId: ORG, role: 'teacher', displayName: 'Ms Naidoo (invited)', isMinor: false, status: 'pending',
  createdBy: uids.admin, createdAt: now, expiresAt: new Date(Date.now() + 365 * 24 * 60 * 60 * 1000),
});

console.log('Seeded demo data. Logins (password Demo-Pass-2026):');
for (const p of people) console.log(`  ${p.role.padEnd(8)} ${p.email}`);
console.log('No-login class code: MATH-KZN7 (Mathematics Grade 12)');
console.log('Classroom device code: LABS-PC22 (both Grade 12 courses)');
console.log('Student number login: school code sunrise, student number 2026001, password Demo-Pass-2026');
console.log('Teacher invite code: NVTE-TCH2 (create an account in the app first)');
process.exit(0);
