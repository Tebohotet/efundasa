// Cloud Functions tests: run the real functions in the emulator and call them like the app does.
// Run with `npm run test:functions` (builds the functions, starts auth+firestore+functions emulators).
import assert from 'node:assert/strict';
import { before, describe, test } from 'node:test';
import { initializeApp as adminInit } from 'firebase-admin/app';
import { getAuth as adminAuth } from 'firebase-admin/auth';
import { Timestamp, getFirestore as adminFirestore } from 'firebase-admin/firestore';
import { initializeApp } from 'firebase/app';
import {
  connectAuthEmulator, getAuth, signInAnonymously, signInWithEmailAndPassword,
} from 'firebase/auth';
import { connectFirestoreEmulator, doc, getDoc, getFirestore } from 'firebase/firestore';
import { connectFunctionsEmulator, getFunctions, httpsCallable } from 'firebase/functions';

process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';

const PROJECT_ID = 'demo-efundasa';
const REGION = 'africa-south1';
const PASSWORD = 'Test-Pass-2026';
const ORG = 'fx-school';

adminInit({ projectId: PROJECT_ID });
const adb = adminFirestore();
const aauth = adminAuth();

let appCount = 0;
/** A separate client app = a separate signed-in person. */
function client() {
  const app = initializeApp({ projectId: PROJECT_ID, apiKey: 'demo-key' }, `c${appCount++}`);
  const auth = getAuth(app);
  connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
  const db = getFirestore(app);
  connectFirestoreEmulator(db, '127.0.0.1', 8080);
  const functions = getFunctions(app, REGION);
  connectFunctionsEmulator(functions, '127.0.0.1', 5001);
  const call = (name, data) => httpsCallable(functions, name)(data).then((r) => r.data);
  return { auth, db, call };
}

async function as(email) {
  const c = client();
  await signInWithEmailAndPassword(c.auth, email, PASSWORD);
  return c;
}

async function anon() {
  const c = client();
  await signInAnonymously(c.auth);
  return c;
}

async function rejectsWith(promise, code) {
  await assert.rejects(promise, (e) => {
    assert.equal(e.code, `functions/${code}`, `expected ${code}, got ${e.code}: ${e.message}`);
    return true;
  });
}

async function user(uid, email) {
  try { await aauth.deleteUser(uid); } catch { /* not there yet */ }
  await aauth.createUser({ uid, email, password: PASSWORD });
}

before(async () => {
  await user('fx-admin', 'fx-admin@demo.test');
  await user('fx-teacher1', 'fx-teacher1@demo.test');
  await user('fx-teacher2', 'fx-teacher2@demo.test');

  await adb.doc(`orgs/${ORG}`).set({ name: 'FX School', slug: 'fx', type: 'school', status: 'active', ownerUid: 'fx-admin' });
  await adb.doc('orgs/fx-closed').set({ name: 'Closed', slug: 'closed', type: 'school', status: 'suspended', ownerUid: 'x' });

  const member = (uid, role) => adb.doc(`orgs/${ORG}/members/${uid}`)
    .set({ uid, role, status: 'active', displayName: uid, isMinor: false });
  await member('fx-admin', 'admin');
  await member('fx-teacher1', 'teacher');
  await member('fx-teacher2', 'teacher');

  const course = (id, teacher) => adb.doc(`orgs/${ORG}/courses/${id}`).set({
    title: id, status: 'published', teacherIds: [teacher], createdBy: teacher,
  });
  await course('maths12', 'fx-teacher1');
  await course('physci12', 'fx-teacher2');
  await adb.doc(`orgs/${ORG}/courses/maths12/lessons/l1`).set({
    title: 'Welcome', order: 1, type: 'text', body: 'Hi', downloadable: true, status: 'published',
  });
  await adb.doc('orgs/fx-closed/courses/c1').set({ title: 'c1', status: 'published', teacherIds: [], createdBy: 'x' });

  const code = (c, extra) => adb.doc(`joinCodes/${c}`).set({
    orgId: ORG, courseIds: ['maths12'], role: 'learner', createdBy: 'fx-teacher1',
    expiresAt: Timestamp.fromMillis(Date.now() + 86400000), maxUses: 100, uses: 0, active: true, ...extra,
  });
  await code('EXPRDXX2', { expiresAt: Timestamp.fromMillis(Date.now() - 1000) });
  await code('PFFXXXX2', { active: false });
  await code('NEUSE222', { maxUses: 1 });
  await code('CLSDXXX2', { orgId: 'fx-closed', courseIds: ['c1'] });
});

describe('createJoinCode', () => {
  test('admin creates a code for several courses', async () => {
    const admin = await as('fx-admin@demo.test');
    const r = await admin.call('createJoinCode', { orgId: ORG, courseIds: ['maths12', 'physci12'], label: 'Grade 12 A' });
    assert.match(r.code, /^[A-HJ-NP-Z2-9]{8}$/);
    assert.equal(r.display, `${r.code.slice(0, 4)}-${r.code.slice(4)}`);
    const saved = (await adb.doc(`joinCodes/${r.code}`).get()).data();
    assert.equal(saved.orgId, ORG);
    assert.equal(saved.uses, 0);
    assert.equal(saved.active, true);
  });

  test('teacher creates a code for own course only', async () => {
    const t1 = await as('fx-teacher1@demo.test');
    await t1.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'] });
    await rejectsWith(t1.call('createJoinCode', { orgId: ORG, courseIds: ['physci12'] }), 'permission-denied');
  });

  test('anonymous session cannot create codes', async () => {
    const a = await anon();
    await rejectsWith(a.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'] }), 'permission-denied');
  });

  test('bad input is rejected', async () => {
    const admin = await as('fx-admin@demo.test');
    await rejectsWith(admin.call('createJoinCode', { orgId: ORG, courseIds: [] }), 'invalid-argument');
    await rejectsWith(admin.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'], maxUses: 0 }), 'invalid-argument');
    await rejectsWith(admin.call('createJoinCode', { orgId: ORG, courseIds: ['nope'] }), 'not-found');
  });

  test('creating a code writes the audit log', async () => {
    const admin = await as('fx-admin@demo.test');
    const r = await admin.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'] });
    const log = await adb.collection(`orgs/${ORG}/auditLog`).where('details.code', '==', r.code).get();
    assert.equal(log.size, 1);
    assert.equal(log.docs[0].get('action'), 'joinCode.create');
  });
});

describe('joinWithCode (no-login learners)', () => {
  test('anonymous learner joins and can open the course and lesson', async () => {
    const admin = await as('fx-admin@demo.test');
    const { code, display } = await admin.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'], grade: '12' });

    const learner = await anon();
    const r = await learner.call('joinWithCode', { code: display.toLowerCase(), displayName: 'Lerato' });
    assert.equal(r.orgId, ORG);
    assert.deepEqual(r.courseIds, ['maths12']);
    assert.equal(r.newMember, true);

    const uid = learner.auth.currentUser.uid;
    const m = (await adb.doc(`orgs/${ORG}/members/${uid}`).get()).data();
    assert.equal(m.role, 'learner');
    assert.equal(m.accountType, 'anonymous');
    assert.equal(m.isMinor, true);
    assert.equal(m.grade, '12');
    assert.equal(m.displayName, 'Lerato');
    assert.equal((await adb.doc(`joinCodes/${code}`).get()).get('uses'), 1);

    // The security rules now let this learner read the course and its published lesson.
    await getDoc(doc(learner.db, `orgs/${ORG}/courses/maths12`));
    await getDoc(doc(learner.db, `orgs/${ORG}/courses/maths12/lessons/l1`));
  });

  test('joining twice does not count twice', async () => {
    const admin = await as('fx-admin@demo.test');
    const { code } = await admin.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'] });
    const learner = await anon();
    await learner.call('joinWithCode', { code });
    const again = await learner.call('joinWithCode', { code });
    assert.equal(again.newMember, false);
    assert.equal((await adb.doc(`joinCodes/${code}`).get()).get('uses'), 1);
  });

  test('a second code adds more courses to the same learner', async () => {
    const admin = await as('fx-admin@demo.test');
    const c1 = await admin.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'] });
    const c2 = await admin.call('createJoinCode', { orgId: ORG, courseIds: ['physci12'] });
    const learner = await anon();
    await learner.call('joinWithCode', { code: c1.code });
    await learner.call('joinWithCode', { code: c2.code });
    const uid = learner.auth.currentUser.uid;
    assert.ok((await adb.doc(`orgs/${ORG}/enrollments/physci12_${uid}`).get()).exists);
  });

  test('names are cleaned and default to Learner', async () => {
    const admin = await as('fx-admin@demo.test');
    const { code } = await admin.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'] });
    const a = await anon();
    await a.call('joinWithCode', { code, displayName: '<script>' });
    const m = (await adb.doc(`orgs/${ORG}/members/${a.auth.currentUser.uid}`).get()).data();
    assert.equal(m.displayName, 'script');
    const b = await anon();
    await b.call('joinWithCode', { code, displayName: '   ' });
    assert.equal((await adb.doc(`orgs/${ORG}/members/${b.auth.currentUser.uid}`).get()).get('displayName'), 'Learner');
  });

  test('expired, switched-off and unknown codes are refused', async () => {
    const a = await anon();
    await rejectsWith(a.call('joinWithCode', { code: 'EXPRDXX2' }), 'failed-precondition');
    await rejectsWith(a.call('joinWithCode', { code: 'PFFXXXX2' }), 'failed-precondition');
    await rejectsWith(a.call('joinWithCode', { code: 'ZZZZZZZ2' }), 'not-found');
    await rejectsWith(a.call('joinWithCode', { code: 'BAD' }), 'invalid-argument');
  });

  test('use limit is enforced', async () => {
    const first = await anon();
    await first.call('joinWithCode', { code: 'NEUSE222' });
    const second = await anon();
    await rejectsWith(second.call('joinWithCode', { code: 'NEUSE222' }), 'resource-exhausted');
  });

  test('codes of a suspended organisation do not work', async () => {
    const a = await anon();
    await rejectsWith(a.call('joinWithCode', { code: 'CLSDXXX2' }), 'failed-precondition');
  });

  test('a teacher cannot turn themself into a learner with a code', async () => {
    const admin = await as('fx-admin@demo.test');
    const { code } = await admin.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'] });
    const t2 = await as('fx-teacher2@demo.test');
    await rejectsWith(t2.call('joinWithCode', { code }), 'failed-precondition');
  });

  test('signed-out callers are refused', async () => {
    const c = client();
    await rejectsWith(c.call('joinWithCode', { code: 'EXPRDXX2' }), 'unauthenticated');
  });
});

describe('revokeJoinCode', () => {
  test('teacher revokes own code; it stops working', async () => {
    const t1 = await as('fx-teacher1@demo.test');
    const { code } = await t1.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'] });
    await t1.call('revokeJoinCode', { code });
    const a = await anon();
    await rejectsWith(a.call('joinWithCode', { code }), 'failed-precondition');
  });

  test('another course\'s teacher cannot revoke it', async () => {
    const t1 = await as('fx-teacher1@demo.test');
    const { code } = await t1.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'] });
    const t2 = await as('fx-teacher2@demo.test');
    await rejectsWith(t2.call('revokeJoinCode', { code }), 'permission-denied');
  });
});

describe('classroom devices (no login, no personal data)', () => {
  test('teacher makes a device code; a school tablet joins with it', async () => {
    const t1 = await as('fx-teacher1@demo.test');
    const r = await t1.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'], purpose: 'device', maxUses: 30, expiresInDays: 7 });
    assert.equal(r.purpose, 'device');

    const tablet = await anon();
    const joined = await tablet.call('joinWithCode', { code: r.code, displayName: 'Lab tablet 4' });
    assert.equal(joined.purpose, 'device');

    const m = (await adb.doc(`orgs/${ORG}/members/${tablet.auth.currentUser.uid}`).get()).data();
    assert.equal(m.role, 'learner');
    assert.equal(m.accountType, 'device');
    assert.equal(m.isMinor, false);
    assert.equal(m.displayName, 'Lab tablet 4');

    // The device can open the course like an enrolled learner.
    await getDoc(doc(tablet.db, `orgs/${ORG}/courses/maths12/lessons/l1`));
  });

  test('device without a name gets a neutral default', async () => {
    const admin = await as('fx-admin@demo.test');
    const { code } = await admin.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'], purpose: 'device' });
    const pc = await anon();
    await pc.call('joinWithCode', { code });
    assert.equal((await adb.doc(`orgs/${ORG}/members/${pc.auth.currentUser.uid}`).get()).get('displayName'), 'Classroom device');
  });

  test('a signed-in person cannot use a device code', async () => {
    const admin = await as('fx-admin@demo.test');
    const { code } = await admin.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'], purpose: 'device' });
    const t2 = await as('fx-teacher2@demo.test');
    await rejectsWith(t2.call('joinWithCode', { code }), 'failed-precondition');
  });

  test('a device can be given another course with a second code', async () => {
    const admin = await as('fx-admin@demo.test');
    const c1 = await admin.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'], purpose: 'device' });
    const c2 = await admin.call('createJoinCode', { orgId: ORG, courseIds: ['physci12'], purpose: 'device' });
    const pc = await anon();
    await pc.call('joinWithCode', { code: c1.code, displayName: 'PC 1' });
    const again = await pc.call('joinWithCode', { code: c2.code });
    assert.equal(again.newMember, false);
    assert.ok((await adb.doc(`orgs/${ORG}/enrollments/physci12_${pc.auth.currentUser.uid}`).get()).exists);
  });

  test('unknown purpose is rejected', async () => {
    const admin = await as('fx-admin@demo.test');
    await rejectsWith(admin.call('createJoinCode', { orgId: ORG, courseIds: ['maths12'], purpose: 'kiosk' }), 'invalid-argument');
  });
});
