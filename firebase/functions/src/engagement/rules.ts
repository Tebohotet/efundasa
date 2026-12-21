/**
 * Points, streaks and badges: the pure rules, kept apart from Firestore so they can be unit tested.
 * The same numbers are shown in the app by efunda_core (Engagement, EngagementCard).
 */

export const POINTS = {
  lessonComplete: 10,
  courseComplete: 50,
} as const;

export interface EngagementDoc {
  xp: number;
  streak: number;
  bestStreak: number;
  lastActiveDate: string | null; // 'YYYY-MM-DD', South African time
  lessonsCompleted: number;
  coursesCompleted: number;
  badges: string[];
}

export const EMPTY: EngagementDoc = {
  xp: 0, streak: 0, bestStreak: 0, lastActiveDate: null, lessonsCompleted: 0, coursesCompleted: 0, badges: [],
};

/** 'YYYY-MM-DD' in South Africa (UTC+2 all year, no daylight saving). */
export function dayKey(now: Date, utcOffsetHours = 2): string {
  return new Date(now.getTime() + utcOffsetHours * 3600_000).toISOString().slice(0, 10);
}

export function dayBefore(day: string): string {
  const d = new Date(`${day}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() - 1);
  return d.toISOString().slice(0, 10);
}

/** Badges earned by these totals. Badges are never taken away once earned. */
export function earnedBadges(e: EngagementDoc): string[] {
  const out: string[] = [];
  if (e.lessonsCompleted >= 1) out.push('first_lesson');
  if (e.bestStreak >= 7) out.push('week_streak');
  if (e.bestStreak >= 30) out.push('month_streak');
  if (e.xp >= 100) out.push('xp_100');
  if (e.xp >= 1000) out.push('xp_1000');
  if (e.coursesCompleted >= 1) out.push('first_course');
  if (e.coursesCompleted >= 5) out.push('five_courses');
  return out;
}

/**
 * New totals after a lesson is completed (for the first time) on [today].
 * [courseDone]: that lesson finished the course (also only counted once).
 */
export function applyLessonComplete(prev: EngagementDoc, today: string, courseDone: boolean): EngagementDoc {
  let streak: number;
  if (prev.lastActiveDate === today) streak = Math.max(prev.streak, 1);
  else if (prev.lastActiveDate === dayBefore(today)) streak = prev.streak + 1;
  else streak = 1;

  const next: EngagementDoc = {
    xp: prev.xp + POINTS.lessonComplete + (courseDone ? POINTS.courseComplete : 0),
    streak,
    bestStreak: Math.max(prev.bestStreak, streak),
    lastActiveDate: today,
    lessonsCompleted: prev.lessonsCompleted + 1,
    coursesCompleted: prev.coursesCompleted + (courseDone ? 1 : 0),
    badges: prev.badges,
  };
  next.badges = [...new Set([...prev.badges, ...earnedBadges(next)])];
  return next;
}
