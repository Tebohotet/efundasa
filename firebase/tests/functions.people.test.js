// Step 3c Cloud Functions tests: enrolments, parent links, editing and suspending people.
// Run with `npm run test:functions` (same emulators as the other function tests).
import assert from 'node:assert/strict';
import { before, describe, test } from 'node:test';
import { initializeApp as adminInit } from 'firebase-admin/app';
import { getAuth as adminAuth } from 'firebase-admin/auth';
import { Timestamp, getFirestore as adminFirestore } from 'firebase-admin/firestore';
import { initializeApp } from 'firebase/app';
import {
  connectAuthEmulator, getAuth, signInAnonymously, signInWithEmailAndPassword,
} from 'firebase/auth';
import { connectFunctionsEmulator, getFunctions, httpsCallable } from 'firebase/functions';

process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';

const PROJECT_ID = 'demo-efundasa';
const REGION = 'africa-south1';
const PASSWORD = 'Test-Pass-2026';
const ORG = 'fx-ppl';
const OTHER = 'fx-ppl-other';

adminInit({ projectId: PROJECT_ID });
const adb = adminFirestore();
const aauth = adminAuth();

let appCount = 0;
function client() {
  const app = initializeApp({ projectId: PROJECT_ID, apiKey: 'demo-key' }, `a${appCount++}`);
  const auth = getAuth(app);
  connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
  const functions = getFunctions(app, REGION);
  connectFunctionsEmulator(functions, '127.0.0.1', 5001);
  const call = (name, data) => httpsCallable(functions, name)(data).then((r) => r.data);
  return { auth, call };
}

async function signIn(email, password = PASSWORD) {
  const c = client();
  await signInWithEmailAndPassword(c.auth, email, password);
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

async function user(uid, email, extra = {}) {
  try { await aauth.deleteUser(uid); } catch { /* not there yet */ }
  await aauth.createUser({ uid, email, password: PASSWORD, ...extra });
}

let fresh = 0;
/** A brand-new person with no memberships. */
async function newPerson(opts = {}) {
  const uid = `fx-new-${Date.now()}-${fresh++}`;
  const email = opts.email ?? `${uid}@demo.test`;
  await user(uid, email, { emailVerified: opts.verified ?? false });
  return { uid, email, c: await signIn(email) };
}

const member = (org, uid, role, extra = {}) => adb.doc(`orgs/${org}/members/${uid}`)
  .set({ uid, role, status: 'active', displayName: uid, isMinor: false, ...extra });


before(async () => {
  for (const u of ['owner', 'admin', 'admin2', 'teacher', 'teacher2', 'l1', 'l2', 'l3', 'parent', 'outsider']) {
    await user(`fxp-${u}`, `fxp-${u}@demo.test`);
  }
  await adb.doc(`orgs/${ORG}`).set({ name: 'FX People', slug: 'fxppl', type: 'school', status: 'active', ownerUid: 'fxp-owner' });
  await adb.doc(`orgs/${OTHER}`).set({ name: 'Other', slug: 'fxother', type: 'school', status: 'active', ownerUid: 'fxp-outsider' });
  await member(ORG, 'fxp-owner', 'owner');
  await member(ORG, 'fxp-admin', 'admin');
  await member(ORG, 'fxp-admin2', 'admin');
  await member(ORG, 'fxp-teacher', 'teacher');
  await member(ORG, 'fxp-teacher2', 'teacher');
  await member(ORG, 'fxp-l1', 'learner', { isMinor: true, grade: '8' });
  await member(ORG, 'fxp-l2', 'learner', { isMinor: true, grade: '8' });
  await member(ORG, 'fxp-l3', 'learner', { isMinor: true, grade: '9', status: 'suspended' });
  await member(ORG, 'fxp-parent', 'parent');
  await member(ORG, 'fxp-device', 'learner', { accountType: 'device' });
  await member(OTHER, 'fxp-outsider', 'owner');
  await member(OTHER, 'fxp-other-learner', 'learner');
  await adb.doc(`orgs/${ORG}/courses/maths8`).set({ title: 'Maths 8', status: 'published', teacherIds: ['fxp-teacher'], createdBy: 'fxp-teacher' });
});

const enrolled = async (course, learner) => (await adb.doc(`orgs/${ORG}/enrollments/${course}_${learner}`).get()).exists;

describe('setEnrollments', () => {
  test('teacher of the course adds and removes learners; audit log written', async () => {
    const t = await signIn('fxp-teacher@demo.test');
    assert.deepEqual(await t.call('setEnrollments', { orgId: ORG, courseId: 'maths8', add: ['fxp-l1', 'fxp-l2'] }), { added: 2, removed: 0 });
    assert.ok(await enrolled('maths8', 'fxp-l1'));
    assert.equal((await adb.doc(`orgs/${ORG}/enrollments/maths8_fxp-l1`).get()).get('enrolledBy'), 'fxp-teacher');
    await t.call('setEnrollments', { orgId: ORG, courseId: 'maths8', remove: ['fxp-l2'] });
    assert.equal(await enrolled('maths8', 'fxp-l2'), false);
    const log = await adb.collection(`orgs/${ORG}/auditLog`).where('action', '==', 'enrollment.set').get();
    assert.ok(log.size >= 2);
  });

  test('another teacher, a learner and outsiders cannot', async () => {
    for (const who of ['fxp-teacher2', 'fxp-l1', 'fxp-outsider']) {
      const c = await signIn(`${who}@demo.test`);
      await rejectsWith(c.call('setEnrollments', { orgId: ORG, courseId: 'maths8', add: ['fxp-l2'] }), 'permission-denied');
    }
  });

  test('only active learners of this organisation can be enrolled', async () => {
    const a = await signIn('fxp-admin@demo.test');
    for (const bad of ['fxp-parent', 'fxp-l3', 'fxp-other-learner', 'nobody']) {
      await rejectsWith(a.call('setEnrollments', { orgId: ORG, courseId: 'maths8', add: [bad] }), 'failed-precondition');
    }
    await rejectsWith(a.call('setEnrollments', { orgId: ORG, courseId: 'nocourse', add: ['fxp-l1'] }), 'not-found');
    await rejectsWith(a.call('setEnrollments', { orgId: ORG, courseId: 'maths8' }), 'invalid-argument');
    await rejectsWith(a.call('setEnrollments', { orgId: ORG, courseId: 'maths8', add: ['fxp-l1'], remove: ['fxp-l1'] }), 'invalid-argument');
  });
});

describe('linkGuardian / unlinkGuardian', () => {
  test('admin links an existing parent to a learner, then unlinks', async () => {
    const a = await signIn('fxp-admin@demo.test');
    await a.call('linkGuardian', { orgId: ORG, parentUid: 'fxp-parent', learnerUid: 'fxp-l1', relationship: 'mother', consentGiven: true });
    const link = (await adb.doc(`orgs/${ORG}/guardianLinks/fxp-parent_fxp-l1`).get()).data();
    assert.equal(link.consentGiven, true);
    assert.equal(link.consentRecordedBy, 'fxp-admin');
    assert.equal(link.learnerDisplayName, 'fxp-l1');
    await a.call('unlinkGuardian', { orgId: ORG, parentUid: 'fxp-parent', learnerUid: 'fxp-l1' });
    assert.equal((await adb.doc(`orgs/${ORG}/guardianLinks/fxp-parent_fxp-l1`).get()).exists, false);
    await rejectsWith(a.call('unlinkGuardian', { orgId: ORG, parentUid: 'fxp-parent', learnerUid: 'fxp-l1' }), 'not-found');
  });

  test('wrong roles, devices, teachers and bad input are refused', async () => {
    const a = await signIn('fxp-admin@demo.test');
    const link = (p, l, r = 'father') => a.call('linkGuardian', { orgId: ORG, parentUid: p, learnerUid: l, relationship: r });
    await rejectsWith(link('fxp-teacher', 'fxp-l1'), 'failed-precondition');
    await rejectsWith(link('fxp-parent', 'fxp-teacher'), 'failed-precondition');
    await rejectsWith(link('fxp-parent', 'fxp-device'), 'failed-precondition');
    await rejectsWith(link('fxp-parent', 'fxp-l1', 'uncle'), 'invalid-argument');
    const t = await signIn('fxp-teacher@demo.test');
    await rejectsWith(t.call('linkGuardian', { orgId: ORG, parentUid: 'fxp-parent', learnerUid: 'fxp-l1', relationship: 'mother' }), 'permission-denied');
  });
});

describe('updateMember', () => {
  test('admin renames a learner and the parent link follows; grade can be cleared', async () => {
    const a = await signIn('fxp-admin@demo.test');
    await a.call('linkGuardian', { orgId: ORG, parentUid: 'fxp-parent', learnerUid: 'fxp-l2', relationship: 'guardian', consentGiven: true });
    await a.call('updateMember', { orgId: ORG, uid: 'fxp-l2', displayName: 'Ayanda', grade: '' });
    const m = (await adb.doc(`orgs/${ORG}/members/fxp-l2`).get()).data();
    assert.equal(m.displayName, 'Ayanda');
    assert.equal(m.grade, undefined);
    assert.equal((await adb.doc(`orgs/${ORG}/guardianLinks/fxp-parent_fxp-l2`).get()).get('learnerDisplayName'), 'Ayanda');
  });

  test('suspend and reactivate', async () => {
    const a = await signIn('fxp-admin@demo.test');
    await a.call('updateMember', { orgId: ORG, uid: 'fxp-teacher2', status: 'suspended' });
    assert.equal((await adb.doc(`orgs/${ORG}/members/fxp-teacher2`).get()).get('status'), 'suspended');
    await a.call('updateMember', { orgId: ORG, uid: 'fxp-teacher2', status: 'active' });
    assert.equal((await adb.doc(`orgs/${ORG}/members/fxp-teacher2`).get()).get('status'), 'active');
    await rejectsWith(a.call('updateMember', { orgId: ORG, uid: 'fxp-teacher2', status: 'gone' }), 'invalid-argument');
  });

  test('nobody edits themself or the owner; only an owner edits an admin; teachers edit nobody', async () => {
    const a = await signIn('fxp-admin@demo.test');
    await rejectsWith(a.call('updateMember', { orgId: ORG, uid: 'fxp-admin', displayName: 'Me' }), 'permission-denied');
    await rejectsWith(a.call('updateMember', { orgId: ORG, uid: 'fxp-owner', status: 'suspended' }), 'permission-denied');
    await rejectsWith(a.call('updateMember', { orgId: ORG, uid: 'fxp-admin2', status: 'suspended' }), 'permission-denied');
    const o = await signIn('fxp-owner@demo.test');
    await o.call('updateMember', { orgId: ORG, uid: 'fxp-admin2', displayName: 'Second Admin' });
    const t = await signIn('fxp-teacher@demo.test');
    await rejectsWith(t.call('updateMember', { orgId: ORG, uid: 'fxp-l1', displayName: 'X' }), 'permission-denied');
  });
});
