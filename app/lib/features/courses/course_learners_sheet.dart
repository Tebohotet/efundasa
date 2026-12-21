import 'dart:math' as math;

import 'package:efunda_chat/efunda_chat.dart' hide AuditEntry;
import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../services/functions_api.dart';
import '../../widgets/async_views.dart';
import '../chat/chat_pages.dart';

/// Who is enrolled in one course, with "Enrol learners" and remove (admins and teachers of the course).
Future<void> showCourseLearners(BuildContext context, {required String orgId, required Course course, required Repository repo}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.85,
      child: _CourseLearners(orgId: orgId, course: course, repo: repo),
    ),
  );
}

class _CourseLearners extends StatefulWidget {
  const _CourseLearners({required this.orgId, required this.course, required this.repo});

  final String orgId;
  final Course course;
  final Repository repo;

  @override
  State<_CourseLearners> createState() => _CourseLearnersState();
}

class _CourseLearnersState extends State<_CourseLearners> {
  final _api = FunctionsApi();
  late final Stream<List<Membership>> _members = widget.repo.watchMembers(widget.orgId);
  late final Stream<List<Enrollment>> _enrolments = widget.repo.watchCourseEnrollments(widget.orgId, widget.course.id);
  bool _busy = false;

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _change({List<String> add = const [], List<String> remove = const []}) async {
    setState(() => _busy = true);
    try {
      await _api.setEnrollments(orgId: widget.orgId, courseId: widget.course.id, add: add, remove: remove);
      if (add.isNotEmpty) _snack('${add.length} enrolled');
    } on ApiException catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enrol(List<Membership> candidates) async {
    final picked = await showDialog<List<String>>(
      context: context,
      builder: (_) => _PickLearnersDialog(candidates: candidates),
    );
    if (picked == null || picked.isEmpty) return;
    // The server takes up to 200 per call.
    for (var i = 0; i < picked.length; i += 200) {
      await _change(add: picked.sublist(i, math.min(i + 200, picked.length)));
    }
  }

  Future<void> _remove(Membership m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${m.displayName} from ${widget.course.title}?'),
        content: const Text('Their progress is kept. You can enrol them again later.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) await _change(remove: [m.uid]);
  }

  @override
  Widget build(BuildContext context) {
    return StreamView<List<Membership>>(
      stream: _members,
      builder: (context, members) => StreamView<List<Enrollment>>(
        stream: _enrolments,
        builder: (context, enrolments) {
          final enrolledUids = enrolments.map((e) => e.learnerUid).toSet();
          final learners = members.where((m) => m.role == Roles.learner).toList();
          final enrolled = learners.where((m) => enrolledUids.contains(m.uid)).toList();
          final candidates = learners.where((m) => !enrolledUids.contains(m.uid) && m.isActive).toList();
          return Scaffold(
            appBar: AppBar(
              automaticallyImplyLeading: false,
              title: Text('Learners · ${widget.course.title}'),
              actions: [
                TextButton.icon(
                  icon: const Icon(Icons.forum_outlined),
                  label: const Text('Class chat'),
                  onPressed: () => openClassChat(
                    context,
                    orgId: widget.orgId,
                    courseId: widget.course.id,
                    courseTitle: widget.course.title,
                    asTeacher: true,
                    learnerUids: [for (final m in enrolled) if (!m.hasNoLogin && m.isActive) m.uid],
                  ),
                ),
              ],
            ),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: _busy || candidates.isEmpty ? null : () => _enrol(candidates),
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.group_add_outlined),
              label: const Text('Enrol learners'),
            ),
            body: enrolled.isEmpty
                ? const EmptyMessage(icon: Icons.groups_outlined, text: 'Nobody is enrolled yet.')
                : ListView(
                    padding: const EdgeInsets.only(bottom: 88),
                    children: [
                      SectionTitle('Enrolled (${enrolled.length})'),
                      for (final m in enrolled)
                        ListTile(
                          leading: CircleAvatar(child: Icon(m.isDevice ? Icons.devices_rounded : Icons.person_outline)),
                          title: Text(m.displayName),
                          subtitle: Text([
                            if (m.grade != null) 'Grade ${m.grade}',
                            if (m.isDevice) 'Classroom device',
                            if (m.isCodeOnly) 'Class code',
                            if (!m.isActive) m.status,
                          ].join(' · ')),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            if (!m.hasNoLogin)
                              PopupMenuButton<String>(
                                tooltip: 'Message',
                                icon: const Icon(Icons.chat_bubble_outline),
                                onSelected: (v) => ChatButton.start(
                                  context,
                                  to: v == 'parent' ? '@parent' : m.uid,
                                  about: v == 'parent'
                                      ? ChatContext('learner', '${widget.orgId}/${m.uid}/${widget.course.id}',
                                          title: '${m.displayName} · ${widget.course.title}')
                                      : ChatContext('course', '${widget.orgId}/${widget.course.id}', title: widget.course.title),
                                  onOpen: openChat,
                                ),
                                itemBuilder: (_) => const [
                                  PopupMenuItem(value: 'parent', child: Text('Message their parent')),
                                  PopupMenuItem(value: 'learner', child: Text('Message the learner')),
                                ],
                              ),
                            IconButton(
                              tooltip: 'Remove from course',
                              icon: const Icon(Icons.person_remove_outlined),
                              onPressed: _busy ? null : () => _remove(m),
                            ),
                          ]),
                        ),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

/// Pick learners, filtered by grade or name, with "select all shown".
class _PickLearnersDialog extends StatefulWidget {
  const _PickLearnersDialog({required this.candidates});
  final List<Membership> candidates;

  @override
  State<_PickLearnersDialog> createState() => _PickLearnersDialogState();
}

class _PickLearnersDialogState extends State<_PickLearnersDialog> {
  final _picked = <String>{};
  String? _grade;
  String _search = '';

  List<Membership> get _shown => widget.candidates
      .where((m) => _grade == null || m.grade == _grade)
      .where((m) => _search.isEmpty || m.displayName.toLowerCase().contains(_search))
      .toList();

  @override
  Widget build(BuildContext context) {
    final grades = widget.candidates.map((m) => m.grade).whereType<String>().toSet().toList()..sort();
    final shown = _shown;
    final allShownPicked = shown.isNotEmpty && shown.every((m) => _picked.contains(m.uid));
    return AlertDialog(
      title: const Text('Enrol learners'),
      content: SizedBox(
        width: 440,
        height: 480,
        child: Column(
          children: [
            Row(children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search name'),
                  onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<String?>(
                value: _grade,
                hint: const Text('All grades'),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('All grades')),
                  for (final g in grades) DropdownMenuItem<String?>(value: g, child: Text('Grade $g')),
                ],
                onChanged: (v) => setState(() => _grade = v),
              ),
            ]),
            CheckboxListTile(
              value: allShownPicked,
              title: Text('Select all shown (${shown.length})'),
              onChanged: shown.isEmpty
                  ? null
                  : (v) => setState(() => v == true
                      ? _picked.addAll(shown.map((m) => m.uid))
                      : _picked.removeAll(shown.map((m) => m.uid))),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(children: [
                for (final m in shown)
                  CheckboxListTile(
                    dense: true,
                    value: _picked.contains(m.uid),
                    title: Text(m.displayName),
                    subtitle: Text([if (m.grade != null) 'Grade ${m.grade}', if (m.isDevice) 'Classroom device'].join(' · ')),
                    onChanged: (v) => setState(() => v == true ? _picked.add(m.uid) : _picked.remove(m.uid)),
                  ),
              ]),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _picked.isEmpty ? null : () => Navigator.pop(context, _picked.toList()),
          child: Text('Enrol ${_picked.length}'),
        ),
      ],
    );
  }
}
