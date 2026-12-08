/**
 * Invites: an admin adds a person (teacher, learner, parent, admin) before they have signed in.
 *
 *   createInvite     – admin (only an owner may invite an admin)
 *   revokeInvite     – admin
 *   acceptInvite     – the person types the invite code after signing in with ANY allowed method
 *   acceptMyInvites  – automatic: matches pending invites to the caller's VERIFIED email or phone
 *
 * Invites live at top-level invites/{CODE} (code = 8 characters, like class codes).
 * Clients cannot write there; admins of the organisation can read them (firestore.rules).
 */
import { FieldValue, Timestamp, type DocumentReference, type Transaction } from 'firebase-admin/firestore';
import { HttpsError, onCall, type CallableRequest } from 'firebase-functions/v2/https';
import { audit, auditInTx } from '../lib/audit';
import { formatCode, generateCode, normalizeCode } from '../lib/codes';
import { db } from '../lib/db';
import { id, int, optStr, requireFullAccount, requireMember, str, type MemberDoc, type Role } from '../lib/guards';
import { assertSignInAllowed } from '../lib/signin';
import { bool, optEmail, optPhone } from '../lib/validate';

const INVITABLE_ROLES: Role[] = ['admin', 'teacher', 'learner', 'parent'];
const RELATIONSHIPS = ['mother', 'father', 'guardian', 'other'];
const DAY_MS = 24 * 60 * 60 * 1000;

export interface InviteDoc {
  orgId: string;
  role: Role;
  displayName: string;
  email?: string;
  phone?: string;
  isMinor: boolean;
  grade?: string;
  guardianOf?: { learnerUid: string; relationship: string; consentGiven: boolean };
  status: 'pending' | 'accepted' | 'revoked';
  createdBy: string;
  createdAt: FirebaseFirestore.FieldValue | Timestamp;
  expiresAt: Timestamp;
  acceptedBy?: string;
}

export const createInvite = onCall(async (req) => {
  const uid = requireFullAccount(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const orgId = id(data.orgId, 'orgId');
  const role = data.role as Role;
  if (!INVITABLE_ROLES.includes(role)) {
    throw new HttpsError('invalid-argument', `role must be one of: ${INVITABLE_ROLES.join(', ')}.`);
  }
  await requireMember(orgId, uid, role === 'admin' ? ['owner'] : ['owner', 'admin']);

  const displayName = str(data.displayName, 'displayName', 1, 100);
  const email = optEmail(data.email);
  const phone = optPhone(data.phone);
  const isMinor = bool(data.isMinor, 'isMinor', false);
  const grade = optStr(data.grade, 'grade', 20);
  const expiresInDays = int(data.expiresInDays, 'expiresInDays', 1, 90, 30);

  let guardianOf: InviteDoc['guardianOf'];
  if (data.guardianOf !== undefined && data.guardianOf !== null) {
    if (role !== 'parent') throw new HttpsError('invalid-argument', 'Only parent invites can be linked to a learner.');
    const g = data.guardianOf as Record<string, unknown>;
    const learnerUid = id(g.learnerUid, 'guardianOf.learnerUid');
    const relationship = String(g.relationship ?? '');
    if (!RELATIONSHIPS.includes(relationship)) {
      throw new HttpsError('invalid-argument', `relationship must be one of: ${RELATIONSHIPS.join(', ')}.`);
    }
    const consentGiven = bool(g.consentGiven, 'guardianOf.consentGiven', false);
    const learner = await db.doc(`orgs/${orgId}/members/${learnerUid}`).get();
    if (!learner.exists || learner.get('role') !== 'learner') {
      throw new HttpsError('not-found', 'That learner is not in this organisation.');
    }
    guardianOf = { learnerUid, relationship, consentGiven };
  }

  const expiresAt = Timestamp.fromMillis(Date.now() + expiresInDays * DAY_MS);
  const invite: InviteDoc = {
    orgId, role, displayName, isMinor, status: 'pending', createdBy: uid,
    createdAt: FieldValue.serverTimestamp(), expiresAt,
    ...(email ? { email } : {}), ...(phone ? { phone } : {}), ...(grade ? { grade } : {}),
    ...(guardianOf ? { guardianOf } : {}),
  };

  for (let attempt = 0; attempt < 5; attempt++) {
    const code = generateCode();
    try {
      await db.doc(`invites/${code}`).create(invite);
      await audit(orgId, { action: 'invite.create', actorUid: uid, details: { code, role, hasEmail: !!email, hasPhone: !!phone } });
      return { code, display: formatCode(code), expiresAt: expiresAt.toDate().toISOString() };
    } catch (e: unknown) {
      if ((e as { code?: number }).code !== 6 /* ALREADY_EXISTS */) throw e;
    }
  }
  throw new HttpsError('internal', 'Could not create a unique invite code. Please try again.');
});

export const revokeInvite = onCall(async (req) => {
  const uid = requireFullAccount(req);
  const code = normalizeCode((req.data as Record<string, unknown> | undefined)?.code);
  if (!code) throw new HttpsError('invalid-argument', 'That is not a valid invite code.');
  const ref = db.doc(`invites/${code}`);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Invite not found.');
  const inv = snap.data() as InviteDoc;
  await requireMember(inv.orgId, uid, inv.role === 'admin' ? ['owner'] : ['owner', 'admin']);
  if (inv.status !== 'pending') throw new HttpsError('failed-precondition', 'This invite is no longer pending.');
  await ref.update({ status: 'revoked', revokedBy: uid, revokedAt: FieldValue.serverTimestamp() });
  await audit(inv.orgId, { action: 'invite.revoke', actorUid: uid, details: { code } });
  return { revoked: true };
});

/**
 * Accepts one invite inside a transaction. Re-checks everything, because the invite may have
 * changed since it was found. Returns what happened.
 */
async function acceptInTx(
  tx: Transaction, req: CallableRequest<unknown>, uid: string, ref: DocumentReference,
): Promise<{ orgId: string; role: Role; alreadyMember: boolean }> {
  const snap = await tx.get(ref);
  if (!snap.exists) throw new HttpsError('not-found', 'That invite code does not exist.');
  const inv = snap.data() as InviteDoc;
  if (inv.status === 'accepted') throw new HttpsError('failed-precondition', 'This invite has already been used.');
  if (inv.status === 'revoked') throw new HttpsError('failed-precondition', 'This invite was cancelled. Ask for a new one.');
  if (inv.expiresAt.toMillis() < Date.now()) throw new HttpsError('failed-precondition', 'This invite has expired. Ask for a new one.');

  const orgSnap = await tx.get(db.doc(`orgs/${inv.orgId}`));
  if (!orgSnap.exists || orgSnap.get('status') !== 'active') {
    throw new HttpsError('failed-precondition', 'This organisation is not active.');
  }
  assertSignInAllowed(req, orgSnap.data());

  const memberRef = db.doc(`orgs/${inv.orgId}/members/${uid}`);
  const memberSnap = await tx.get(memberRef);
  const existing = memberSnap.data() as MemberDoc | undefined;
  if (existing?.status === 'suspended') throw new HttpsError('permission-denied', 'Your access to this organisation is suspended.');

  let learner: MemberDoc | undefined;
  if (inv.guardianOf) {
    learner = (await tx.get(db.doc(`orgs/${inv.orgId}/members/${inv.guardianOf.learnerUid}`))).data() as MemberDoc | undefined;
  }

  // ----- writes -----
  const now = FieldValue.serverTimestamp();
  if (!existing) {
    tx.set(memberRef, {
      uid, role: inv.role, status: 'active', displayName: inv.displayName, isMinor: inv.isMinor,
      accountType: 'full', joinedVia: `invite:${ref.id}`,
      ...(inv.grade ? { grade: inv.grade } : {}), joinedAt: now, updatedAt: now,
    });
  }
  // Link a parent to their child only if both really are parent and learner.
  const parentRole = existing ? existing.role : inv.role;
  if (inv.guardianOf && learner?.role === 'learner' && parentRole === 'parent') {
    tx.set(db.doc(`orgs/${inv.orgId}/guardianLinks/${uid}_${inv.guardianOf.learnerUid}`), {
      parentUid: uid, learnerUid: inv.guardianOf.learnerUid, learnerDisplayName: learner.displayName,
      relationship: inv.guardianOf.relationship, consentGiven: inv.guardianOf.consentGiven,
      consentRecordedBy: inv.createdBy, consentRecordedAt: now, createdAt: now,
    });
  }
  tx.update(ref, { status: 'accepted', acceptedBy: uid, acceptedAt: now });
  auditInTx(tx, inv.orgId, {
    action: 'invite.accept', actorUid: uid, targetUid: uid,
    details: { code: ref.id, role: inv.role, alreadyMember: !!existing },
  });
  return { orgId: inv.orgId, role: existing ? existing.role : inv.role, alreadyMember: !!existing };
}

/** The person types the code they were sent (email, WhatsApp, printed letter). */
export const acceptInvite = onCall(async (req) => {
  const uid = requireFullAccount(req);
  const code = normalizeCode((req.data as Record<string, unknown> | undefined)?.code);
  if (!code) throw new HttpsError('invalid-argument', 'Check the code: it has 8 letters and numbers, like ABCD-EFGH.');
  return db.runTransaction((tx) => acceptInTx(tx, req, uid, db.doc(`invites/${code}`)));
});

/**
 * Called by the app after every sign-in with a full account. Accepts pending invites that match
 * the caller's verified email or phone number. Problems with one invite never block the others.
 */
export const acceptMyInvites = onCall(async (req) => {
  const uid = requireFullAccount(req);
  const token = req.auth!.token;
  const email = token.email_verified === true && typeof token.email === 'string' ? token.email.toLowerCase() : undefined;
  const phone = typeof token.phone_number === 'string' ? token.phone_number : undefined;

  const refs = new Map<string, DocumentReference>();
  if (email) {
    const q = await db.collection('invites').where('email', '==', email).where('status', '==', 'pending').get();
    q.docs.forEach((d) => refs.set(d.id, d.ref));
  }
  if (phone) {
    const q = await db.collection('invites').where('phone', '==', phone).where('status', '==', 'pending').get();
    q.docs.forEach((d) => refs.set(d.id, d.ref));
  }

  const joined: { orgId: string; role: Role; alreadyMember: boolean }[] = [];
  const skipped: { code: string; reason: string }[] = [];
  for (const ref of refs.values()) {
    try {
      joined.push(await db.runTransaction((tx) => acceptInTx(tx, req, uid, ref)));
    } catch (e) {
      skipped.push({ code: ref.id, reason: e instanceof HttpsError ? e.message : 'error' });
    }
  }
  return { joined, skipped };
});
