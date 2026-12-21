/**
 * Streaks, points and badges, worked out on the server when a learner completes a lesson:
 *   orgs/{orgId}/engagement/{learnerUid} = { xp, streak, bestStreak, lastActiveDate, lessonsCompleted,
 *                                            coursesCompleted, badges, updatedAt }
 *
 * Why on the server: a learner cannot give themself points, and it also works for classroom devices.
 * Points for a lesson or a course are given once only, even if it is un-ticked and ticked again:
 * orgs/{orgId}/engagement/{uid}/awarded/{lessonId | course_<courseId>} records what was given.
 */
import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { FieldValue } from 'firebase-admin/firestore';
import { db } from '../lib/db';
import { EMPTY, applyLessonComplete, dayKey, type EngagementDoc } from './rules';

export async function recordLessonComplete(
  orgId: string, learnerUid: string, courseId: string, lessonId: string, now = new Date(),
): Promise<boolean> {
  const engRef = db.doc(`orgs/${orgId}/engagement/${learnerUid}`);
  const lessonMark = engRef.collection('awarded').doc(lessonId);
  const courseMark = engRef.collection('awarded').doc(`course_${courseId}`);
  const course = db.doc(`orgs/${orgId}/courses/${courseId}`);
  const done = db.collection(`orgs/${orgId}/progress`)
    .where('learnerUid', '==', learnerUid).where('courseId', '==', courseId).where('completed', '==', true);

  return db.runTransaction(async (tx) => {
    const [mark, cMark, engSnap, courseSnap, doneSnap] = await Promise.all([
      tx.get(lessonMark), tx.get(courseMark), tx.get(engRef), tx.get(course), tx.get(done),
    ]);
    if (mark.exists) return false; // points for this lesson were already given

    const lessonCount = Number(courseSnap.get('lessonCount') ?? 0);
    const outlineIds = ((courseSnap.get('outline') as { id: string }[] | undefined) ?? []).map((l) => l.id);
    // Count only lessons that are still published (in the outline), so old lessons do not count.
    const doneIds = new Set(doneSnap.docs.map((d) => String(d.get('lessonId'))));
    const doneInOutline = outlineIds.filter((id) => doneIds.has(id)).length;
    const courseDone = !cMark.exists && lessonCount > 0 && doneInOutline >= lessonCount;

    const prev: EngagementDoc = { ...EMPTY, ...(engSnap.data() as Partial<EngagementDoc> | undefined) };
    const next = applyLessonComplete(prev, dayKey(now), courseDone);

    tx.set(engRef, { ...next, learnerUid, updatedAt: FieldValue.serverTimestamp() });
    tx.set(lessonMark, { courseId, at: FieldValue.serverTimestamp() });
    if (courseDone) tx.set(courseMark, { at: FieldValue.serverTimestamp() });
    return true;
  });
}

export const onProgressWritten = onDocumentWritten('orgs/{orgId}/progress/{progressId}', async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  if (!after || after.completed !== true || before?.completed === true) return;
  const learnerUid = String(after.learnerUid ?? '');
  const courseId = String(after.courseId ?? '');
  const lessonId = String(after.lessonId ?? '');
  if (!learnerUid || !courseId || !lessonId) return;
  await recordLessonComplete(event.params.orgId, learnerUid, courseId, lessonId);
});
