import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:efunda_chat/efunda_chat.dart' hide AuditEntry;
import 'package:flutter/material.dart';

import '../../data/learning_repository.dart';
import '../../data/repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';
import '../chat/chat_pages.dart';
import 'lesson_viewer_screen.dart';

/// A learner's view of one course: published lessons in order, ticks for completed ones,
/// "x of y" progress, and saving PDF/video lessons for offline use.
class CourseViewerScreen extends StatefulWidget {
  const CourseViewerScreen({
    super.key,
    required this.me,
    required this.course,
    required this.repo,
  });

  final Membership me;
  final Course course;
  final Repository repo;

  @override
  State<CourseViewerScreen> createState() => _CourseViewerScreenState();
}

class _CourseViewerScreenState extends State<CourseViewerScreen> {
  final _learning = LearningRepository();
  late final String _orgId = widget.me.orgId;
  late final Stream<List<Lesson>> _lessons = _learning.watchPublishedLessons(_orgId, widget.course.id);
  late final Stream<List<Progress>> _progress = widget.repo.watchProgress(_orgId, widget.me.uid);

  /// Storage paths saved on this device, and downloads in progress (path -> 0..1).
  final _saved = <String>{};
  final _downloading = <String, double>{};

  Future<void> _refreshSaved(List<Lesson> lessons) async {
    if (!LearningRepository.offlineSupported) return;
    final found = <String>{};
    for (final l in lessons) {
      final p = l.storagePath;
      if (p != null && await _learning.offline.localPath(_orgId, widget.course.id, p) != null) found.add(p);
    }
    if (mounted && (found.length != _saved.length || !found.containsAll(_saved))) {
      setState(() => _saved
        ..clear()
        ..addAll(found));
    }
  }

  Future<void> _save(Lesson l) async {
    final p = l.storagePath;
    if (p == null || _downloading.containsKey(p)) return;
    setState(() => _downloading[p] = 0);
    try {
      await _learning.saveOffline(_orgId, widget.course.id, p,
          onProgress: (v) {
        if (mounted) setState(() => _downloading[p] = v);
      });
      if (mounted) setState(() => _saved.add(p));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not save "${l.title}". Check the connection and try again.')));
      }
    } finally {
      if (mounted) setState(() => _downloading.remove(p));
    }
  }

  Future<void> _saveAll(List<Lesson> lessons) async {
    for (final l in lessons.where(_canSave)) {
      if (!_saved.contains(l.storagePath)) await _save(l);
    }
  }

  bool _canSave(Lesson l) =>
      LearningRepository.offlineSupported && l.downloadable && LessonTypes.usesFile(l.type) && l.storagePath != null;

  void _open(List<Lesson> lessons, int index) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LessonViewerScreen(
        me: widget.me,
        courseId: widget.course.id,
        lessons: lessons,
        index: index,
        learning: _learning,
      ),
    ));
  }

  static IconData _icon(String type) => switch (type) {
        LessonTypes.text => Icons.article_outlined,
        LessonTypes.pdf => Icons.picture_as_pdf_outlined,
        LessonTypes.video => Icons.movie_outlined,
        LessonTypes.link => Icons.link,
        LessonTypes.live => Icons.videocam_outlined,
        _ => Icons.help_outline,
      };

  @override
  Widget build(BuildContext context) {
    final course = widget.course;
    return Scaffold(
      appBar: AppBar(
        title: Text(course.title),
        actions: [
          // Chat only for learners with their own login (not class codes or classroom devices).
          if (!widget.me.hasNoLogin) ...[
            IconButton(
              tooltip: 'Class chat',
              icon: const Icon(Icons.forum_outlined),
              onPressed: () => openClassChat(context, orgId: _orgId, courseId: course.id, courseTitle: course.title),
            ),
            FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              future: FirebaseFirestore.instance.collection('orgs').doc(_orgId).get(),
              builder: (context, snap) {
                final chat = snap.data?.data()?['settings'] is Map ? (snap.data!.data()!['settings'] as Map)['chat'] : null;
                if (chat is! Map || chat['teacherLearner'] != true) return const SizedBox.shrink();
                return IconButton(
                  tooltip: 'Message my teacher',
                  icon: const Icon(Icons.chat_bubble_outline),
                  onPressed: () => ChatButton.start(
                    context,
                    to: '@teacher',
                    about: ChatContext('course', '$_orgId/${course.id}', title: course.title),
                    onOpen: openChat,
                  ),
                );
              },
            ),
          ],
        ],
      ),
      body: StreamView<List<Lesson>>(
        stream: _lessons,
        builder: (context, lessons) {
          _refreshSaved(lessons);
          return StreamView<List<Progress>>(
            stream: _progress,
            builder: (context, progress) {
              final done = progress.where((p) => p.courseId == course.id && p.completed).map((p) => p.lessonId).toSet();
              final doneHere = lessons.where((l) => done.contains(l.id)).length;
              final savable = lessons.where(_canSave).toList();
              final allSaved = savable.every((l) => _saved.contains(l.storagePath));
              if (lessons.isEmpty) {
                return const EmptyMessage(icon: Icons.hourglass_empty, text: 'No lessons yet. Check again later.');
              }
              return ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (!course.caps.isEmpty) Text(course.caps.summary, style: Theme.of(context).textTheme.bodySmall),
                      if (course.description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(course.description),
                      ],
                      const SizedBox(height: 12),
                      Text('$doneHere of ${lessons.length} lessons completed'),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(value: lessons.isEmpty ? 0 : doneHere / lessons.length),
                      if (savable.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        allSaved
                            ? const Row(children: [
                                Icon(Icons.offline_pin, size: 18),
                                SizedBox(width: 6),
                                Text('All files saved on this device'),
                              ])
                            : OutlinedButton.icon(
                                onPressed: _downloading.isEmpty ? () => _saveAll(lessons) : null,
                                icon: const Icon(Icons.download_for_offline_outlined),
                                label: Text('Save ${savable.length} file${savable.length == 1 ? '' : 's'} for offline use'),
                              ),
                      ],
                    ]),
                  ),
                  const Divider(),
                  for (var i = 0; i < lessons.length; i++)
                    _LessonRow(
                      number: i + 1,
                      lesson: lessons[i],
                      icon: _icon(lessons[i].type),
                      completed: done.contains(lessons[i].id),
                      saved: _saved.contains(lessons[i].storagePath),
                      downloading: _downloading[lessons[i].storagePath],
                      onSave: _canSave(lessons[i]) ? () => _save(lessons[i]) : null,
                      onOpen: () => _open(lessons, i),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({
    required this.number,
    required this.lesson,
    required this.icon,
    required this.completed,
    required this.saved,
    required this.downloading,
    required this.onSave,
    required this.onOpen,
  });

  final int number;
  final Lesson lesson;
  final IconData icon;
  final bool completed;
  final bool saved;
  final double? downloading;
  final VoidCallback? onSave;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    Widget? trailing;
    if (downloading != null) {
      trailing = SizedBox(width: 24, height: 24, child: CircularProgressIndicator(value: downloading, strokeWidth: 3));
    } else if (saved) {
      trailing = const Tooltip(message: 'Saved on this device', child: Icon(Icons.offline_pin));
    } else if (onSave != null) {
      trailing = IconButton(tooltip: 'Save for offline use', icon: const Icon(Icons.download_outlined), onPressed: onSave);
    }
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: completed ? Theme.of(context).colorScheme.primary : null,
        foregroundColor: completed ? Theme.of(context).colorScheme.onPrimary : null,
        child: completed ? const Icon(Icons.check) : Text('$number'),
      ),
      title: Text(lesson.title),
      subtitle: Row(children: [
        Icon(icon, size: 16),
        const SizedBox(width: 4),
        Flexible(child: Text(LessonTypes.label(lesson.type), overflow: TextOverflow.ellipsis)),
      ]),
      trailing: trailing,
      onTap: onOpen,
    );
  }
}
