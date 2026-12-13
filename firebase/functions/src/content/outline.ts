/**
 * Keeps a short outline of the published lessons on each course:
 *   courses/{courseId}.outline     = [{ id, title, type }, ...] in lesson order
 *   courses/{courseId}.lessonCount = number of published lessons
 *
 * Why: parents may read a published course, but not its lessons (rules). With the outline they
 * can see what their child has done, lesson by lesson, without access to the lesson content.
 * It also gives learners and reports the "x of y" total without reading every lesson.
 */
import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { db } from '../lib/db';

const MAX_OUTLINE = 300; // keeps the course document small

export async function rebuildOutline(orgId: string, courseId: string): Promise<void> {
  const courseRef = db.doc(`orgs/${orgId}/courses/${courseId}`);
  const lessons = await courseRef.collection('lessons').where('status', '==', 'published').orderBy('order').get();
  const outline = lessons.docs.slice(0, MAX_OUTLINE).map((d) => ({
    id: d.id,
    title: String(d.get('title') ?? ''),
    type: String(d.get('type') ?? 'text'),
  }));
  try {
    await courseRef.update({ outline, lessonCount: lessons.size });
  } catch (e: unknown) {
    if ((e as { code?: number }).code !== 5 /* NOT_FOUND: course deleted */) throw e;
  }
}

export const onLessonWritten = onDocumentWritten('orgs/{orgId}/courses/{courseId}/lessons/{lessonId}', async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  // Only title, type, order and status show in the outline; skip other edits (e.g. lesson text).
  const relevant = (d?: FirebaseFirestore.DocumentData) =>
    d ? JSON.stringify([d.title, d.type, d.order, d.status]) : '';
  if (relevant(before) === relevant(after)) return;
  await rebuildOutline(event.params.orgId, event.params.courseId);
});
