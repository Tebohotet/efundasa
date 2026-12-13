import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/models.dart';

/// One learner in one course.
class LearnerCourseRow {
  LearnerCourseRow({
    required this.learner,
    required this.course,
    required this.completed,
    required this.total,
    required this.lastActive,
  });

  final Membership learner;
  final Course course;
  final int completed;

  /// Published lessons in the course (null if the outline is not known yet).
  final int? total;
  final DateTime? lastActive;

  int? get percent => (total == null || total == 0) ? null : ((completed / total!) * 100).round();

  /// Inactive = never active, or not active in the last [days] days.
  bool inactiveFor(int days) =>
      lastActive == null || DateTime.now().difference(lastActive!) > Duration(days: days);
}

/// Totals for one course on the dashboard.
class CourseSummary {
  CourseSummary({required this.course, required this.rows});
  final Course course;
  final List<LearnerCourseRow> rows;

  int get enrolled => rows.length;
  int get activeThisWeek => rows.where((r) => !r.inactiveFor(7)).length;
  int? get averagePercent {
    final p = rows.map((r) => r.percent).whereType<int>().toList();
    return p.isEmpty ? null : (p.reduce((a, b) => a + b) / p.length).round();
  }
}

/// Everything a report needs, read once (not live). Fine for a school; for very large
/// organisations this should move to totals kept by Cloud Functions (see decision D29).
class OrgReport {
  OrgReport({required this.courses, required this.members, required this.rows});

  final List<Course> courses;
  final List<Membership> members;
  final List<LearnerCourseRow> rows;

  List<Membership> get learners => members.where((m) => m.role == Roles.learner && !m.isDevice).toList();
  List<Membership> get devices => members.where((m) => m.isDevice).toList();

  int get activeLearnersThisWeek =>
      rows.where((r) => !r.inactiveFor(7)).map((r) => r.learner.uid).toSet().length;

  CourseSummary summaryOf(Course c) => CourseSummary(course: c, rows: rows.where((r) => r.course.id == c.id).toList());

  List<LearnerCourseRow> rowsForLearner(String uid) => rows.where((r) => r.learner.uid == uid).toList();
}

/// Reads progress data for teachers and admins. The rules allow staff to read members,
/// enrolments, progress and courses of their organisation; the app shows teachers only their courses.
class ReportRepository {
  ReportRepository({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _c(String orgId, String name) =>
      _db.collection('orgs').doc(orgId).collection(name);

  /// Loads the report for the whole organisation, or only [courseIds] (teachers).
  Future<OrgReport> load(String orgId, {Set<String>? courseIds}) async {
    final results = await Future.wait([
      _c(orgId, 'courses').get(),
      _c(orgId, 'members').get(),
      _c(orgId, 'enrollments').get(),
      _c(orgId, 'progress').get(),
    ]);
    final courses = results[0].docs.map(Course.fromDoc).where((c) => courseIds == null || courseIds.contains(c.id)).toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    final courseById = {for (final c in courses) c.id: c};
    final members = results[1].docs.map(Membership.fromDoc).toList();
    final memberById = {for (final m in members) m.uid: m};
    final enrollments = results[2].docs.map(Enrollment.fromDoc);

    // learnerUid|courseId -> completed lesson ids and last activity
    final done = <String, Set<String>>{};
    final last = <String, DateTime>{};
    for (final p in results[3].docs.map(Progress.fromDoc)) {
      final key = '${p.learnerUid}|${p.courseId}';
      if (p.completed) (done[key] ??= <String>{}).add(p.lessonId);
      final t = p.updatedAt;
      if (t != null && (last[key] == null || t.isAfter(last[key]!))) last[key] = t;
    }

    final rows = <LearnerCourseRow>[];
    for (final e in enrollments) {
      final course = courseById[e.courseId];
      final learner = memberById[e.learnerUid];
      if (course == null || learner == null) continue;
      final key = '${e.learnerUid}|${e.courseId}';
      final ids = done[key] ?? const <String>{};
      final completed = course.outline.isEmpty ? ids.length : course.outline.where((l) => ids.contains(l.id)).length;
      rows.add(LearnerCourseRow(
        learner: learner,
        course: course,
        completed: completed,
        total: course.lessonCount,
        lastActive: last[key],
      ));
    }
    rows.sort((a, b) => a.learner.displayName.toLowerCase().compareTo(b.learner.displayName.toLowerCase()));
    return OrgReport(courses: courses, members: members, rows: rows);
  }
}
