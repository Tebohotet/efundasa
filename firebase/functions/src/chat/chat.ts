// eFundaSA's side of efunda_chat: who may chat with whom in a school, kept strict because most learners are
// children. The chat itself (sending, the sealed location, file checks, retention, reports, the legal page) is
// the shared package efunda_chat_functions; only the LMS's own rules live here, checked on the server.
//
// Who may chat (the project owner's choices, 2026-12-21):
//   - a teacher of the course (or a school admin) and a learner's linked parent, about that learner
//     (context 'learner', id orgId/learnerUid/courseId)
//   - class groups: a teacher of the course creates one; only learners enrolled in that course and school staff
//     can be added (context 'course', id orgId/courseId)
//   - teacher and learner one-to-one: only if the school switched it on (orgs/{org}.settings.chat.teacherLearner),
//     only for learners in grade settings.chat.minGrade (default 10) or above (context 'course')
//   - never learner and learner privately; never a class-code session or a shared classroom device
// Safeguarding:
//   - every chat with a learner (one-to-one and class groups) gets the school's admins as observers: they read
//     everything, cannot write, get no notifications
//   - a learner who is a minor can only chat once a linked parent's consent is on record (guardianLinks consentGiven)
//   - schools can switch chat off (settings.chat.enabled == false)
// Questions for the lawyer (January), each a switch below: parental consent for minors, observers, retention.
import type { DocumentData, Firestore } from 'firebase-admin/firestore';
import type { CanTalkInput, CanTalkResult, ChatContext, ChatServerOptions } from 'efunda_chat_functions';
import { adminAuth, db } from '../lib/db';

/** A learner who is a minor chats only after a linked parent's consent is recorded. */
const MINORS_NEED_PARENT_CONSENT = true;
/** The school's admins read every chat that has a learner in it. */
const ADMINS_OBSERVE_LEARNER_CHATS = true;
/** Grade from which one-to-one teacher-learner chat is possible, when the school has switched it on. */
const DEFAULT_MIN_GRADE = 10;
const APP_TEAM = 'app';
const APP_TEAM_NAME = 'eFundaSA support';
const ID = /^[A-Za-z0-9_-]{1,128}$/;

const no = (reason: string): CanTalkResult => ({ ok: false, reason });

interface Member {
  role: string;
  status: string;
  isMinor: boolean;
  grade?: string;
  accountType?: string;
  displayName?: string;
}

async function memberOf(org: string, uid: string): Promise<Member | null> {
  if (!ID.test(org) || !ID.test(uid)) return null;
  const m = (await db.doc(`orgs/${org}/members/${uid}`).get()).data() as Member | undefined;
  return m && m.status === 'active' ? m : null;
}

const isAdminRole = (m: Member | null) => !!m && ['owner', 'admin'].includes(m.role);
/** Class-code sessions and shared classroom devices have no person behind them: no chat. */
const hasLogin = (m: Member | null) => !!m && m.accountType !== 'anonymous' && m.accountType !== 'device';

async function chatSettings(org: string): Promise<{ enabled: boolean; teacherLearner: boolean; minGrade: number; classGroups: boolean }> {
  const c = ((await db.doc(`orgs/${org}`).get()).get('settings.chat') ?? {}) as DocumentData;
  return {
    enabled: c.enabled !== false,
    teacherLearner: c.teacherLearner === true,
    minGrade: typeof c.minGrade === 'number' ? c.minGrade : DEFAULT_MIN_GRADE,
    classGroups: c.classGroups !== false,
  };
}

/** A teacher of this course, or a school admin. */
async function teaches(org: string, course: string, uid: string): Promise<boolean> {
  const m = await memberOf(org, uid);
  if (!hasLogin(m)) return false;
  if (isAdminRole(m)) return true;
  if (m!.role !== 'teacher' || !ID.test(course)) return false;
  const teachers = (await db.doc(`orgs/${org}/courses/${course}`).get()).get('teacherIds') as string[] | undefined;
  return (teachers ?? []).includes(uid);
}

async function enrolled(org: string, course: string, learner: string): Promise<boolean> {
  return ID.test(course) && ID.test(learner) && (await db.doc(`orgs/${org}/enrollments/${course}_${learner}`).get()).exists;
}

async function linkedParent(org: string, parent: string, learner: string): Promise<boolean> {
  const p = await memberOf(org, parent);
  if (!p || p.role !== 'parent' || !hasLogin(p)) return false;
  return (await db.doc(`orgs/${org}/guardianLinks/${parent}_${learner}`).get()).exists;
}

/** A learner who may chat at all: a real login, and (if a minor) a linked parent's consent on record. */
async function learnerMayChat(org: string, learner: string): Promise<string | null> {
  const m = await memberOf(org, learner);
  if (!m || m.role !== 'learner') return 'That learner is not in this school.';
  if (!hasLogin(m)) return 'Class-code sessions and classroom devices cannot use chat.';
  if (MINORS_NEED_PARENT_CONSENT && m.isMinor) {
    const consent = await db.collection(`orgs/${org}/guardianLinks`).where('learnerUid', '==', learner).where('consentGiven', '==', true).limit(1).get();
    if (consent.empty) return 'This learner can chat once a parent\'s consent is recorded by the school.';
  }
  return null;
}

const gradeNumber = (g?: string) => {
  const n = parseInt((g ?? '').replace(/\D+/g, ''), 10);
  return Number.isFinite(n) ? n : 0;
};

/** orgId/learnerUid/courseId or orgId/courseId. */
function parts(ctx: ChatContext | null | undefined, n: number): string[] | null {
  if (!ctx || typeof ctx.id !== 'string') return null;
  const p = ctx.id.split('/');
  return p.length === n && p.every((x) => ID.test(x)) ? p : null;
}

async function canTalk({ from, to, context }: CanTalkInput): Promise<CanTalkResult> {
  if (context?.kind === 'learner') {
    const p = parts(context, 3);
    if (!p) return no('Learner not found.');
    const [org, learner, course] = p;
    if (!(await chatSettings(org)).enabled) return no('Your school has switched chat off.');
    if (!(await enrolled(org, course, learner))) return no('That learner is not in this course.');
    if ((await teaches(org, course, from)) && (await linkedParent(org, to, learner))) return { ok: true };
    if ((await linkedParent(org, from, learner)) && (await teaches(org, course, to))) return { ok: true };
    return no('Parents can chat with the teachers of their child\'s courses.');
  }

  if (context?.kind === 'course') {
    const p = parts(context, 2);
    if (!p) return no('Course not found.');
    const [org, course] = p;
    const s = await chatSettings(org);
    if (!s.enabled) return no('Your school has switched chat off.');
    if (!s.teacherLearner) return no('Your school has not switched on one-to-one chats between teachers and learners. Use the class chat.');
    const [fromTeaches, toTeaches] = await Promise.all([teaches(org, course, from), teaches(org, course, to)]);
    const learner = fromTeaches ? to : toTeaches ? from : null;
    if (!learner || (fromTeaches && toTeaches)) return no('One-to-one chats are between a teacher and a learner of this course.');
    if (!(await enrolled(org, course, learner))) return no('That learner is not in this course.');
    const m = await memberOf(org, learner);
    if (gradeNumber(m?.grade) < s.minGrade) return no(`One-to-one chats with teachers start in grade ${s.minGrade}. Use the class chat.`);
    const why = await learnerMayChat(org, learner);
    return why ? no(why) : { ok: true };
  }

  return no('Chats are about a learner or a course. For anything else, use Get help.');
}

/** '@parent' (a teacher to a learner's parent) and '@teacher' (a parent or learner to the course's teacher). */
async function resolveTo({ from, to, context }: { db: Firestore; from: string; to: string; context: ChatContext | null }): Promise<string | null> {
  if (to === '@parent' && context?.kind === 'learner') {
    const p = parts(context, 3);
    if (!p) return null;
    const links = await db.collection(`orgs/${p[0]}/guardianLinks`).where('learnerUid', '==', p[1]).get();
    const sorted = links.docs.sort((a, b) => Number(b.get('consentGiven') === true) - Number(a.get('consentGiven') === true));
    for (const l of sorted) if (await memberOf(p[0], l.get('parentUid'))) return l.get('parentUid') as string;
    return null;
  }
  if (to === '@teacher' && (context?.kind === 'learner' || context?.kind === 'course')) {
    const p = context.kind === 'learner' ? parts(context, 3) : parts(context, 2);
    if (!p) return null;
    const [org, course] = context.kind === 'learner' ? [p[0], p[2]] : [p[0], p[1]];
    const teachers = ((await db.doc(`orgs/${org}/courses/${course}`).get()).get('teacherIds') as string[] | undefined) ?? [];
    for (const t of teachers) if (t !== from && (await memberOf(org, t))) return t;
    return null;
  }
  return null;
}

/** Chats close when the person leaves the school or the school switches the kind of chat off. */
async function canSend({ from, conversation }: { db: Firestore; from: string; conversation: DocumentData }) {
  const ctx = conversation.context as ChatContext | null;
  if (ctx?.kind !== 'learner' && ctx?.kind !== 'course') return { ok: true as const };
  const org = ctx.id.split('/')[0];
  if (!(await memberOf(org, from))) return { ok: false as const, reason: 'You are no longer in this school.' };
  const s = await chatSettings(org);
  if (!s.enabled) return { ok: false as const, reason: 'Your school has switched chat off.' };
  if (ctx.kind === 'course' && conversation.kind === 'group' && !s.classGroups) return { ok: false as const, reason: 'Your school has switched class chats off.' };
  if (ctx.kind === 'course' && conversation.kind !== 'group' && !s.teacherLearner) {
    return { ok: false as const, reason: 'Your school has switched off one-to-one chats between teachers and learners.' };
  }
  return { ok: true as const };
}

/** Class groups: a teacher of the course (or an admin) creates them. */
async function canCreateGroup({ from, context }: { db: Firestore; from: string; context: ChatContext | null }): Promise<boolean> {
  const p = context?.kind === 'course' ? parts(context, 2) : null;
  if (!p) return false;
  const s = await chatSettings(p[0]);
  return s.enabled && s.classGroups && (await teaches(p[0], p[1], from));
}

/** Only learners of the course who may chat, and the school's staff, can be added to a class group. */
async function canJoinGroup({ uid, context }: { db: Firestore; by: string; uid: string; context: ChatContext | null }): Promise<boolean> {
  const p = context?.kind === 'course' ? parts(context, 2) : null;
  if (!p) return false;
  const [org, course] = p;
  const m = await memberOf(org, uid);
  if (!hasLogin(m)) return false;
  if (['owner', 'admin', 'teacher'].includes(m!.role)) return true;
  if (m!.role !== 'learner' || !(await enrolled(org, course, uid))) return false;
  return (await learnerMayChat(org, uid)) === null;
}

/** The school's admins read every chat with a learner in it (one-to-one with a teacher, and class groups). */
async function observers({ from, to, context }: { db: Firestore; from: string; to: string | null; context: ChatContext | null }): Promise<string[]> {
  if (!ADMINS_OBSERVE_LEARNER_CHATS || context?.kind !== 'course') return [];
  const org = context.id.split('/')[0];
  if (!ID.test(org)) return [];
  const admins = await db.collection(`orgs/${org}/members`).where('role', 'in', ['owner', 'admin']).where('status', '==', 'active').limit(5).get();
  return admins.docs.map((d) => d.id).filter((u) => u !== from && u !== to);
}

async function isPlatformAdmin(uid: string): Promise<boolean> {
  try {
    return (await adminAuth.getUser(uid)).customClaims?.platformAdmin === true;
  } catch {
    return false;
  }
}

/** Platform staff moderate everything; a school's admins moderate the school's chats. */
async function isModerator({ uid, conversation }: { db: Firestore; uid: string; conversation: DocumentData | null }): Promise<boolean> {
  if (await isPlatformAdmin(uid)) return true;
  const ctx = conversation?.context as ChatContext | null | undefined;
  if (!ctx || (ctx.kind !== 'learner' && ctx.kind !== 'course')) return false;
  return isAdminRole(await memberOf(ctx.id.split('/')[0], uid));
}

/** The person's active school memberships (members/{uid} under orgs; chat entries are skipped). */
async function schoolsOf(uid: string): Promise<Array<{ org: string; m: Member }>> {
  const snap = await db.collectionGroup('members').where('uid', '==', uid).get();
  return snap.docs
    .filter((d) => d.ref.parent.parent?.parent.id === 'orgs' && d.get('status') === 'active')
    .map((d) => ({ org: d.ref.parent.parent!.id, m: d.data() as Member }));
}

/** A name others may see: never an email or phone number. */
async function displayName(_db: Firestore, uid: string): Promise<string> {
  let n = (await db.doc(`users/${uid}`).get()).get('displayName') as string | undefined;
  if (!n) n = (await schoolsOf(uid))[0]?.m.displayName;
  n = (n ?? '').trim();
  return n && !/@|^\+?\d[\d\s]{6,}$/.test(n) ? n.slice(0, 60) : 'eFundaSA user';
}

// ---------- helpdesk: the school's admins first, then eFundaSA support ----------

async function routeTicket({ uid }: { db: Firestore; uid: string }) {
  for (const { org, m } of await schoolsOf(uid)) {
    if (!hasLogin(m)) continue;
    const admins = await db.collection(`orgs/${org}/members`).where('role', 'in', ['owner', 'admin']).where('status', '==', 'active').limit(1).get();
    if (!admins.empty) return { team: org, teamName: ((await db.doc(`orgs/${org}`).get()).get('name') as string | undefined) ?? 'Your school' };
  }
  return { team: APP_TEAM, teamName: APP_TEAM_NAME };
}

async function agentTeams({ uid }: { db: Firestore; uid: string }) {
  const schools = await schoolsOf(uid);
  return { app: await isPlatformAdmin(uid), teams: schools.filter(({ m }) => isAdminRole(m)).map(({ org }) => org) };
}

async function teamAgents({ team }: { db: Firestore; team: string }): Promise<string[]> {
  if (team === APP_TEAM || !ID.test(team)) return []; // platform staff see the helpdesk inbox; no list to notify yet
  const admins = await db.collection(`orgs/${team}/members`).where('role', 'in', ['owner', 'admin']).where('status', '==', 'active').get();
  return admins.docs.map((d) => d.id);
}

async function teamName({ team }: { db: Firestore; team: string }): Promise<string> {
  if (team === APP_TEAM) return APP_TEAM_NAME;
  return ((await db.doc(`orgs/${team}`).get()).get('name') as string | undefined) ?? team;
}

export const chatOptions: ChatServerOptions = {
  app: 'efundasa',
  region: 'africa-south1',
  root: 'chats',
  location: 'optional', // a learner may refuse; the message is still sent, marked "location refused"
  retentionDays: 90,
  consentVersion: 1,
  canTalk,
  canCreateGroup,
  canJoinGroup,
  observers,
  isModerator,
  resolveTo,
  canSend,
  displayName,
  limits: { perMinute: 15, perDay: 300, mediaPerDay: 30 },
  // Phones and browsers: one doc per device (chatPushTokens/{token}, uid = who is signed in on it), so a
  // device that changes hands stops getting the first person's messages.
  pushTokens: async (store: Firestore, uid: string) =>
    (await store.collection('chatPushTokens').where('uid', '==', uid).limit(20).get()).docs.map((d) => d.id),
  removePushTokens: async (store: Firestore, _uid: string, tokens: string[]) => {
    const batch = store.batch();
    for (const t of tokens) batch.delete(store.collection('chatPushTokens').doc(t));
    await batch.commit();
  },
  jobsRegion: 'europe-west1',
  releaseNeedsBothOffices: true,
  exportOwnLocation: false,
  exportReceivedText: false,
  support: {
    routeTicket,
    agentTeams,
    teamAgents,
    teamName,
    appTeamName: APP_TEAM_NAME,
    categories: {
      learning: 'A course or lesson',
      account: 'Signing in or class codes',
      parent: 'My child\'s account or progress',
      technical: 'Something in the app is not working',
      other: 'Something else',
    },
    autoSolveDays: 7,
    maxOpenPerPerson: 5,
  },
};
