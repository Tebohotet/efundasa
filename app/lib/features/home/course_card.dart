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
  });

  final String orgId;
  final String courseId;
  final Repository repo;
  final int completedLessons;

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
              if (course.capsSubject != null) course.capsSubject!,
              if (course.capsGrade != null) 'Grade ${course.capsGrade}',
              '${widget.completedLessons} lesson${widget.completedLessons == 1 ? '' : 's'} completed',
            ].join(' · ')),
          ),
        );
      },
    );
  }
}
