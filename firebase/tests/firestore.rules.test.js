// Firestore security rules tests. Run with `npm test` (starts the emulator).
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  addDoc, collection, collectionGroup, deleteDoc, doc, getDoc, getDocs, orderBy, query, serverTimestamp, setDoc,
  updateDoc, where,
} from 'firebase/firestore';

const ORG = 'sunrise';
const OTHER_ORG = 'other-school';
const COURSE = 'maths12';
const LESSON = 'l1';

let env;

// Seed data written with rules disabled.
async function seed() {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const m = (org, uid, role, extra = {}) =>
      setDoc(doc(db, `orgs/${org}/members/${uid}`), {
        uid, role, status: 'active', displayName: uid, isMinor: false, ...extra,
      });

    await setDoc(doc(db, `orgs/${ORG}`), { name: 'Sunrise Academy', slug: 'sunrise', type: 'school', status: 'active', ownerUid: 'owner1' });
    await setDoc(doc(db, `orgs/${OTHER_ORG}`), { name: 'Other', slug: 'other', type: 'school', status: 'active', ownerUid: 'x' });

    await m(ORG, 'owner1', 'owner');
    await m(ORG, 'admin1', 'admin');
    await m(ORG, 'teacher1', 'teacher');
    await m(ORG, 'teacher2', 'teacher');
    await m(ORG, 'learner1', 'learner', { isMinor: true, grade: '12' });
    await m(ORG, 'learner2', 'learner', { isMinor: true, grade: '12' });
    await m(ORG, 'parent1', 'parent');
    await m(ORG, 'parent2', 'parent');
    await m(ORG, 'suspended1', 'teacher', { status: 'suspended' });
    await m(OTHER_ORG, 'outsider', 'admin');

    await setDoc(doc(db, `orgs/${ORG}/courses/${COURSE}`), {
      title: 'Mathematics Grade 12', description: '', status: 'published',
      teacherIds: ['teacher1'], createdBy: 'teacher1',
    });
    await setDoc(doc(db, `orgs/${ORG}/courses/draft1`), {
      title: 'Draft', status: 'draft', teacherIds: ['teacher1'], createdBy: 'teacher1',
    });
    await setDoc(doc(db, `orgs/${ORG}/courses/${COURSE}/lessons/${LESSON}`), {
      title: 'Functions', order: 1, type: 'text', body: 'Hello', downloadable: true, status: 'published',
    });
    await setDoc(doc(db, `orgs/${ORG}/courses/${COURSE}/lessons/l2draft`), {
      title: 'Not ready', order: 2, type: 'text', body: '', downloadable: false, status: 'draft',
    });
    await setDoc(doc(db, `orgs/${ORG}/enrollments/${COURSE}_learner1`), {
      courseId: COURSE, learnerUid: 'learner1', enrolledBy: 'admin1',
    });
    await setDoc(doc(db, `orgs/${ORG}/progress/learner1_${LESSON}`), {
      learnerUid: 'learner1', courseId: COURSE, lessonId: LESSON, completed: true,
    });
    await setDoc(doc(db, 'joinCodes/MATHKZN7'), {
      orgId: ORG, courseIds: [COURSE], role: 'learner', createdBy: 'teacher1', maxUses: 100, uses: 0, active: true,
    });
    await setDoc(doc(db, `orgs/${ORG}/guardianLinks/parent1_learner1`), {
      parentUid: 'parent1', learnerUid: 'learner1', learnerDisplayName: 'Learner One', relationship: 'mother',
      consentGiven: true, consentRecordedBy: 'admin1',
    });
  });
}

const as = (uid, claims = {}) => env.authenticatedContext(uid, claims).firestore();

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-efundasa',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});

beforeEach(async () => {
  await env.clearFirestore();
  await seed();
});

after(async () => {
  await env.cleanup();
});

describe('tenant isolation', () => {
  test('outsider from another org cannot read org, members, courses', async () => {
    const db = as('outsider');
    await assertFails(getDoc(doc(db, `orgs/${ORG}`)));
    await assertFails(getDoc(doc(db, `orgs/${ORG}/members/learner1`)));
    await assertFails(getDoc(doc(db, `orgs/${ORG}/courses/${COURSE}`)));
    await assertFails(getDoc(doc(db, `orgs/${ORG}/progress/learner1_${LESSON}`)));
  });

  test('signed-out user can read nothing', async () => {
    const db = env.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(db, `orgs/${ORG}`)));
    await assertFails(getDoc(doc(db, `orgs/${ORG}/courses/${COURSE}`)));
  });

  test('suspended member loses access', async () => {
    const db = as('suspended1');
    await assertFails(getDoc(doc(db, `orgs/${ORG}`)));
    await assertFails(getDoc(doc(db, `orgs/${ORG}/courses/${COURSE}`)));
  });

  test('member can read own org', async () => {
    await assertSucceeds(getDoc(doc(as('learner1'), `orgs/${ORG}`)));
  });

  test('platform admin can read any org', async () => {
    await assertSucceeds(getDoc(doc(as('staff', { platformAdmin: true }), `orgs/${ORG}`)));
  });
});

describe('organisations', () => {
  test('only platform admin creates orgs', async () => {
    await assertFails(setDoc(doc(as('owner1'), 'orgs/new'), { name: 'X' }));
    await assertSucceeds(setDoc(doc(as('staff', { platformAdmin: true }), 'orgs/new'), { name: 'X' }));
  });

  test('admin can rename, but not change owner', async () => {
    await assertSucceeds(updateDoc(doc(as('admin1'), `orgs/${ORG}`), { name: 'Sunrise College' }));
    await assertFails(updateDoc(doc(as('admin1'), `orgs/${ORG}`), { ownerUid: 'admin1' }));
    await assertFails(updateDoc(doc(as('teacher1'), `orgs/${ORG}`), { name: 'Hacked' }));
  });
});

describe('members and roles', () => {
  const newMember = (uid, role) => ({ uid, role, status: 'active', displayName: 'New Person', isMinor: false });

  test('admin can add a teacher and a learner', async () => {
    await assertSucceeds(setDoc(doc(as('admin1'), `orgs/${ORG}/members/t9`), newMember('t9', 'teacher')));
    await assertSucceeds(setDoc(doc(as('admin1'), `orgs/${ORG}/members/l9`), newMember('l9', 'learner')));
  });

  test('admin cannot create another admin or owner; owner can', async () => {
    await assertFails(setDoc(doc(as('admin1'), `orgs/${ORG}/members/a9`), newMember('a9', 'admin')));
    await assertFails(setDoc(doc(as('admin1'), `orgs/${ORG}/members/o9`), newMember('o9', 'owner')));
    await assertSucceeds(setDoc(doc(as('owner1'), `orgs/${ORG}/members/a9`), newMember('a9', 'admin')));
  });

  test('admin cannot demote or delete the owner', async () => {
    await assertFails(updateDoc(doc(as('admin1'), `orgs/${ORG}/members/owner1`), { role: 'learner' }));
    await assertFails(deleteDoc(doc(as('admin1'), `orgs/${ORG}/members/owner1`)));
  });

  test('nobody changes their own role', async () => {
    await assertFails(updateDoc(doc(as('teacher1'), `orgs/${ORG}/members/teacher1`), { role: 'admin' }));
    await assertFails(updateDoc(doc(as('admin1'), `orgs/${ORG}/members/admin1`), { role: 'owner' }));
    await assertFails(updateDoc(doc(as('learner1'), `orgs/${ORG}/members/learner1`), { role: 'teacher' }));
  });

  test('teacher cannot add members', async () => {
    await assertFails(setDoc(doc(as('teacher1'), `orgs/${ORG}/members/l9`), newMember('l9', 'learner')));
  });

  test('invalid role is rejected', async () => {
    await assertFails(setDoc(doc(as('admin1'), `orgs/${ORG}/members/x9`), newMember('x9', 'superuser')));
  });

  test('user can join another org only if added there', async () => {
    await assertFails(setDoc(doc(as('learner1'), `orgs/${OTHER_ORG}/members/learner1`), newMember('learner1', 'learner')));
  });

  test('learner reads own membership but not other learners', async () => {
    await assertSucceeds(getDoc(doc(as('learner1'), `orgs/${ORG}/members/learner1`)));
    await assertFails(getDoc(doc(as('learner1'), `orgs/${ORG}/members/learner2`)));
  });

  test('parent cannot read other members', async () => {
    await assertFails(getDoc(doc(as('parent1'), `orgs/${ORG}/members/learner2`)));
  });
});

describe('courses and lessons', () => {
  const course = (over = {}) => ({
    title: 'Physical Sciences', status: 'draft', teacherIds: ['teacher1'], createdBy: 'teacher1', ...over,
  });

  test('enrolled learner reads published course and published lesson', async () => {
    const db = as('learner1');
    await assertSucceeds(getDoc(doc(db, `orgs/${ORG}/courses/${COURSE}`)));
    await assertSucceeds(getDoc(doc(db, `orgs/${ORG}/courses/${COURSE}/lessons/${LESSON}`)));
  });

  test('enrolled learner cannot read draft lesson or draft course', async () => {
    const db = as('learner1');
    await assertFails(getDoc(doc(db, `orgs/${ORG}/courses/${COURSE}/lessons/l2draft`)));
    await assertFails(getDoc(doc(db, `orgs/${ORG}/courses/draft1`)));
  });

  test('learner not enrolled cannot read course or lessons', async () => {
    const db = as('learner2');
    await assertFails(getDoc(doc(db, `orgs/${ORG}/courses/${COURSE}`)));
    await assertFails(getDoc(doc(db, `orgs/${ORG}/courses/${COURSE}/lessons/${LESSON}`)));
  });

  test('parent reads published course info but not lessons', async () => {
    const db = as('parent1');
    await assertSucceeds(getDoc(doc(db, `orgs/${ORG}/courses/${COURSE}`)));
    await assertFails(getDoc(doc(db, `orgs/${ORG}/courses/${COURSE}/lessons/${LESSON}`)));
  });

  test('teacher creates own course; cannot create one owned by someone else', async () => {
    await assertSucceeds(setDoc(doc(as('teacher1'), `orgs/${ORG}/courses/ps12`), course()));
    await assertFails(setDoc(doc(as('teacher1'), `orgs/${ORG}/courses/ps13`),
      course({ teacherIds: ['teacher2'], createdBy: 'teacher2' })));
  });

  test('learner cannot create courses', async () => {
    await assertFails(setDoc(doc(as('learner1'), `orgs/${ORG}/courses/ps12`),
      course({ teacherIds: ['learner1'], createdBy: 'learner1' })));
  });

  test('teacher edits only courses assigned to them', async () => {
    await assertSucceeds(updateDoc(doc(as('teacher1'), `orgs/${ORG}/courses/${COURSE}`), { title: 'Maths 12' }));
    await assertFails(updateDoc(doc(as('teacher2'), `orgs/${ORG}/courses/${COURSE}`), { title: 'Mine now' }));
  });

  test('teacher cannot change createdBy or add unknown fields', async () => {
    await assertFails(updateDoc(doc(as('teacher1'), `orgs/${ORG}/courses/${COURSE}`), { createdBy: 'teacher2' }));
    await assertFails(updateDoc(doc(as('teacher1'), `orgs/${ORG}/courses/${COURSE}`), { hacked: true }));
  });

  test('only admins delete courses', async () => {
    await assertFails(deleteDoc(doc(as('teacher1'), `orgs/${ORG}/courses/${COURSE}`)));
    await assertSucceeds(deleteDoc(doc(as('admin1'), `orgs/${ORG}/courses/draft1`)));
  });

  test('course teacher adds lessons; other teacher cannot', async () => {
    const lesson = { title: 'Calculus', order: 3, type: 'pdf', storagePath: `orgs/${ORG}/courses/${COURSE}/calc.pdf`, downloadable: true, status: 'draft' };
    await assertSucceeds(setDoc(doc(as('teacher1'), `orgs/${ORG}/courses/${COURSE}/lessons/l3`), lesson));
    await assertFails(setDoc(doc(as('teacher2'), `orgs/${ORG}/courses/${COURSE}/lessons/l4`), lesson));
  });

  test('lesson file must live under its own org and course', async () => {
    const lesson = { title: 'Bad', order: 3, type: 'pdf', storagePath: `orgs/${OTHER_ORG}/courses/x/file.pdf`, downloadable: true, status: 'draft' };
    await assertFails(setDoc(doc(as('teacher1'), `orgs/${ORG}/courses/${COURSE}/lessons/l5`), lesson));
  });
});

describe('enrolments', () => {
  test('admin enrols a learner', async () => {
    await assertSucceeds(setDoc(doc(as('admin1'), `orgs/${ORG}/enrollments/${COURSE}_learner2`),
      { courseId: COURSE, learnerUid: 'learner2', enrolledBy: 'admin1' }));
  });

  test('enrolment id must match fields', async () => {
    await assertFails(setDoc(doc(as('admin1'), `orgs/${ORG}/enrollments/${COURSE}_learner1x`),
      { courseId: COURSE, learnerUid: 'learner2', enrolledBy: 'admin1' }));
  });

  test('cannot enrol a parent or teacher as learner', async () => {
    await assertFails(setDoc(doc(as('admin1'), `orgs/${ORG}/enrollments/${COURSE}_parent1`),
      { courseId: COURSE, learnerUid: 'parent1', enrolledBy: 'admin1' }));
  });

  test('learner cannot enrol themself', async () => {
    await assertFails(setDoc(doc(as('learner2'), `orgs/${ORG}/enrollments/${COURSE}_learner2`),
      { courseId: COURSE, learnerUid: 'learner2', enrolledBy: 'learner2' }));
  });

  test('linked parent reads child enrolment; other parent cannot', async () => {
    await assertSucceeds(getDoc(doc(as('parent1'), `orgs/${ORG}/enrollments/${COURSE}_learner1`)));
    await assertFails(getDoc(doc(as('parent2'), `orgs/${ORG}/enrollments/${COURSE}_learner1`)));
  });
});

describe('progress', () => {
  const p = (learnerUid, lessonId, courseId = COURSE) =>
    ({ learnerUid, courseId, lessonId, completed: true });

  test('enrolled learner records own progress', async () => {
    await assertSucceeds(setDoc(doc(as('learner1'), `orgs/${ORG}/progress/learner1_l9`), p('learner1', 'l9')));
  });

  test('learner cannot write progress for someone else', async () => {
    await assertFails(setDoc(doc(as('learner1'), `orgs/${ORG}/progress/learner2_l9`), p('learner2', 'l9')));
  });

  test('learner not enrolled cannot record progress', async () => {
    await assertFails(setDoc(doc(as('learner2'), `orgs/${ORG}/progress/learner2_l9`), p('learner2', 'l9')));
  });

  test('teacher cannot fake learner progress', async () => {
    await assertFails(setDoc(doc(as('teacher1'), `orgs/${ORG}/progress/learner1_l9`), p('learner1', 'l9')));
  });

  test('linked parent and teacher read progress; other parent and learner cannot', async () => {
    const path = `orgs/${ORG}/progress/learner1_${LESSON}`;
    await assertSucceeds(getDoc(doc(as('parent1'), path)));
    await assertSucceeds(getDoc(doc(as('teacher1'), path)));
    await assertFails(getDoc(doc(as('parent2'), path)));
    await assertFails(getDoc(doc(as('learner2'), path)));
  });

  test('progress cannot be deleted', async () => {
    await assertFails(deleteDoc(doc(as('learner1'), `orgs/${ORG}/progress/learner1_${LESSON}`)));
  });
});

describe('guardian links', () => {
  const link = (parentUid, learnerUid, by) => ({
    parentUid, learnerUid, learnerDisplayName: 'Child', relationship: 'guardian', consentGiven: true, consentRecordedBy: by,
  });

  test('admin links a parent to a learner', async () => {
    await assertSucceeds(setDoc(doc(as('admin1'), `orgs/${ORG}/guardianLinks/parent2_learner2`),
      link('parent2', 'learner2', 'admin1')));
  });

  test('parent cannot link themself to a child', async () => {
    await assertFails(setDoc(doc(as('parent2'), `orgs/${ORG}/guardianLinks/parent2_learner1`),
      link('parent2', 'learner1', 'parent2')));
  });

  test('cannot link two learners or swap roles', async () => {
    await assertFails(setDoc(doc(as('admin1'), `orgs/${ORG}/guardianLinks/learner2_learner1`),
      link('learner2', 'learner1', 'admin1')));
  });

  test('parent reads own link only', async () => {
    await assertSucceeds(getDoc(doc(as('parent1'), `orgs/${ORG}/guardianLinks/parent1_learner1`)));
    await assertFails(getDoc(doc(as('parent2'), `orgs/${ORG}/guardianLinks/parent1_learner1`)));
  });
});

describe('users and audit log', () => {
  test('user writes own profile only', async () => {
    await assertSucceeds(setDoc(doc(as('learner1'), 'users/learner1'), { displayName: 'Thabo', email: 't@example.com' }));
    await assertFails(setDoc(doc(as('learner1'), 'users/learner2'), { displayName: 'Hack' }));
    await assertFails(getDoc(doc(as('learner1'), 'users/learner2')));
  });

  test('profile rejects extra fields like ID numbers', async () => {
    await assertFails(setDoc(doc(as('learner1'), 'users/learner1'), { displayName: 'Thabo', idNumber: '0000000000000' }));
  });

  test('nobody writes the audit log from the app', async () => {
    await assertFails(setDoc(doc(as('owner1'), `orgs/${ORG}/auditLog/x`), { action: 'fake' }));
  });
});

// Queries exactly as the Flutter app runs them.
describe('app queries', () => {
  test('member uid must match the document id', async () => {
    await assertFails(setDoc(doc(as('admin1'), `orgs/${ORG}/members/t9`),
      { uid: 'someoneElse', role: 'teacher', status: 'active', displayName: 'X', isMinor: false }));
  });

  test('a person lists their own memberships across orgs', async () => {
    const db = as('learner1');
    await assertSucceeds(getDocs(query(collectionGroup(db, 'members'), where('uid', '==', 'learner1'))));
  });

  test('a person cannot list someone else\'s memberships', async () => {
    const db = as('learner1');
    await assertFails(getDocs(query(collectionGroup(db, 'members'), where('uid', '==', 'learner2'))));
    await assertFails(getDocs(collectionGroup(db, 'members')));
  });

  test('learner lists own enrolments', async () => {
    const db = as('learner1');
    await assertSucceeds(getDocs(query(collection(db, `orgs/${ORG}/enrollments`), where('learnerUid', '==', 'learner1'))));
    await assertFails(getDocs(collection(db, `orgs/${ORG}/enrollments`)));
  });

  test('teacher lists courses assigned to them', async () => {
    const db = as('teacher1');
    await assertSucceeds(getDocs(query(collection(db, `orgs/${ORG}/courses`), where('teacherIds', 'array-contains', 'teacher1'))));
  });

  test('admin lists all members', async () => {
    await assertSucceeds(getDocs(collection(as('admin1'), `orgs/${ORG}/members`)));
    await assertFails(getDocs(collection(as('learner1'), `orgs/${ORG}/members`)));
  });

  test('parent lists own guardian links, not others', async () => {
    const db = as('parent1');
    await assertSucceeds(getDocs(query(collection(db, `orgs/${ORG}/guardianLinks`), where('parentUid', '==', 'parent1'))));
    await assertFails(getDocs(collection(db, `orgs/${ORG}/guardianLinks`)));
  });

  test('parent lists linked child enrolments and progress, not other children', async () => {
    const db = as('parent1');
    await assertSucceeds(getDocs(query(collection(db, `orgs/${ORG}/enrollments`), where('learnerUid', '==', 'learner1'))));
    await assertSucceeds(getDocs(query(collection(db, `orgs/${ORG}/progress`), where('learnerUid', '==', 'learner1'))));
    await assertFails(getDocs(query(collection(db, `orgs/${ORG}/enrollments`), where('learnerUid', '==', 'learner2'))));
  });

  test('learner lists own progress', async () => {
    const db = as('learner1');
    await assertSucceeds(getDocs(query(collection(db, `orgs/${ORG}/progress`), where('learnerUid', '==', 'learner1'))));
  });
});

describe('class codes (written only by Cloud Functions)', () => {
  test('staff of the organisation can read a code', async () => {
    await assertSucceeds(getDoc(doc(as('teacher1'), 'joinCodes/MATHKZN7')));
    await assertSucceeds(getDoc(doc(as('admin1'), 'joinCodes/MATHKZN7')));
  });

  test('learners, parents and outsiders cannot read codes', async () => {
    await assertFails(getDoc(doc(as('learner1'), 'joinCodes/MATHKZN7')));
    await assertFails(getDoc(doc(as('parent1'), 'joinCodes/MATHKZN7')));
    await assertFails(getDoc(doc(as('outsider'), 'joinCodes/MATHKZN7')));
  });

  test('teacher lists the codes of their organisation', async () => {
    await assertSucceeds(getDocs(query(collection(as('teacher1'), 'joinCodes'), where('orgId', '==', ORG))));
    await assertFails(getDocs(query(collection(as('outsider'), 'joinCodes'), where('orgId', '==', ORG))));
  });

  test('nobody can create or change codes from the app', async () => {
    await assertFails(setDoc(doc(as('admin1'), 'joinCodes/NEWCDE22'), { orgId: ORG, courseIds: [COURSE] }));
    await assertFails(updateDoc(doc(as('admin1'), 'joinCodes/MATHKZN7'), { maxUses: 100000 }));
  });

  test('admin can still edit a member who joined by code', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), `orgs/${ORG}/members/anon1`), {
      uid: 'anon1', role: 'learner', status: 'active', displayName: 'Lerato', isMinor: true,
      accountType: 'anonymous', joinedVia: 'joinCode:MATHKZN7',
    }));
    await assertSucceeds(updateDoc(doc(as('admin1'), `orgs/${ORG}/members/anon1`), { status: 'suspended' }));
  });
});

describe('invites and sign-in settings (Step 3b)', () => {
  const seedInvite = () => env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'invites/INVTXXX2'), {
    orgId: ORG, role: 'teacher', displayName: 'Ms New', email: 'new@demo.test', isMinor: false,
    status: 'pending', createdBy: 'admin1',
  }));

  test('admins of the organisation read and list invites', async () => {
    await seedInvite();
    await assertSucceeds(getDoc(doc(as('admin1'), 'invites/INVTXXX2')));
    await assertSucceeds(getDoc(doc(as('owner1'), 'invites/INVTXXX2')));
    await assertSucceeds(getDocs(query(collection(as('admin1'), 'invites'), where('orgId', '==', ORG))));
  });

  test('teachers, learners and outsiders cannot read invites', async () => {
    await seedInvite();
    await assertFails(getDoc(doc(as('teacher1'), 'invites/INVTXXX2')));
    await assertFails(getDoc(doc(as('learner1'), 'invites/INVTXXX2')));
    await assertFails(getDocs(query(collection(as('outsider'), 'invites'), where('orgId', '==', ORG))));
  });

  test('nobody writes invites from the app', async () => {
    await seedInvite();
    await assertFails(setDoc(doc(as('admin1'), 'invites/NEWNVT22'), { orgId: ORG, role: 'teacher' }));
    await assertFails(updateDoc(doc(as('admin1'), 'invites/INVTXXX2'), { status: 'accepted' }));
  });

  test('admin can edit a student-number learner but not how the account was made', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), `orgs/${ORG}/members/managed1`), {
      uid: 'managed1', role: 'learner', status: 'active', displayName: 'Sipho', isMinor: true,
      accountType: 'managed', joinedVia: 'studentNumber', studentNumber: 'S001',
    }));
    const ref = doc(as('admin1'), `orgs/${ORG}/members/managed1`);
    await assertSucceeds(updateDoc(ref, { displayName: 'Sipho M', grade: '9' }));
    await assertFails(updateDoc(ref, { studentNumber: 'S999' }));
    await assertFails(updateDoc(ref, { accountType: 'full' }));
  });

  test('admin saves sign-in settings; teacher cannot', async () => {
    const settings = { settings: { auth: { methods: ['microsoft.com', 'classCode'], allowedEmailDomains: ['sunrise.co.za'] } } };
    await assertSucceeds(updateDoc(doc(as('admin1'), `orgs/${ORG}`), settings));
    await assertFails(updateDoc(doc(as('teacher1'), `orgs/${ORG}`), settings));
  });
});

describe('learner course view (Step 5)', () => {
  const lessons = (who) => collection(as(who), `orgs/${ORG}/courses/${COURSE}/lessons`);

  test('an enrolled learner lists published lessons in order', async () => {
    await assertSucceeds(getDocs(query(lessons('learner1'), where('status', '==', 'published'), orderBy('order'))));
  });

  test('the list must ask for published lessons only', async () => {
    await assertFails(getDocs(query(lessons('learner1'), orderBy('order'))));
  });

  test('a learner who is not enrolled cannot list lessons', async () => {
    await assertFails(getDocs(query(lessons('learner2'), where('status', '==', 'published'), orderBy('order'))));
  });

  test('an enrolled learner marks a lesson complete and undoes it; not for others', async () => {
    const ref = doc(as('learner1'), `orgs/${ORG}/progress/learner1_l2x`);
    const data = { learnerUid: 'learner1', courseId: COURSE, lessonId: 'l2x', completed: true };
    await assertSucceeds(setDoc(ref, data));
    await assertSucceeds(setDoc(ref, { ...data, completed: false }));
    await assertFails(setDoc(doc(as('learner2'), `orgs/${ORG}/progress/learner1_l2x`), data));
  });
});

describe('course outline (Step 6)', () => {
  test('the app cannot write the outline; teachers still edit a course that has one', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), `orgs/${ORG}/courses/out1`), {
      title: 'Out', status: 'published', teacherIds: ['teacher1'], createdBy: 'teacher1',
      outline: [{ id: 'l1', title: 'L1', type: 'text' }], lessonCount: 1,
    }));
    const ref = doc(as('teacher1'), `orgs/${ORG}/courses/out1`);
    await assertSucceeds(updateDoc(ref, { title: 'Out 2' }));
    await assertFails(updateDoc(ref, { lessonCount: 5 }));
    await assertFails(updateDoc(ref, { outline: [] }));
    await assertFails(setDoc(doc(as('teacher1'), `orgs/${ORG}/courses/out2`), {
      title: 'New', status: 'draft', teacherIds: ['teacher1'], createdBy: 'teacher1', lessonCount: 3,
    }));
  });

  test('a parent reads a published course (with its outline) but not its lessons', async () => {
    await assertSucceeds(getDoc(doc(as('parent1'), `orgs/${ORG}/courses/${COURSE}`)));
    await assertFails(getDocs(query(collection(as('parent1'), `orgs/${ORG}/courses/${COURSE}/lessons`), where('status', '==', 'published'))));
  });
});


describe('reports (Step 7)', () => {
  test('teachers and admins read all members, enrolments, progress and courses of their organisation', async () => {
    for (const who of ['teacher1', 'admin1']) {
      for (const c of ['members', 'enrollments', 'progress', 'courses']) {
        await assertSucceeds(getDocs(collection(as(who), `orgs/${ORG}/${c}`)));
      }
    }
  });

  test('learners and parents cannot read the whole organisation', async () => {
    for (const who of ['learner1', 'parent1']) {
      await assertFails(getDocs(collection(as(who), `orgs/${ORG}/progress`)));
      await assertFails(getDocs(collection(as(who), `orgs/${ORG}/enrollments`)));
      await assertFails(getDocs(collection(as(who), `orgs/${ORG}/members`)));
    }
  });

  test('staff of another organisation read nothing', async () => {
    await assertFails(getDocs(collection(as('outsider'), `orgs/${ORG}/progress`)));
  });
});

describe('streaks and points (template)', () => {
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), `orgs/${ORG}/engagement/learner1`), { xp: 10, streak: 1, badges: ['first_lesson'] });
    });
  });

  test('the learner, staff and the linked parent can read it', async () => {
    for (const who of ['learner1', 'teacher1', 'admin1', 'parent1']) {
      await assertSucceeds(getDoc(doc(as(who), `orgs/${ORG}/engagement/learner1`)));
    }
  });

  test('other learners, unlinked parents and other organisations cannot', async () => {
    for (const who of ['learner2', 'parent2', 'outsider']) {
      await assertFails(getDoc(doc(as(who), `orgs/${ORG}/engagement/learner1`)));
    }
  });

  test('nobody can give themself points', async () => {
    await assertFails(setDoc(doc(as('learner1'), `orgs/${ORG}/engagement/learner1`), { xp: 9999 }));
    await assertFails(updateDoc(doc(as('admin1'), `orgs/${ORG}/engagement/learner1`), { xp: 9999 }));
    await assertFails(getDoc(doc(as('learner1'), `orgs/${ORG}/engagement/learner1/awarded/${LESSON}`)));
  });
});

describe('app error logs (template)', () => {
  const entry = (extra = {}) => ({ level: 'error', message: 'Something broke', platform: 'web', at: serverTimestamp(), ...extra });

  test('a signed-in app adds an entry; classroom devices too', async () => {
    await assertSucceeds(addDoc(collection(as('learner1'), 'appLogs'), entry({ userId: 'learner1', orgId: ORG })));
    await assertSucceeds(addDoc(collection(as('device1', { firebase: { sign_in_provider: 'anonymous' } }), 'appLogs'), entry()));
  });

  test('refused: not signed in, someone else\'s user id, wrong level, extra fields, too long', async () => {
    await assertFails(addDoc(collection(env.unauthenticatedContext().firestore(), 'appLogs'), entry()));
    await assertFails(addDoc(collection(as('learner1'), 'appLogs'), entry({ userId: 'learner2' })));
    await assertFails(addDoc(collection(as('learner1'), 'appLogs'), entry({ level: 'panic' })));
    await assertFails(addDoc(collection(as('learner1'), 'appLogs'), entry({ idNumber: '123' })));
    await assertFails(addDoc(collection(as('learner1'), 'appLogs'), entry({ message: 'x'.repeat(2001) })));
    await assertFails(addDoc(collection(as('learner1'), 'appLogs'), entry({ at: new Date(2020, 1, 1) })));
  });

  test('only platform staff read or clear the logs', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'appLogs/e1'), { level: 'error', message: 'x' });
    });
    await assertFails(getDocs(collection(as('owner1'), 'appLogs')));
    await assertFails(getDoc(doc(as('learner1'), 'appLogs/e1')));
    await assertSucceeds(getDocs(collection(as('staff', { platformAdmin: true }), 'appLogs')));
    await assertSucceeds(deleteDoc(doc(as('staff', { platformAdmin: true }), 'appLogs/e1')));
    await assertFails(updateDoc(doc(as('learner1'), 'appLogs/e1'), { message: 'y' }));
  });

  test('the queries the Super admin screens use', async () => {
    const staff = as('staff', { platformAdmin: true });
    await assertSucceeds(getDocs(collection(staff, 'orgs')));
    await assertSucceeds(getDocs(query(collection(staff, 'appLogs'), orderBy('at', 'desc'))));
    await assertSucceeds(getDocs(query(collection(staff, `orgs/${ORG}/auditLog`), orderBy('at', 'desc'))));
    await assertSucceeds(getDocs(query(collection(as('admin1'), `orgs/${ORG}/auditLog`), orderBy('at', 'desc'))));
    await assertFails(getDocs(collection(as('owner1'), 'orgs')));
    await assertFails(getDocs(query(collection(as('teacher1'), `orgs/${ORG}/auditLog`), orderBy('at', 'desc'))));
  });
});
