// Step 6: the lesson outline on each course is kept up to date by a Firestore trigger.
// Run with `npm run test:functions` (same emulators as the other function tests).
import assert from 'node:assert/strict';
import { before, describe, test } from 'node:test';
import { initializeApp as adminInit } from 'firebase-admin/app';
import { getFirestore as adminFirestore } from 'firebase-admin/firestore';

process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8080';
adminInit({ projectId: 'demo-efundasa' });
const adb = adminFirestore();

const ORG = 'fx-content';
const COURSE = `orgs/${ORG}/courses/c1`;

/** Waits until the course outline matches, because triggers run a moment after the write. */
async function waitForOutline(expectedIds, timeoutMs = 15000) {
  const start = Date.now();
  let last;
  while (Date.now() - start < timeoutMs) {
    last = (await adb.doc(COURSE).get()).data();
    const ids = (last?.outline ?? []).map((l) => l.id);
    if (JSON.stringify(ids) === JSON.stringify(expectedIds) && last?.lessonCount === expectedIds.length) return last;
    await new Promise((r) => setTimeout(r, 300));
  }
  assert.fail(`outline was ${JSON.stringify(last?.outline)}; expected ids ${JSON.stringify(expectedIds)}`);
}

const lesson = (id, order, status, title = id) => adb.doc(`${COURSE}/lessons/${id}`).set({
  title, order, type: 'text', body: 'x', status, downloadable: true,
});

before(async () => {
  await adb.doc(`orgs/${ORG}`).set({ name: 'FX Content', type: 'school', status: 'active', ownerUid: 'x' });
  await adb.doc(COURSE).set({ title: 'Course', status: 'published', teacherIds: [], createdBy: 'x' });
});

describe('course outline (trigger)', () => {
  test('lists published lessons in order, skips drafts', async () => {
    await lesson('b', 2, 'published', 'Second');
    await lesson('a', 1, 'published', 'First');
    await lesson('d', 3, 'draft');
    const c = await waitForOutline(['a', 'b']);
    assert.deepEqual(c.outline[0], { id: 'a', title: 'First', type: 'text' });
  });

  test('publishing, renaming, reordering and deleting update the outline', async () => {
    await adb.doc(`${COURSE}/lessons/d`).update({ status: 'published' });
    await waitForOutline(['a', 'b', 'd']);
    await adb.doc(`${COURSE}/lessons/d`).update({ order: 0 });
    await waitForOutline(['d', 'a', 'b']);
    await adb.doc(`${COURSE}/lessons/a`).update({ title: 'First (new)' });
    const c = await waitForOutline(['d', 'a', 'b']);
    // the title change may land a moment later than the order
    const start = Date.now();
    let title = c.outline[1].title;
    while (title !== 'First (new)' && Date.now() - start < 10000) {
      await new Promise((r) => setTimeout(r, 300));
      title = (await adb.doc(COURSE).get()).get('outline')[1].title;
    }
    assert.equal(title, 'First (new)');
    await adb.doc(`${COURSE}/lessons/b`).delete();
    await waitForOutline(['d', 'a']);
  });
});
