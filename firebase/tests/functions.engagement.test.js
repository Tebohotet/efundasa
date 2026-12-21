// Template: streaks, points and badges are worked out by a Firestore trigger when a lesson is completed.
// Run with `npm run test:functions` (same emulators as the other function tests).
import assert from 'node:assert/strict';
import { before, describe, test } from 'node:test';
import { initializeApp as adminInit } from 'firebase-admin/app';
import { getFirestore as adminFirestore } from 'firebase-admin/firestore';

process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8080';
adminInit({ projectId: 'demo-efundasa' });
const adb = adminFirestore();

const ORG = 'fx-engagement';
const COURSE = 'c1';
const ENG = (uid) => `orgs/${ORG}/engagement/${uid}`;

/** Triggers run a moment after the write: wait until the check passes. */
async function waitFor(path, check, timeoutMs = 15000) {
  const start = Date.now();
  let last;
  while (Date.now() - start < timeoutMs) {
    last = (await adb.doc(path).get()).data();
    if (last && check(last)) return last;
    await new Promise((r) => setTimeout(r, 300));
  }
  assert.fail(`${path} was ${JSON.stringify(last)}`);
}

const progress = (uid, lessonId, completed) => adb.doc(`orgs/${ORG}/progress/${uid}_${lessonId}`).set({
  learnerUid: uid, courseId: COURSE, lessonId, completed,
});

before(async () => {
  await adb.doc(`orgs/${ORG}`).set({ name: 'FX Engagement', type: 'school', status: 'active', ownerUid: 'x' });
  // The outline and lessonCount are what the course trigger keeps; set them directly here.
  await adb.doc(`orgs/${ORG}/courses/${COURSE}`).set({
    title: 'Course', status: 'published', teacherIds: [], createdBy: 'x',
    outline: [{ id: 'a', title: 'A', type: 'text' }, { id: 'b', title: 'B', type: 'text' }], lessonCount: 2,
  });
});

describe('streaks and points (trigger)', () => {
  test('first lesson: 10 points, streak 1, first badge', async () => {
    await progress('u1', 'a', true);
    const e = await waitFor(ENG('u1'), (d) => d.xp === 10);
    assert.equal(e.streak, 1);
    assert.equal(e.lessonsCompleted, 1);
    assert.deepEqual(e.badges, ['first_lesson']);
    assert.match(e.lastActiveDate, /^\d{4}-\d{2}-\d{2}$/);
  });

  test('un-ticking and ticking again gives no extra points', async () => {
    await progress('u1', 'a', false);
    await progress('u1', 'a', true);
    await new Promise((r) => setTimeout(r, 2500));
    assert.equal((await adb.doc(ENG('u1')).get()).get('xp'), 10);
  });

  test('finishing the last lesson completes the course: +10 +50 and the course badge', async () => {
    await progress('u1', 'b', true);
    const e = await waitFor(ENG('u1'), (d) => d.xp === 70);
    assert.equal(e.coursesCompleted, 1);
    assert.ok(e.badges.includes('first_course'));
  });

  test('a lesson saved as not completed gives nothing', async () => {
    await progress('u2', 'a', false);
    await new Promise((r) => setTimeout(r, 2500));
    assert.equal((await adb.doc(ENG('u2')).get()).exists, false);
  });
});
