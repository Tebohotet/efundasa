/**
 * Managing people inside an organisation (Step 3c). Every change is checked here and written to the
 * audit log, so the school can always see who enrolled, linked, renamed or suspended whom.
 *
 *   setEnrollments – add/remove learners on one course (admins, or teachers of that course)
 *   linkGuardian   – link an existing parent to an existing learner, with consent (admins)
 *   unlinkGuardian – remove that link (admins)
 *   updateMember   – edit name / grade, suspend or reactivate (admins; owners for admins)
 */
import { FieldValue } from 'firebase-admin/firestore';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { audit } from '../lib/audit';
import { db } from '../lib/db';
import { id, idList, optStr, requireCourseEditor, requireFullAccount, requireMember, str, type MemberDoc } from '../lib/guards';
import { bool } from '../lib/validate';

const RELATIONSHIPS = ['mother', 'father', 'guardian', 'other'];
const MAX_PER_CALL = 200;

const memberRef = (orgId: string, uid: string) => db.doc(`orgs/${orgId}/members/${uid}`);

async function getMember(orgId: string, uid: string): Promise<MemberDoc | undefined> {
  return (await memberRef(orgId, uid).get()).data() as MemberDoc | undefined;
}

// ---------------- enrolments ----------------

export const setEnrollments = onCall(async (req) => {
  const uid = requireFullAccount(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const orgId = id(data.orgId, 'orgId');
  const courseId = id(data.courseId, 'courseId');
  const add = data.add === undefined ? [] : idList(data.add, 'add', 0, MAX_PER_CALL);
  const remove = data.remove === undefined ? [] : idList(data.remove, 'remove', 0, MAX_PER_CALL);
  if (add.length + remove.length === 0) throw new HttpsError('invalid-argument', 'Nothing to change.');
  if (add.some((u) => remove.includes(u))) throw new HttpsError('invalid-argument', 'A learner cannot be added and removed at once.');

  await requireCourseEditor(orgId, uid, [courseId]);
  if (!(await db.doc(`orgs/${orgId}/courses/${courseId}`).get()).exists) {
    throw new HttpsError('not-found', 'That course does not exist.');
  }

  // Only active learners of this organisation can be enrolled.
  const learnerSnaps = add.length ? await db.getAll(...add.map((u) => memberRef(orgId, u))) : [];
  const notLearners = learnerSnaps
    .filter((s) => !s.exists || s.get('role') !== 'learner' || s.get('status') !== 'active')
    .map((s) => s.id);
  if (notLearners.length) {
    throw new HttpsError('failed-precondition', `Not active learners in this organisation: ${notLearners.join(', ')}`);
  }

  const batch = db.batch();
  const now = FieldValue.serverTimestamp();
  for (const learnerUid of add) {
    batch.set(db.doc(`orgs/${orgId}/enrollments/${courseId}_${learnerUid}`), {
      courseId, learnerUid, enrolledBy: uid, enrolledAt: now,
    });
  }
  for (const learnerUid of remove) batch.delete(db.doc(`orgs/${orgId}/enrollments/${courseId}_${learnerUid}`));
  await batch.commit();

  await audit(orgId, { action: 'enrollment.set', actorUid: uid, details: { courseId, added: add, removed: remove } });
  return { added: add.length, removed: remove.length };
});

// ---------------- parents ----------------

export const linkGuardian = onCall(async (req) => {
  const uid = requireFullAccount(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const orgId = id(data.orgId, 'orgId');
  const parentUid = id(data.parentUid, 'parentUid');
  const learnerUid = id(data.learnerUid, 'learnerUid');
  const relationship = String(data.relationship ?? '');
  if (!RELATIONSHIPS.includes(relationship)) {
    throw new HttpsError('invalid-argument', `relationship must be one of: ${RELATIONSHIPS.join(', ')}.`);
  }
  const consentGiven = bool(data.consentGiven, 'consentGiven', false);
  await requireMember(orgId, uid, ['owner', 'admin']);

  const [parent, learner] = await Promise.all([getMember(orgId, parentUid), getMember(orgId, learnerUid)]);
  if (parent?.role !== 'parent') throw new HttpsError('failed-precondition', 'The first person must be a parent in this organisation.');
  if (learner?.role !== 'learner') throw new HttpsError('failed-precondition', 'The second person must be a learner in this organisation.');
  if (learner.accountType === 'device') throw new HttpsError('failed-precondition', 'A classroom device cannot have a parent.');

  const now = FieldValue.serverTimestamp();
  await db.doc(`orgs/${orgId}/guardianLinks/${parentUid}_${learnerUid}`).set({
    parentUid, learnerUid, learnerDisplayName: learner.displayName, relationship, consentGiven,
    consentRecordedBy: uid, consentRecordedAt: now, createdAt: now,
  });
  await audit(orgId, { action: 'guardian.link', actorUid: uid, targetUid: learnerUid, details: { parentUid, relationship, consentGiven } });
  return { linked: true };
});

export const unlinkGuardian = onCall(async (req) => {
  const uid = requireFullAccount(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const orgId = id(data.orgId, 'orgId');
  const parentUid = id(data.parentUid, 'parentUid');
  const learnerUid = id(data.learnerUid, 'learnerUid');
  await requireMember(orgId, uid, ['owner', 'admin']);
  const ref = db.doc(`orgs/${orgId}/guardianLinks/${parentUid}_${learnerUid}`);
  if (!(await ref.get()).exists) throw new HttpsError('not-found', 'That parent is not linked to that learner.');
  await ref.delete();
  await audit(orgId, { action: 'guardian.unlink', actorUid: uid, targetUid: learnerUid, details: { parentUid } });
  return { unlinked: true };
});

// ---------------- edit / suspend ----------------

export const updateMember = onCall(async (req) => {
  const uid = requireFullAccount(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const orgId = id(data.orgId, 'orgId');
  const targetUid = id(data.uid, 'uid');
  if (targetUid === uid) throw new HttpsError('permission-denied', 'Ask another administrator to change your own record.');

  const target = await getMember(orgId, targetUid);
  if (!target) throw new HttpsError('not-found', 'That person is not in this organisation.');
  if (target.role === 'owner') throw new HttpsError('permission-denied', 'The owner can only be changed by eFundaSA support.');
  await requireMember(orgId, uid, target.role === 'admin' ? ['owner'] : ['owner', 'admin']);

  const changes: Record<string, unknown> = {};
  if (data.displayName !== undefined) changes.displayName = str(data.displayName, 'displayName', 1, 100);
  if (data.grade !== undefined) {
    const grade = optStr(data.grade, 'grade', 20);
    changes.grade = grade ? grade : FieldValue.delete();
  }
  if (data.status !== undefined) {
    if (data.status !== 'active' && data.status !== 'suspended') {
      throw new HttpsError('invalid-argument', 'status must be active or suspended.');
    }
    changes.status = data.status;
  }
  if (Object.keys(changes).length === 0) throw new HttpsError('invalid-argument', 'Nothing to change.');

  const batch = db.batch();
  batch.update(memberRef(orgId, targetUid), { ...changes, updatedAt: FieldValue.serverTimestamp() });
  // Parents see their child's name from the link, so keep it in step.
  if (typeof changes.displayName === 'string' && target.role === 'learner') {
    const links = await db.collection(`orgs/${orgId}/guardianLinks`).where('learnerUid', '==', targetUid).get();
    links.docs.forEach((d) => batch.update(d.ref, { learnerDisplayName: changes.displayName }));
  }
  await batch.commit();

  await audit(orgId, {
    action: 'member.update', actorUid: uid, targetUid,
    details: { fields: Object.keys(changes), ...(changes.status ? { status: changes.status } : {}) },
  });
  return { updated: true };
});
