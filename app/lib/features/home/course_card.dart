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
    required this.completedLessonIds,
    this.lastActivity,
    this.onOpen,
  });

  final String orgId;
  final String courseId;
  final Repository repo;
  /// Lessons this learner marked complete in this course.
  final Set<String> completedLessonIds;

  /// Last time the learner marked anything in this course (shown to parents).
  final DateTime? lastActivity;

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
        // Count only lessons that are still published, when the outline is known.
        final total = course.lessonCount;
        final done = course.outline.isEmpty
            ? widget.completedLessonIds.length
            : course.outline.where((l) => widget.completedLessonIds.contains(l.id)).length;
        final last = widget.lastActivity;
        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: ListTile(
            leading: const Icon(Icons.menu_book),
            title: Text(course.title),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text([
                  if (!course.caps.isEmpty) course.caps.summary,
                  total == null
                      ? '$done lesson${done == 1 ? '' : 's'} completed'
                      : '$done of $total lessons completed',
                  if (last != null) 'last active ${_date(last)}',
                ].join(' · ')),
                if (total != null && total > 0) ...[
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: done / total),
                ],
              ],
            ),
            trailing: widget.onOpen == null ? null : const Icon(Icons.chevron_right),
            onTap: widget.onOpen == null ? null : () => widget.onOpen!(course),
          ),
        );
      },
    );
  }
}

String _date(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'today';
  if (diff == 1) return 'yesterday';
  return '${d.day}/${d.month}/${d.year}';
}
