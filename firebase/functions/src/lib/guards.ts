import { HttpsError, type CallableRequest } from 'firebase-functions/v2/https';
import { db } from './db';

export type Role = 'owner' | 'admin' | 'teacher' | 'learner' | 'parent';

export interface MemberDoc {
  uid: string;
  role: Role;
  status: 'invited' | 'active' | 'suspended';
  displayName: string;
  isMinor: boolean;
  grade?: string;
  accountType?: 'full' | 'anonymous' | 'managed' | 'device';
  joinedVia?: string;
}

/** The caller must be signed in (anonymous accounts count). Returns their uid. */
export function requireAuth(req: CallableRequest<unknown>): string {
  const uid = req.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
  return uid;
}

/** The caller must be signed in with a real (non-anonymous) account. */
export function requireFullAccount(req: CallableRequest<unknown>): string {
  const uid = requireAuth(req);
  if (req.auth?.token.firebase?.sign_in_provider === 'anonymous') {
    throw new HttpsError('permission-denied', 'This needs a full account, not a class-code session.');
  }
  return uid;
}

/** Loads the caller's membership and checks it is active and has one of the roles. */
export async function requireMember(orgId: string, uid: string, roles: Role[]): Promise<MemberDoc> {
  const snap = await db.doc(`orgs/${orgId}/members/${uid}`).get();
  const m = snap.data() as MemberDoc | undefined;
  if (!m || m.status !== 'active' || !roles.includes(m.role)) {
    throw new HttpsError('permission-denied', 'You do not have permission to do this in this organisation.');
  }
  return m;
}

/** A teacher may act on a course only if they are one of its teachers; admins always may. */
export async function requireCourseEditor(orgId: string, uid: string, courseIds: string[]): Promise<void> {
  const member = await requireMember(orgId, uid, ['owner', 'admin', 'teacher']);
  if (member.role !== 'teacher') return;
  for (const courseId of courseIds) {
    const course = await db.doc(`orgs/${orgId}/courses/${courseId}`).get();
    const teacherIds = (course.get('teacherIds') as string[] | undefined) ?? [];
    if (!course.exists || !teacherIds.includes(uid)) {
      throw new HttpsError('permission-denied', 'You can only create codes for your own courses.');
    }
  }
}

// ---------- input checks ----------

export function str(v: unknown, field: string, min: number, max: number): string {
  if (typeof v !== 'string') throw new HttpsError('invalid-argument', `${field} is required.`);
  const s = v.trim();
  if (s.length < min || s.length > max) {
    throw new HttpsError('invalid-argument', `${field} must be ${min}-${max} characters.`);
  }
  return s;
}

export function optStr(v: unknown, field: string, max: number): string | undefined {
  if (v === undefined || v === null || v === '') return undefined;
  return str(v, field, 1, max);
}

export function int(v: unknown, field: string, min: number, max: number, fallback: number): number {
  if (v === undefined || v === null) return fallback;
  if (typeof v !== 'number' || !Number.isInteger(v) || v < min || v > max) {
    throw new HttpsError('invalid-argument', `${field} must be a whole number from ${min} to ${max}.`);
  }
  return v;
}

/** Firestore document ids we accept from clients: letters, digits, - and _. */
export function id(v: unknown, field: string): string {
  const s = str(v, field, 1, 128);
  if (!/^[A-Za-z0-9_-]+$/.test(s)) throw new HttpsError('invalid-argument', `${field} is not a valid id.`);
  return s;
}

export function idList(v: unknown, field: string, min: number, max: number): string[] {
  if (!Array.isArray(v) || v.length < min || v.length > max) {
    throw new HttpsError('invalid-argument', `${field} must list ${min}-${max} items.`);
  }
  return [...new Set(v.map((x) => id(x, field)))];
}
