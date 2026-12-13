import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../data/content_repository.dart';
import '../../data/repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';
import '../codes/course_codes_sheet.dart';
import '../reports/course_report_screen.dart';
import 'course_form_dialog.dart';
import 'course_learners_sheet.dart';
import 'lesson_editor_screen.dart';

/// Opens the editor for one course (admins, and teachers listed on the course).
void openCourseEditor(BuildContext context, {required Membership me, required String courseId, required Repository repo}) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => CourseEditorScreen(me: me, courseId: courseId, repo: repo),
  ));
}

/// Creates a course from the form and opens it.
Future<void> createCourseFlow(BuildContext context, {required Membership me, required Repository repo}) async {
  final teachers = (await repo.watchMembers(me.orgId).first).where((m) => m.role == Roles.teacher).toList();
  if (!context.mounted) return;
  final isTeacher = me.role == Roles.teacher;
  final result = await showCourseForm(context, teachers: teachers, lockedTeacherId: isTeacher ? me.uid : null);
  if (result == null || !context.mounted) return;
  try {
    final id = await ContentRepository().createCourse(
      me.orgId,
      createdBy: me.uid,
      title: result.title,
      description: result.description,
      teacherIds: result.teacherIds,
      caps: result.caps,
    );
    if (context.mounted) openCourseEditor(context, me: me, courseId: id, repo: repo);
  } on FirebaseException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not create the course (${e.code}).')));
    }
  }
}

class CourseEditorScreen extends StatefulWidget {
  const CourseEditorScreen({super.key, required this.me, required this.courseId, required this.repo});

  final Membership me;
  final String courseId;
  final Repository repo;

  @override
  State<CourseEditorScreen> createState() => _CourseEditorScreenState();
}

class _CourseEditorScreenState extends State<CourseEditorScreen> {
  final _content = ContentRepository();
  late final String _orgId = widget.me.orgId;
  late final Stream<Course?> _course = _content.watchCourse(_orgId, widget.courseId);
  late final Stream<List<Lesson>> _lessons = _content.watchLessons(_orgId, widget.courseId);

  /// Shown while a drag-and-drop is being saved, so the list does not jump back.
  List<Lesson>? _pendingOrder;

  bool get _isAdmin => Roles.isAdmin(widget.me.role);

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _try(Future<void> Function() action, {String? done}) async {
    try {
      await action();
      if (done != null) _snack(done);
    } on FirebaseException catch (e) {
      _snack(e.code == 'permission-denied' ? 'You are not allowed to change this course.' : 'Could not save (${e.code}).');
    }
  }

  Future<void> _editDetails(Course course) async {
    final teachers = (await widget.repo.watchMembers(_orgId).first).where((m) => m.role == Roles.teacher).toList();
    if (!mounted) return;
    final r = await showCourseForm(
      context,
      course: course,
      teachers: teachers,
      lockedTeacherId: _isAdmin ? null : widget.me.uid,
    );
    if (r == null) return;
    await _try(
      () => _content.updateCourse(_orgId, course.id,
          title: r.title, description: r.description, caps: r.caps, teacherIds: r.teacherIds),
      done: 'Saved',
    );
  }

  Future<void> _setStatus(Course course, String status, List<Lesson> lessons) async {
    if (status == 'published' && !lessons.any((l) => l.isPublished)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('No published lessons yet'),
          content: const Text('Enrolled learners will see the course but no lessons. Publish anyway?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Publish')),
          ],
        ),
      );
      if (ok != true) return;
    }
    await _try(() => _content.updateCourse(_orgId, course.id, status: status), done: switch (status) {
      'published' => 'Published: enrolled learners can see it',
      'archived' => 'Archived: hidden from learners',
      _ => 'Back to draft: hidden from learners',
    });
  }

  void _openLesson(Lesson? lesson, List<Lesson> lessons) {
    final next = lessons.isEmpty ? 1 : lessons.map((l) => l.order).reduce((a, b) => a > b ? a : b) + 1;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LessonEditorScreen(
        orgId: _orgId,
        courseId: widget.courseId,
        content: _content,
        lesson: lesson,
        nextOrder: next,
      ),
    ));
  }

  Future<void> _deleteLesson(Lesson l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "${l.title}"?'),
        content: const Text('The lesson and its file are deleted. This cannot be undone. '
            'To hide it from learners instead, set it to draft.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) await _try(() => _content.deleteLesson(_orgId, widget.courseId, l), done: 'Lesson deleted');
  }

  Future<void> _reorder(List<Lesson> lessons, int oldIndex, int newIndex) async {
    // onReorderItem already gives the final position (no "-1" adjustment needed).
    final list = [...lessons];
    list.insert(newIndex, list.removeAt(oldIndex));
    setState(() => _pendingOrder = list);
    await _try(() => _content.reorderLessons(_orgId, widget.courseId, list.map((l) => l.id).toList()));
    if (mounted) setState(() => _pendingOrder = null);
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
    return StreamView<Course?>(
      stream: _course,
      builder: (context, course) {
        if (course == null) {
          return Scaffold(appBar: AppBar(), body: const EmptyMessage(icon: Icons.error_outline, text: 'Course not found.'));
        }
        return StreamView<List<Lesson>>(
          stream: _lessons,
          builder: (context, saved) {
            final lessons = _pendingOrder ?? saved;
            return Scaffold(
              appBar: AppBar(
                title: Text(course.title),
                actions: [
                  IconButton(
                    tooltip: 'Report',
                    icon: const Icon(Icons.insights_outlined),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => CourseReportScreen(
                        orgId: _orgId,
                        course: course,
                        limitLearnerReportTo: _isAdmin ? null : {course.id},
                      ),
                    )),
                  ),
                  IconButton(
                    tooltip: 'Learners',
                    icon: const Icon(Icons.groups_outlined),
                    onPressed: () => showCourseLearners(context, orgId: _orgId, course: course, repo: widget.repo),
                  ),
                  IconButton(
                    tooltip: 'Class codes',
                    icon: const Icon(Icons.key_rounded),
                    onPressed: () => showCourseCodes(context, orgId: _orgId, course: course, repo: widget.repo),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (v) => v == 'details' ? _editDetails(course) : _setStatus(course, v, saved),
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'details', child: Text('Edit details')),
                      if (!course.isPublished) const PopupMenuItem(value: 'published', child: Text('Publish')),
                      if (course.isPublished || course.isArchived)
                        const PopupMenuItem(value: 'draft', child: Text('Back to draft')),
                      if (!course.isArchived) const PopupMenuItem(value: 'archived', child: Text('Archive')),
                    ],
                  ),
                ],
              ),
              floatingActionButton: FloatingActionButton.extended(
                onPressed: () => _openLesson(null, saved),
                icon: const Icon(Icons.add),
                label: const Text('Add lesson'),
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _CourseHeader(course: course),
                  const Divider(height: 1),
                  Expanded(
                    child: lessons.isEmpty
                        ? const EmptyMessage(icon: Icons.menu_book, text: 'No lessons yet. Tap "Add lesson".')
                        : ReorderableListView.builder(
                            padding: const EdgeInsets.only(bottom: 88),
                            itemCount: lessons.length,
                            onReorderItem: (a, b) => _reorder(lessons, a, b),
                            itemBuilder: (context, i) {
                              final l = lessons[i];
                              return ListTile(
                                key: ValueKey(l.id),
                                leading: Icon(_icon(l.type)),
                                title: Text('${i + 1}. ${l.title}'),
                                subtitle: Text(LessonTypes.label(l.type)),
                                onTap: () => _openLesson(l, saved),
                                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                  ActionChip(
                                    label: Text(l.isPublished ? 'Published' : 'Draft'),
                                    avatar: Icon(l.isPublished ? Icons.visibility : Icons.visibility_off, size: 18),
                                    onPressed: () => _try(() => _content.setLessonStatus(
                                        _orgId, widget.courseId, l.id, l.isPublished ? 'draft' : 'published')),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete',
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () => _deleteLesson(l),
                                  ),
                                  const SizedBox(width: 32), // room for the drag handle
                                ]),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _CourseHeader extends StatelessWidget {
  const _CourseHeader({required this.course});
  final Course course;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (label, color) = switch (course.status) {
      'published' => ('Published', theme.colorScheme.primaryContainer),
      'archived' => ('Archived', theme.colorScheme.surfaceContainerHighest),
      _ => ('Draft: learners cannot see it', theme.colorScheme.tertiaryContainer),
    };
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          Chip(label: Text(label), backgroundColor: color),
          if (!course.caps.isEmpty) Chip(label: Text(course.caps.summary)),
        ]),
        if (course.description.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(course.description, maxLines: 3, overflow: TextOverflow.ellipsis),
        ],
      ]),
    );
  }
}
