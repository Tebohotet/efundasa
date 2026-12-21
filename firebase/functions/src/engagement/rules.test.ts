import assert from 'node:assert/strict';
import { describe, test } from 'node:test';
import { EMPTY, applyLessonComplete, dayBefore, dayKey } from './rules';

describe('engagement rules', () => {
  test('dayKey is South African time', () => {
    assert.equal(dayKey(new Date('2026-12-17T21:59:00Z')), '2026-12-17');
    assert.equal(dayKey(new Date('2026-12-17T22:00:00Z')), '2026-12-18');
    assert.equal(dayBefore('2027-01-01'), '2026-12-31');
    assert.equal(dayBefore('2028-03-01'), '2028-02-29');
  });

  test('first lesson: 10 points, streak 1, first badge', () => {
    const e = applyLessonComplete(EMPTY, '2026-12-17', false);
    assert.deepEqual([e.xp, e.streak, e.lessonsCompleted, e.badges], [10, 1, 1, ['first_lesson']]);
  });

  test('same day keeps the streak, next day adds one, a gap starts again', () => {
    let e = applyLessonComplete(EMPTY, '2026-12-17', false);
    e = applyLessonComplete(e, '2026-12-17', false);
    assert.equal(e.streak, 1);
    e = applyLessonComplete(e, '2026-12-18', false);
    assert.equal(e.streak, 2);
    e = applyLessonComplete(e, '2026-12-20', false);
    assert.equal(e.streak, 1);
    assert.equal(e.bestStreak, 2);
  });

  test('7 days in a row gives the week badge; it stays after the streak breaks', () => {
    let e = EMPTY;
    for (let d = 1; d <= 7; d++) e = applyLessonComplete(e, `2026-12-0${d}`, false);
    assert.ok(e.badges.includes('week_streak'));
    e = applyLessonComplete(e, '2026-12-20', false);
    assert.equal(e.streak, 1);
    assert.ok(e.badges.includes('week_streak'));
  });

  test('finishing a course adds 50 points and the course badge', () => {
    const e = applyLessonComplete(EMPTY, '2026-12-17', true);
    assert.equal(e.xp, 60);
    assert.equal(e.coursesCompleted, 1);
    assert.ok(e.badges.includes('first_course'));
  });
});
