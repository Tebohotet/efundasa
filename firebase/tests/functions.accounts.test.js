// Step 3b Cloud Functions tests: invites, sign-in policy, student-number accounts, removeMember.
// Run with `npm run test:functions` (runs after functions.test.js, same emulators).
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
const ORG = 'fx-acc';     // slug fxacc, every sign-in method allowed
const POL = 'fx-pol';     // slug fxpol, only Microsoft + student number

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
  await user('fx-owner', 'fx-owner@demo.test');
  await user('fx-acc-admin', 'fx-acc-admin@demo.test');
  await user('fx-acc-admin2', 'fx-acc-admin2@demo.test');
  await user('fx-acc-teacher', 'fx-acc-teacher@demo.test');
  await user('fx-acc-learner', 'fx-acc-learner@demo.test');
  await user('fx-pol-admin', 'fx-pol-admin@demo.test');

  await adb.doc(`orgs/${ORG}`).set({ name: 'FX Accounts', slug: 'fxacc', type: 'school', status: 'active', ownerUid: 'fx-owner' });
  await adb.doc(`orgs/${POL}`).set({
    name: 'FX Policy', slug: 'fxpol', type: 'school', status: 'active', ownerUid: 'fx-pol-admin',
    settings: { auth: { methods: ['microsoft.com', 'studentNumber'] } },
  });
  await adb.doc('orgs/fx-noslug').set({ name: 'No slug', type: 'school', status: 'active', ownerUid: 'fx-owner' });

  await member(ORG, 'fx-owner', 'owner');
  await member(ORG, 'fx-acc-admin', 'admin');
  await member(ORG, 'fx-acc-admin2', 'admin');
  await member(ORG, 'fx-acc-teacher', 'teacher');
  await member(ORG, 'fx-acc-learner', 'learner', { isMinor: true });
  await member(POL, 'fx-pol-admin', 'admin');
  await member('fx-noslug', 'fx-acc-admin', 'admin');

  await adb.doc(`orgs/${ORG}/courses/eng12`).set({ title: 'English', status: 'published', teacherIds: ['fx-acc-teacher'], createdBy: 'fx-acc-teacher' });
  await adb.doc(`orgs/${POL}/courses/c1`).set({ title: 'c1', status: 'published', teacherIds: [], createdBy: 'x' });

  const later = Timestamp.fromMillis(Date.now() + 86400000);
  const jc = (code, org, courseIds, extra = {}) => adb.doc(`joinCodes/${code}`).set({
    orgId: org, courseIds, role: 'learner', createdBy: 'fx-acc-teacher', expiresAt: later,
    maxUses: 100, uses: 0, active: true, ...extra,
  });
  await jc('DEVACC22', ORG, ['eng12'], { purpose: 'device' });
  await jc('LRNACC22', ORG, ['eng12']);
  await jc('PLCDXXX2', POL, ['c1']);

  const inv = (code, extra) => adb.doc(`invites/${code}`).set({
    orgId: ORG, role: 'teacher', displayName: 'Seeded', isMinor: false, status: 'pending',
    createdBy: 'fx-acc-admin', expiresAt: later, ...extra,
  });
  await inv('XPRDNV22', { expiresAt: Timestamp.fromMillis(Date.now() - 1000) });
  await inv('RVKDNV22', { status: 'revoked' });
  await inv('PLCYNV22', { orgId: POL });
});

describe('createInvite', () => {
  test('admin invites a teacher; the code is saved as pending', async () => {
    const admin = await signIn('fx-acc-admin@demo.test');
    const r = await admin.call('createInvite', { orgId: ORG, role: 'teacher', displayName: 'Ms Dlamini', email: ' Dlamini@Demo.Test ' });
    assert.match(r.code, /^[A-HJ-NP-Z2-9]{8}$/);
    const saved = (await adb.doc(`invites/${r.code}`).get()).data();
    assert.equal(saved.status, 'pending');
    assert.equal(saved.email, 'dlamini@demo.test');
    assert.equal(saved.role, 'teacher');
  });

  test('only an owner may invite an admin', async () => {
    const admin = await signIn('fx-acc-admin@demo.test');
    await rejectsWith(admin.call('createInvite', { orgId: ORG, role: 'admin', displayName: 'X' }), 'permission-denied');
    const owner = await signIn('fx-owner@demo.test');
    await owner.call('createInvite', { orgId: ORG, role: 'admin', displayName: 'X' });
  });

  test('teachers, anonymous sessions and bad input are refused', async () => {
    const teacher = await signIn('fx-acc-teacher@demo.test');
    await rejectsWith(teacher.call('createInvite', { orgId: ORG, role: 'learner', displayName: 'X' }), 'permission-denied');
    const a = await anon();
    await rejectsWith(a.call('createInvite', { orgId: ORG, role: 'learner', displayName: 'X' }), 'permission-denied');
    const admin = await signIn('fx-acc-admin@demo.test');
    await rejectsWith(admin.call('createInvite', { orgId: ORG, role: 'owner', displayName: 'X' }), 'invalid-argument');
    await rejectsWith(admin.call('createInvite', { orgId: ORG, role: 'learner', displayName: 'X', phone: '123' }), 'invalid-argument');
    await rejectsWith(admin.call('createInvite', {
      orgId: ORG, role: 'teacher', displayName: 'X', guardianOf: { learnerUid: 'fx-acc-learner', relationship: 'mother' },
    }), 'invalid-argument');
    await rejectsWith(admin.call('createInvite', {
      orgId: ORG, role: 'parent', displayName: 'X', guardianOf: { learnerUid: 'fx-acc-teacher', relationship: 'mother' },
    }), 'not-found');
  });
});

describe('acceptInvite (typed code)', () => {
  test('a new person joins with the invited role, once', async () => {
    const admin = await signIn('fx-acc-admin@demo.test');
    const { code } = await admin.call('createInvite', { orgId: ORG, role: 'teacher', displayName: 'Mr Khumalo', grade: '10' });
    const p = await newPerson();
    const r = await p.c.call('acceptInvite', { code: `${code.slice(0, 4)}-${code.slice(4).toLowerCase()}` });
    assert.deepEqual(r, { orgId: ORG, role: 'teacher', alreadyMember: false });
    const m = (await adb.doc(`orgs/${ORG}/members/${p.uid}`).get()).data();
    assert.equal(m.role, 'teacher');
    assert.equal(m.accountType, 'full');
    assert.equal(m.joinedVia, `invite:${code}`);
    assert.equal(m.grade, '10');
    const other = await newPerson();
    await rejectsWith(other.c.call('acceptInvite', { code }), 'failed-precondition');
  });

  test('expired, revoked, unknown and malformed codes are refused', async () => {
    const p = await newPerson();
    await rejectsWith(p.c.call('acceptInvite', { code: 'XPRDNV22' }), 'failed-precondition');
    await rejectsWith(p.c.call('acceptInvite', { code: 'RVKDNV22' }), 'failed-precondition');
    await rejectsWith(p.c.call('acceptInvite', { code: 'ZZZZZZZ2' }), 'not-found');
    await rejectsWith(p.c.call('acceptInvite', { code: 'hello' }), 'invalid-argument');
  });

  test('a parent invite links the parent to the learner', async () => {
    const admin = await signIn('fx-acc-admin@demo.test');
    const { code } = await admin.call('createInvite', {
      orgId: ORG, role: 'parent', displayName: 'Mrs Learner',
      guardianOf: { learnerUid: 'fx-acc-learner', relationship: 'mother', consentGiven: true },
    });
    const p = await newPerson();
    await p.c.call('acceptInvite', { code });
    const link = (await adb.doc(`orgs/${ORG}/guardianLinks/${p.uid}_fx-acc-learner`).get()).data();
    assert.equal(link.parentUid, p.uid);
    assert.equal(link.learnerDisplayName, 'fx-acc-learner');
    assert.equal(link.consentGiven, true);
  });

  test('revokeInvite stops a pending invite', async () => {
    const admin = await signIn('fx-acc-admin@demo.test');
    const { code } = await admin.call('createInvite', { orgId: ORG, role: 'learner', displayName: 'Thabo' });
    const teacher = await signIn('fx-acc-teacher@demo.test');
    await rejectsWith(teacher.call('revokeInvite', { code }), 'permission-denied');
    await admin.call('revokeInvite', { code });
    const p = await newPerson();
    await rejectsWith(p.c.call('acceptInvite', { code }), 'failed-precondition');
  });
});

describe('acceptMyInvites (automatic, by verified email)', () => {
  test('a verified email picks up its invite; an unverified one does not', async () => {
    const admin = await signIn('fx-acc-admin@demo.test');
    const verified = `auto-v-${Date.now()}@demo.test`;
    const unverified = `auto-u-${Date.now()}@demo.test`;
    await admin.call('createInvite', { orgId: ORG, role: 'learner', displayName: 'V', email: verified });
    await admin.call('createInvite', { orgId: ORG, role: 'learner', displayName: 'U', email: unverified });

    const v = await newPerson({ email: verified, verified: true });
    const rv = await v.c.call('acceptMyInvites', {});
    assert.equal(rv.joined.length, 1);
    assert.equal((await adb.doc(`orgs/${ORG}/members/${v.uid}`).get()).get('role'), 'learner');

    const u = await newPerson({ email: unverified, verified: false });
    const ru = await u.c.call('acceptMyInvites', {});
    assert.equal(ru.joined.length, 0);
    assert.equal((await adb.doc(`orgs/${ORG}/members/${u.uid}`).get()).exists, false);
  });
});

describe('sign-in policy per organisation', () => {
  test('email+password is refused where only Microsoft and student numbers are allowed', async () => {
    const p = await newPerson();
    await rejectsWith(p.c.call('acceptInvite', { code: 'PLCYNV22' }), 'failed-precondition');
    await rejectsWith(p.c.call('joinWithCode', { code: 'PLCDXXX2' }), 'failed-precondition');
  });

  test('class codes are refused when the organisation turned them off', async () => {
    const a = await anon();
    await rejectsWith(a.call('joinWithCode', { code: 'PLCDXXX2' }), 'failed-precondition');
  });
});

describe('student-number accounts', () => {
  test('admin creates one; the learner signs in with student number + temporary password', async () => {
    const admin = await signIn('fx-acc-admin@demo.test');
    const sn = `S${Date.now()}`;
    const r = await admin.call('createManagedLearner', {
      orgId: ORG, studentNumber: sn, displayName: 'Lerato M', grade: '8', courseIds: ['eng12'],
    });
    assert.equal(r.schoolCode, 'fxacc');
    assert.ok(r.temporaryPassword.length >= 10);
    const m = (await adb.doc(`orgs/${ORG}/members/${r.uid}`).get()).data();
    assert.equal(m.accountType, 'managed');
    assert.equal(m.studentNumber, sn);
    assert.equal(m.isMinor, true);
    assert.ok((await adb.doc(`orgs/${ORG}/enrollments/eng12_${r.uid}`).get()).exists);

    const email = `${sn.toLowerCase()}.fxacc@students.efundasa.com`;
    await signIn(email, r.temporaryPassword);
    await rejectsWith(admin.call('createManagedLearner', { orgId: ORG, studentNumber: sn, displayName: 'Again' }), 'already-exists');

    const reset = await admin.call('resetManagedPassword', { orgId: ORG, learnerUid: r.uid });
    assert.notEqual(reset.temporaryPassword, r.temporaryPassword);
    await assert.rejects(signIn(email, r.temporaryPassword));
    await signIn(email, reset.temporaryPassword);
  });

  test('student-number accounts are allowed by a policy that lists studentNumber', async () => {
    const admin = await signIn('fx-pol-admin@demo.test');
    const r = await admin.call('createManagedLearner', { orgId: POL, studentNumber: `P${Date.now()}`, displayName: 'Sipho' });
    assert.equal(r.schoolCode, 'fxpol');
  });

  test('teachers cannot create them; organisations without a slug cannot either', async () => {
    const teacher = await signIn('fx-acc-teacher@demo.test');
    await rejectsWith(teacher.call('createManagedLearner', { orgId: ORG, studentNumber: 'T1', displayName: 'X' }), 'permission-denied');
    const admin = await signIn('fx-acc-admin@demo.test');
    await rejectsWith(admin.call('createManagedLearner', { orgId: 'fx-noslug', studentNumber: 'T1', displayName: 'X' }), 'failed-precondition');
    await rejectsWith(admin.call('createManagedLearner', { orgId: ORG, studentNumber: 'has space', displayName: 'X' }), 'invalid-argument');
    await rejectsWith(admin.call('resetManagedPassword', { orgId: ORG, learnerUid: 'fx-acc-learner' }), 'not-found');
  });
});

describe('removeMember', () => {
  test('a classroom device removes itself: membership, enrolments and login are deleted', async () => {
    const d = await anon();
    await d.call('joinWithCode', { code: 'DEVACC22' });
    const uid = d.auth.currentUser.uid;
    assert.ok((await adb.doc(`orgs/${ORG}/enrollments/eng12_${uid}`).get()).exists);
    const r = await d.call('removeMember', { orgId: ORG });
    assert.deepEqual(r, { removed: true, authDeleted: true });
    assert.equal((await adb.doc(`orgs/${ORG}/members/${uid}`).get()).exists, false);
    assert.equal((await adb.doc(`orgs/${ORG}/enrollments/eng12_${uid}`).get()).exists, false);
    await assert.rejects(aauth.getUser(uid));
  });

  test('a person with a full account cannot remove themselves', async () => {
    const p = await newPerson();
    await p.c.call('joinWithCode', { code: 'LRNACC22' });
    await rejectsWith(p.c.call('removeMember', { orgId: ORG }), 'permission-denied');
  });

  test('admin removes a learner but keeps their full login; parent links go too', async () => {
    const p = await newPerson();
    await p.c.call('joinWithCode', { code: 'LRNACC22' });
    await adb.doc(`orgs/${ORG}/guardianLinks/someparent_${p.uid}`).set({ parentUid: 'someparent', learnerUid: p.uid });
    const admin = await signIn('fx-acc-admin@demo.test');
    const r = await admin.call('removeMember', { orgId: ORG, uid: p.uid });
    assert.deepEqual(r, { removed: true, authDeleted: false });
    assert.equal((await adb.doc(`orgs/${ORG}/guardianLinks/someparent_${p.uid}`).get()).exists, false);
    await aauth.getUser(p.uid); // still exists
  });

  test('only an owner removes an admin; nobody removes the owner; teachers remove nobody', async () => {
    const admin = await signIn('fx-acc-admin@demo.test');
    await rejectsWith(admin.call('removeMember', { orgId: ORG, uid: 'fx-acc-admin2' }), 'permission-denied');
    await rejectsWith(admin.call('removeMember', { orgId: ORG, uid: 'fx-owner' }), 'permission-denied');
    const teacher = await signIn('fx-acc-teacher@demo.test');
    await rejectsWith(teacher.call('removeMember', { orgId: ORG, uid: 'fx-acc-learner' }), 'permission-denied');
    const owner = await signIn('fx-owner@demo.test');
    await owner.call('removeMember', { orgId: ORG, uid: 'fx-acc-admin2' });
    assert.equal((await adb.doc(`orgs/${ORG}/members/fx-acc-admin2`).get()).exists, false);
  });
});
