import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';
import '../learn/course_viewer_screen.dart';
import 'course_card.dart';

/// Learner (or classroom device): enrolled courses; tap one to open its lessons.
class LearnerHome extends StatelessWidget {
  const LearnerHome({super.key, required this.membership, required this.repo});

  final Membership membership;
  final Repository repo;

  @override
  Widget build(BuildContext context) {
    return LearnerCourses(
      orgId: membership.orgId,
      learnerUid: membership.uid,
      repo: repo,
      heading: membership.isDevice ? 'Courses on this device' : 'My courses',
      onOpen: (course) => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => CourseViewerScreen(me: membership, course: course, repo: repo),
      )),
    );
  }
}

/// Shared by the learner screen and the parent screen (for one child).
/// Stateful so the Firestore listeners are created once, not on every rebuild.
class LearnerCourses extends StatefulWidget {
  const LearnerCourses({
    super.key,
    required this.orgId,
    required this.learnerUid,
    required this.repo,
    required this.heading,
    this.shrinkWrap = false,
    this.onOpen,
    this.showLastActivity = false,
  });

  final String orgId;
  final String learnerUid;
  final Repository repo;
  final String heading;
  final bool shrinkWrap;

  /// What tapping a course does: the lesson viewer for learners, the progress page for parents.
  final void Function(Course course)? onOpen;

  /// Parents see when the child last did something in each course.
  final bool showLastActivity;

  @override
  State<LearnerCourses> createState() => _LearnerCoursesState();
}

class _LearnerCoursesState extends State<LearnerCourses> {
  late final Stream<List<Enrollment>> _enrollments =
      widget.repo.watchEnrollments(widget.orgId, widget.learnerUid);
  late final Stream<List<Progress>> _progress =
      widget.repo.watchProgress(widget.orgId, widget.learnerUid);

  @override
  Widget build(BuildContext context) {
    return StreamView<List<Enrollment>>(
      stream: _enrollments,
      builder: (context, enrollments) => StreamView<List<Progress>>(
        stream: _progress,
        builder: (context, progress) {
          if (enrollments.isEmpty) {
            return const EmptyMessage(icon: Icons.menu_book, text: 'Not enrolled in any courses yet.');
          }
          Set<String> doneIn(String courseId) =>
              progress.where((p) => p.courseId == courseId && p.completed).map((p) => p.lessonId).toSet();
          DateTime? lastIn(String courseId) {
            DateTime? last;
            for (final p in progress.where((p) => p.courseId == courseId)) {
              final t = p.updatedAt;
              if (t != null && (last == null || t.isAfter(last))) last = t;
            }
            return last;
          }
          return ListView(
            shrinkWrap: widget.shrinkWrap,
            physics: widget.shrinkWrap ? const NeverScrollableScrollPhysics() : null,
            children: [
              SectionTitle(widget.heading),
              for (final e in enrollments)
                CourseCard(
                  key: ValueKey(e.courseId),
                  orgId: widget.orgId,
                  courseId: e.courseId,
                  repo: widget.repo,
                  completedLessonIds: doneIn(e.courseId),
                  lastActivity: widget.showLastActivity ? lastIn(e.courseId) : null,
                  onOpen: widget.onOpen,
                ),
            ],
          );
        },
      ),
    );
  }
}
