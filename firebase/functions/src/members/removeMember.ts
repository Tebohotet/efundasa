/**
 * removeMember: takes a person (or classroom device) out of an organisation.
 *
 *   - An owner/admin removes someone else (only an owner may remove an admin; the owner can't be removed here).
 *   - Anyone with a no-login account (device or anonymous class-code session) may remove themselves,
 *     e.g. a teacher taking a tablet out of a class, or a learner signing out of a code session.
 *
 * Deletes the membership, the person's enrolments and guardian links in that organisation.
 * Progress records are kept (school records); see docs/security-and-popia.md.
 * Device, anonymous and student-number logins belong to the organisation only, so if they have no
 * other memberships left, the Auth account is deleted too.
 */
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { audit } from '../lib/audit';
import { adminAuth, db } from '../lib/db';
import { id, requireAuth, requireMember, type MemberDoc } from '../lib/guards';

const NO_LOGIN_TYPES = ['device', 'anonymous'];
const ORG_OWNED_TYPES = ['device', 'anonymous', 'managed'];

export const removeMember = onCall(async (req) => {
  const uid = requireAuth(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const orgId = id(data.orgId, 'orgId');
  const targetUid = data.uid === undefined ? uid : id(data.uid, 'uid');

  const memberRef = db.doc(`orgs/${orgId}/members/${targetUid}`);
  const target = (await memberRef.get()).data() as MemberDoc | undefined;
  if (!target) throw new HttpsError('not-found', 'That person is not in this organisation.');

  if (targetUid === uid) {
    if (!NO_LOGIN_TYPES.includes(target.accountType ?? 'full')) {
      throw new HttpsError('permission-denied', 'Ask an administrator to remove you from this organisation.');
    }
  } else {
    await requireMember(orgId, uid, target.role === 'admin' ? ['owner'] : ['owner', 'admin']);
    if (target.role === 'owner') throw new HttpsError('permission-denied', 'The owner cannot be removed.');
  }

  // Collect everything to delete (Firestore batches hold up to 500 writes).
  const refs = [memberRef];
  const enrolments = await db.collection(`orgs/${orgId}/enrollments`).where('learnerUid', '==', targetUid).get();
  enrolments.docs.forEach((d) => refs.push(d.ref));
  const asParent = await db.collection(`orgs/${orgId}/guardianLinks`).where('parentUid', '==', targetUid).get();
  const asLearner = await db.collection(`orgs/${orgId}/guardianLinks`).where('learnerUid', '==', targetUid).get();
  [...asParent.docs, ...asLearner.docs].forEach((d) => refs.push(d.ref));

  for (let i = 0; i < refs.length; i += 450) {
    const batch = db.batch();
    refs.slice(i, i + 450).forEach((r) => batch.delete(r));
    await batch.commit();
  }

  let authDeleted = false;
  if (ORG_OWNED_TYPES.includes(target.accountType ?? 'full')) {
    const others = await db.collectionGroup('members').where('uid', '==', targetUid).limit(1).get();
    if (others.empty) {
      await adminAuth.deleteUser(targetUid).catch(() => undefined);
      authDeleted = true;
    }
  }

  await audit(orgId, {
    action: 'member.remove', actorUid: uid, targetUid,
    details: { role: target.role, accountType: target.accountType ?? 'full', self: targetUid === uid, authDeleted },
  });
  return { removed: true, authDeleted };
});
