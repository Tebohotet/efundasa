// Cloud Storage security rules tests (lesson files). Run with `npm test` (starts the emulators).
// Storage rules look up membership, courses and enrolments in Firestore (cross-service rules),
// so both emulators run and Firestore is seeded first.
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, setDoc } from 'firebase/firestore';

const ORG = 'sunrise';
const COURSE = 'maths12';
const FILE = `orgs/${ORG}/courses/${COURSE}/l1_1.pdf`;
const PDF = new Uint8Array([37, 80, 68, 70, 45]); // "%PDF-"

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-efundasa',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
    storage: { rules: readFileSync(new URL('../storage.rules', import.meta.url), 'utf8') },
  });
});

after(async () => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.clearStorage();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const m = (uid, role, extra = {}) => setDoc(doc(db, `orgs/${ORG}/members/${uid}`), {
      uid, role, status: 'active', displayName: uid, isMinor: false, ...extra,
    });
    await setDoc(doc(db, `orgs/${ORG}`), { name: 'Sunrise', slug: 'sunrise', type: 'school', status: 'active', ownerUid: 'admin1' });
    await m('admin1', 'admin');
    await m('teacher1', 'teacher');
    await m('teacher2', 'teacher');
    await m('learner1', 'learner');
    await m('learner2', 'learner');
    await m('parent1', 'parent');
    await setDoc(doc(db, `orgs/${ORG}/courses/${COURSE}`), {
      title: 'Maths', status: 'published', teacherIds: ['teacher1'], createdBy: 'teacher1',
    });
    await setDoc(doc(db, `orgs/${ORG}/courses/draft1`), {
      title: 'Draft', status: 'draft', teacherIds: ['teacher1'], createdBy: 'teacher1',
    });
    await setDoc(doc(db, `orgs/${ORG}/enrollments/${COURSE}_learner1`), { courseId: COURSE, learnerUid: 'learner1', enrolledBy: 'admin1' });
    await setDoc(doc(db, `orgs/${ORG}/enrollments/draft1_learner1`), { courseId: 'draft1', learnerUid: 'learner1', enrolledBy: 'admin1' });

    const st = ctx.storage();
    await st.ref(FILE).put(PDF, { contentType: 'application/pdf' });
    await st.ref(`orgs/${ORG}/courses/draft1/d_1.pdf`).put(PDF, { contentType: 'application/pdf' });
  });
});

const storageAs = (uid) => (uid ? env.authenticatedContext(uid) : env.unauthenticatedContext()).storage();
const upload = (uid, path, contentType = 'application/pdf', data = PDF) =>
  storageAs(uid).ref(path).put(data, { contentType }).then((s) => s);
const meta = (uid, path) => storageAs(uid).ref(path).getMetadata();
const remove = (uid, path) => storageAs(uid).ref(path).delete();

describe('lesson files: upload', () => {
  test('the course teacher and admins upload PDFs and videos', async () => {
    await assertSucceeds(upload('teacher1', `orgs/${ORG}/courses/${COURSE}/new.pdf`));
    await assertSucceeds(upload('teacher1', `orgs/${ORG}/courses/${COURSE}/v.mp4`, 'video/mp4'));
    await assertSucceeds(upload('admin1', `orgs/${ORG}/courses/${COURSE}/a.pdf`));
  });

  test('another teacher, learners, parents and signed-out users cannot upload', async () => {
    for (const who of ['teacher2', 'learner1', 'parent1', null]) {
      await assertFails(upload(who, `orgs/${ORG}/courses/${COURSE}/x.pdf`));
    }
  });

  test('only allowed file types', async () => {
    await assertFails(upload('teacher1', `orgs/${ORG}/courses/${COURSE}/x.txt`, 'text/plain'));
    await assertFails(upload('teacher1', `orgs/${ORG}/courses/${COURSE}/x.exe`, 'application/octet-stream'));
  });

  test('nothing can be written outside course and branding folders', async () => {
    await assertFails(upload('admin1', `orgs/${ORG}/other/x.pdf`));
    await assertFails(upload('admin1', 'x.pdf'));
  });
});

describe('lesson files: read and delete', () => {
  test('staff and enrolled learners of a published course read the file', async () => {
    await assertSucceeds(meta('teacher2', FILE));
    await assertSucceeds(meta('admin1', FILE));
    await assertSucceeds(meta('learner1', FILE));
  });

  test('a learner who is not enrolled, parents and signed-out users cannot read', async () => {
    for (const who of ['learner2', 'parent1', null]) await assertFails(meta(who, FILE));
  });

  test('enrolled learners cannot read files of a draft course', async () => {
    await assertFails(meta('learner1', `orgs/${ORG}/courses/draft1/d_1.pdf`));
  });

  test('only the course teacher and admins delete', async () => {
    await assertFails(remove('teacher2', FILE));
    await assertFails(remove('learner1', FILE));
    await assertSucceeds(remove('teacher1', FILE));
  });
});
