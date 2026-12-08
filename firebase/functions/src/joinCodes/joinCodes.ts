/**
 * Class codes ("join codes"): learners open a course without a username or password.
 *
 *   createJoinCode  – admin, or a teacher of every listed course
 *   revokeJoinCode  – same people
 *   joinWithCode    – anyone signed in, including anonymous (no-login) sessions
 *
 * Two purposes:
 *   'learner' – a learner types it on their own device (optional first name).
 *   'device'  – a teacher types it once on a school PC/tablet; the device then opens the
 *               class's courses for whoever uses it, with no login and no personal data.
 *
 * Codes live at top-level joinCodes/{CODE} so they can be looked up by the code alone.
 * Clients cannot write there; staff of the organisation can read them (firestore.rules).
 */
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { audit, auditInTx } from '../lib/audit';
import { formatCode, generateCode, normalizeCode } from '../lib/codes';
import { db } from '../lib/db';
import { assertSignInAllowed } from '../lib/signin';
import {
  id, idList, int, optStr, requireAuth, requireCourseEditor, requireFullAccount, type MemberDoc,
} from '../lib/guards';

export interface JoinCodeDoc {
  orgId: string;
  courseIds: string[];
  role: 'learner';
  purpose?: 'learner' | 'device'; // missing = 'learner'
  label?: string;
  grade?: string;
  createdBy: string;
  createdAt: FirebaseFirestore.FieldValue | Timestamp;
  expiresAt: Timestamp;
  maxUses: number;
  uses: number;
  active: boolean;
}

const DAY_MS = 24 * 60 * 60 * 1000;

export const createJoinCode = onCall(async (req) => {
  const uid = requireFullAccount(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const orgId = id(data.orgId, 'orgId');
  const courseIds = idList(data.courseIds, 'courseIds', 1, 20);
  const label = optStr(data.label, 'label', 100);
  const grade = optStr(data.grade, 'grade', 20);
  const expiresInDays = int(data.expiresInDays, 'expiresInDays', 1, 365, 30);
  const maxUses = int(data.maxUses, 'maxUses', 1, 2000, 100);
  if (data.purpose !== undefined && data.purpose !== 'learner' && data.purpose !== 'device') {
    throw new HttpsError('invalid-argument', "purpose must be 'learner' or 'device'.");
  }
  const purpose: 'learner' | 'device' = data.purpose === 'device' ? 'device' : 'learner';

  await requireCourseEditor(orgId, uid, courseIds);
  for (const courseId of courseIds) {
    const c = await db.doc(`orgs/${orgId}/courses/${courseId}`).get();
    if (!c.exists) throw new HttpsError('not-found', `Course ${courseId} does not exist.`);
  }

  const expiresAt = Timestamp.fromMillis(Date.now() + expiresInDays * DAY_MS);
  const doc: JoinCodeDoc = {
    orgId, courseIds, role: 'learner', purpose,
    ...(label ? { label } : {}), ...(grade ? { grade } : {}),
    createdBy: uid, createdAt: FieldValue.serverTimestamp(), expiresAt, maxUses, uses: 0, active: true,
  };

  // create() fails if the code already exists, so a clash simply tries another code.
  for (let attempt = 0; attempt < 5; attempt++) {
    const code = generateCode();
    try {
      await db.doc(`joinCodes/${code}`).create(doc);
      await audit(orgId, { action: 'joinCode.create', actorUid: uid, details: { code, courseIds, maxUses, expiresInDays, purpose } });
      return { code, display: formatCode(code), expiresAt: expiresAt.toDate().toISOString(), maxUses, purpose };
    } catch (e: unknown) {
      if ((e as { code?: number }).code !== 6 /* ALREADY_EXISTS */) throw e;
    }
  }
  throw new HttpsError('internal', 'Could not create a unique code. Please try again.');
});

export const revokeJoinCode = onCall(async (req) => {
  const uid = requireFullAccount(req);
  const code = normalizeCode((req.data as Record<string, unknown> | undefined)?.code);
  if (!code) throw new HttpsError('invalid-argument', 'That is not a valid class code.');

  const ref = db.doc(`joinCodes/${code}`);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Class code not found.');
  const jc = snap.data() as JoinCodeDoc;

  await requireCourseEditor(jc.orgId, uid, jc.courseIds);
  await ref.update({ active: false, revokedBy: uid, revokedAt: FieldValue.serverTimestamp() });
  await audit(jc.orgId, { action: 'joinCode.revoke', actorUid: uid, details: { code } });
  return { revoked: true };
});

function cleanDisplayName(v: unknown, fallback: string): string {
  if (typeof v !== 'string') return fallback;
  // Letters, digits, spaces and a few name characters; collapse spaces; max 60.
  const s = v.replace(/[^\p{L}\p{N} .'-]/gu, '').replace(/\s+/g, ' ').trim().slice(0, 60);
  return s.length > 0 ? s : fallback;
}

export const joinWithCode = onCall(async (req) => {
  const uid = requireAuth(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const code = normalizeCode(data.code);
  if (!code) throw new HttpsError('invalid-argument', 'Check the code: it has 8 letters and numbers, like ABCD-EFGH.');
  const isAnonymous = req.auth?.token.firebase?.sign_in_provider === 'anonymous';

  return db.runTransaction(async (tx) => {
    // ----- reads (all before any write) -----
    const codeRef = db.doc(`joinCodes/${code}`);
    const codeSnap = await tx.get(codeRef);
    if (!codeSnap.exists) throw new HttpsError('not-found', 'That class code does not exist. Check it with your teacher.');
    const jc = codeSnap.data() as JoinCodeDoc;

    if (!jc.active) throw new HttpsError('failed-precondition', 'This class code has been switched off. Ask your teacher for a new one.');
    if (jc.expiresAt.toMillis() < Date.now()) throw new HttpsError('failed-precondition', 'This class code has expired. Ask your teacher for a new one.');

    const purpose = jc.purpose ?? 'learner';
    if (purpose === 'device' && !isAnonymous) {
      throw new HttpsError('failed-precondition', 'Device codes set up a classroom device. Use them on a device where nobody is signed in.');
    }
    const displayName = cleanDisplayName(data.displayName, purpose === 'device' ? 'Classroom device' : 'Learner');

    const orgSnap = await tx.get(db.doc(`orgs/${jc.orgId}`));
    if (!orgSnap.exists || orgSnap.get('status') !== 'active') {
      throw new HttpsError('failed-precondition', 'This organisation is not active.');
    }
    assertSignInAllowed(req, orgSnap.data());

    const memberRef = db.doc(`orgs/${jc.orgId}/members/${uid}`);
    const memberSnap = await tx.get(memberRef);
    const existing = memberSnap.data() as MemberDoc | undefined;
    if (existing?.status === 'suspended') throw new HttpsError('permission-denied', 'Your access to this organisation is suspended.');
    if (existing && existing.role !== 'learner') {
      throw new HttpsError('failed-precondition', 'Class codes are for learners. You are already a member here with another role.');
    }
    if (!existing && jc.uses >= jc.maxUses) {
      throw new HttpsError('resource-exhausted', 'This class code has been used the maximum number of times. Ask your teacher for a new one.');
    }

    const courseSnaps = await Promise.all(jc.courseIds.map((c) => tx.get(db.doc(`orgs/${jc.orgId}/courses/${c}`))));
    const enrollmentSnaps = await Promise.all(
      jc.courseIds.map((c) => tx.get(db.doc(`orgs/${jc.orgId}/enrollments/${c}_${uid}`))),
    );

    // ----- writes -----
    const now = FieldValue.serverTimestamp();
    if (!existing) {
      const member: MemberDoc & Record<string, unknown> = {
        uid, role: 'learner', status: 'active', displayName,
        // Devices hold no personal data. Schools: assume learners are minors; other orgs: adults.
        isMinor: purpose === 'device' ? false : orgSnap.get('type') === 'school',
        accountType: purpose === 'device' ? 'device' : isAnonymous ? 'anonymous' : 'full',
        joinedVia: `joinCode:${code}`,
        ...(jc.grade ? { grade: jc.grade } : {}),
        joinedAt: now, updatedAt: now,
      };
      tx.set(memberRef, member);
      tx.update(codeRef, { uses: FieldValue.increment(1) });
    } else if (existing.status === 'invited') {
      tx.update(memberRef, { status: 'active', updatedAt: now });
    }

    const joinedCourseIds: string[] = [];
    jc.courseIds.forEach((courseId, i) => {
      if (!courseSnaps[i].exists) return; // course deleted since the code was made
      joinedCourseIds.push(courseId);
      if (enrollmentSnaps[i].exists) return;
      tx.set(db.doc(`orgs/${jc.orgId}/enrollments/${courseId}_${uid}`), {
        courseId, learnerUid: uid, enrolledBy: jc.createdBy, enrolledAt: now,
      });
    });

    auditInTx(tx, jc.orgId, {
      action: existing ? 'joinCode.enrol' : 'joinCode.join',
      actorUid: uid, targetUid: uid, details: { code, purpose, courseIds: joinedCourseIds, anonymous: isAnonymous },
    });

    return { orgId: jc.orgId, courseIds: joinedCourseIds, newMember: !existing, purpose };
  });
});
