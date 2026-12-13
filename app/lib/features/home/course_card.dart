import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';

/// Loads one course and shows it with the number of completed lessons.
/// Hidden when the course is not visible (e.g. moved back to draft).
class CourseCard extends StatefulWidget {
  const CourseCard({
    super.key,
    required this.orgId,
    required this.courseId,
    required this.repo,
    required this.completedLessons,
    this.onOpen,
  });

  final String orgId;
  final String courseId;
  final Repository repo;
  final int completedLessons;

  /// Learners open the course; parents only see the summary.
  final void Function(Course course)? onOpen;

  @override
  State<CourseCard> createState() => _CourseCardState();
}

class _CourseCardState extends State<CourseCard> {
  late Future<Course?> _course = widget.repo.getCourse(widget.orgId, widget.courseId);

  @override
  void didUpdateWidget(CourseCard old) {
    super.didUpdateWidget(old);
    if (old.courseId != widget.courseId || old.orgId != widget.orgId) {
      _course = widget.repo.getCourse(widget.orgId, widget.courseId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Course?>(
      future: _course,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const ListTile(leading: Icon(Icons.menu_book), title: LinearProgressIndicator());
        }
        final course = snap.data;
        if (course == null) return const SizedBox.shrink();
        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: ListTile(
            leading: const Icon(Icons.menu_book),
            title: Text(course.title),
            subtitle: Text([
              if (!course.caps.isEmpty) course.caps.summary,
              '${widget.completedLessons} lesson${widget.completedLessons == 1 ? '' : 's'} completed',
            ].join(' · ')),
            trailing: widget.onOpen == null ? null : const Icon(Icons.chevron_right),
            onTap: widget.onOpen == null ? null : () => widget.onOpen!(course),
          ),
        );
      },
    );
  }
}
