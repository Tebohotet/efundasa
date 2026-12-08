/**
 * Student-number accounts ("managed" accounts): for schools whose learners have no email.
 *
 *   createManagedLearner  – admin makes the account; the temporary password is returned ONCE
 *   resetManagedPassword  – admin sets a new temporary password
 *
 * The learner signs in with: school code (the organisation's slug) + student number + password.
 * Behind the scenes that is an email/password account with a made-up address that never gets mail:
 *   {studentNumber}.{slug}@students.efundasa.com
 */
import { FieldValue } from 'firebase-admin/firestore';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { audit } from '../lib/audit';
import { adminAuth, db } from '../lib/db';
import { id, idList, optStr, requireFullAccount, requireMember, str, type MemberDoc } from '../lib/guards';
import { policyOf, studentEmail } from '../lib/signin';
import { bool, studentNumber as checkStudentNumber, temporaryPassword } from '../lib/validate';

const SLUG = /^[a-z0-9-]{2,40}$/;

async function loadOrgForStudents(orgId: string): Promise<{ slug: string; type: string }> {
  const org = await db.doc(`orgs/${orgId}`).get();
  if (!org.exists || org.get('status') !== 'active') throw new HttpsError('failed-precondition', 'This organisation is not active.');
  const slug = String(org.get('slug') ?? '');
  if (!SLUG.test(slug)) {
    throw new HttpsError('failed-precondition', 'This organisation needs a school code (slug) before it can make student-number accounts.');
  }
  const policy = policyOf(org.data());
  if (policy.methods.length > 0 && !policy.methods.includes('studentNumber')) {
    throw new HttpsError('failed-precondition', 'Turn on "Student number" in the sign-in settings first.');
  }
  return { slug, type: String(org.get('type') ?? '') };
}

export const createManagedLearner = onCall(async (req) => {
  const uid = requireFullAccount(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const orgId = id(data.orgId, 'orgId');
  await requireMember(orgId, uid, ['owner', 'admin']);

  const sn = checkStudentNumber(data.studentNumber);
  const displayName = str(data.displayName, 'displayName', 1, 100);
  const grade = optStr(data.grade, 'grade', 20);
  const courseIds = data.courseIds === undefined ? [] : idList(data.courseIds, 'courseIds', 0, 20);
  const { slug, type } = await loadOrgForStudents(orgId);
  const isMinor = bool(data.isMinor, 'isMinor', type === 'school');

  for (const courseId of courseIds) {
    const c = await db.doc(`orgs/${orgId}/courses/${courseId}`).get();
    if (!c.exists) throw new HttpsError('not-found', `Course ${courseId} does not exist.`);
  }

  const email = studentEmail(sn, slug);
  const password = temporaryPassword();
  let newUid: string;
  try {
    const user = await adminAuth.createUser({ email, password, displayName, emailVerified: false });
    newUid = user.uid;
  } catch (e: unknown) {
    if ((e as { code?: string }).code === 'auth/email-already-exists') {
      throw new HttpsError('already-exists', `Student number ${sn} already has an account. Use "Reset password" instead.`);
    }
    throw e;
  }

  try {
    const batch = db.batch();
    const now = FieldValue.serverTimestamp();
    const member: MemberDoc & Record<string, unknown> = {
      uid: newUid, role: 'learner', status: 'active', displayName, isMinor,
      accountType: 'managed', joinedVia: 'studentNumber', studentNumber: sn,
      ...(grade ? { grade } : {}), joinedAt: now, updatedAt: now,
    };
    batch.set(db.doc(`orgs/${orgId}/members/${newUid}`), member);
    for (const courseId of courseIds) {
      batch.set(db.doc(`orgs/${orgId}/enrollments/${courseId}_${newUid}`), {
        courseId, learnerUid: newUid, enrolledBy: uid, enrolledAt: now,
      });
    }
    await batch.commit();
  } catch (e) {
    await adminAuth.deleteUser(newUid).catch(() => undefined); // don't leave an orphan login behind
    throw e;
  }

  await audit(orgId, { action: 'managed.create', actorUid: uid, targetUid: newUid, details: { courseIds } });
  // The password is shown to the admin once and never stored by eFundaSA.
  return { uid: newUid, schoolCode: slug, studentNumber: sn, temporaryPassword: password };
});

export const resetManagedPassword = onCall(async (req) => {
  const uid = requireFullAccount(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const orgId = id(data.orgId, 'orgId');
  const learnerUid = id(data.learnerUid, 'learnerUid');
  await requireMember(orgId, uid, ['owner', 'admin']);

  const m = (await db.doc(`orgs/${orgId}/members/${learnerUid}`).get()).data() as (MemberDoc & { studentNumber?: string }) | undefined;
  if (!m || m.accountType !== 'managed') throw new HttpsError('not-found', 'That is not a student-number account in this organisation.');

  const password = temporaryPassword();
  await adminAuth.updateUser(learnerUid, { password });
  await adminAuth.revokeRefreshTokens(learnerUid); // signs the learner out everywhere
  await audit(orgId, { action: 'managed.resetPassword', actorUid: uid, targetUid: learnerUid });
  const { slug } = await loadOrgForStudents(orgId).catch(() => ({ slug: '' }));
  return { schoolCode: slug, studentNumber: m.studentNumber ?? '', temporaryPassword: password };
});
