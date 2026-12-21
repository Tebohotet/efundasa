import 'package:efunda_chat/efunda_chat.dart' hide AuditEntry;
import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';
import '../chat/chat_pages.dart';

/// A parent's view of one child's progress in one course: every published lesson with a tick and
/// the date it was completed. Parents see titles only (from the course outline), not lesson content.
class ChildCourseScreen extends StatefulWidget {
  const ChildCourseScreen({
    super.key,
    required this.orgId,
    required this.child,
    required this.course,
    required this.repo,
  });

  final String orgId;
  final GuardianLink child;
  final Course course;
  final Repository repo;

  @override
  State<ChildCourseScreen> createState() => _ChildCourseScreenState();
}

class _ChildCourseScreenState extends State<ChildCourseScreen> {
  late final Stream<List<Progress>> _progress = widget.repo.watchProgress(widget.orgId, widget.child.learnerUid);

  static IconData _icon(String type) => switch (type) {
        LessonTypes.text => Icons.article_outlined,
        LessonTypes.pdf => Icons.picture_as_pdf_outlined,
        LessonTypes.video => Icons.movie_outlined,
        LessonTypes.link => Icons.link,
        LessonTypes.live => Icons.videocam_outlined,
        _ => Icons.help_outline,
      };

  static String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final course = widget.course;
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.child.learnerDisplayName} · ${course.title}'),
        actions: [
          IconButton(
            tooltip: 'Message the teacher',
            icon: const Icon(Icons.chat_bubble_outline),
            onPressed: () => ChatButton.start(
              context,
              to: '@teacher',
              about: ChatContext('learner', '${widget.orgId}/${widget.child.learnerUid}/${course.id}',
                  title: '${widget.child.learnerDisplayName} · ${course.title}'),
              onOpen: openChat,
            ),
          ),
        ],
      ),
      body: StreamView<List<Progress>>(
        stream: _progress,
        builder: (context, progress) {
          final byLesson = {
            for (final p in progress.where((p) => p.courseId == course.id && p.completed)) p.lessonId: p,
          };
          final outline = course.outline;
          if (outline.isEmpty) {
            return const EmptyMessage(icon: Icons.hourglass_empty, text: 'The teacher has not published lessons yet.');
          }
          final done = outline.where((l) => byLesson.containsKey(l.id)).length;
          return ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (!course.caps.isEmpty) Text(course.caps.summary, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 8),
                  Text('$done of ${outline.length} lessons completed', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: done / outline.length),
                ]),
              ),
              const Divider(),
              for (var i = 0; i < outline.length; i++)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: byLesson.containsKey(outline[i].id) ? Theme.of(context).colorScheme.primary : null,
                    foregroundColor: byLesson.containsKey(outline[i].id) ? Theme.of(context).colorScheme.onPrimary : null,
                    child: byLesson.containsKey(outline[i].id) ? const Icon(Icons.check) : Text('${i + 1}'),
                  ),
                  title: Text(outline[i].title),
                  subtitle: Row(children: [
                    Icon(_icon(outline[i].type), size: 16),
                    const SizedBox(width: 4),
                    Text(switch (byLesson[outline[i].id]?.completedAt) {
                      final DateTime d => 'Completed ${_date(d)}',
                      _ => byLesson.containsKey(outline[i].id) ? 'Completed' : 'Not yet',
                    }),
                  ]),
                ),
            ],
          );
        },
      ),
    );
  }
}
