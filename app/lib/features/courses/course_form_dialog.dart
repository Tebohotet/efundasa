import 'package:flutter/material.dart';

import '../../models/models.dart';
import 'caps.dart';

/// What the course form returns.
class CourseFormResult {
  CourseFormResult({required this.title, required this.description, required this.caps, required this.teacherIds});
  final String title;
  final String description;
  final Caps caps;
  final List<String> teacherIds;
}

/// New course or edit details. [teachers] are the organisation's teachers; [lockedTeacherId]
/// is the signed-in teacher, who must stay on their own course (the rules require it).
Future<CourseFormResult?> showCourseForm(
  BuildContext context, {
  Course? course,
  required List<Membership> teachers,
  String? lockedTeacherId,
}) {
  return showDialog<CourseFormResult>(
    context: context,
    builder: (_) => _CourseForm(course: course, teachers: teachers, lockedTeacherId: lockedTeacherId),
  );
}

class _CourseForm extends StatefulWidget {
  const _CourseForm({required this.course, required this.teachers, required this.lockedTeacherId});

  final Course? course;
  final List<Membership> teachers;
  final String? lockedTeacherId;

  @override
  State<_CourseForm> createState() => _CourseFormState();
}

class _CourseFormState extends State<_CourseForm> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.course?.title ?? '');
  late final _description = TextEditingController(text: widget.course?.description ?? '');
  late final _topic = TextEditingController(text: widget.course?.caps.topic ?? '');
  late String _subject = widget.course?.caps.subject ?? '';
  late String? _grade = widget.course?.caps.grade;
  late String? _term = widget.course?.caps.term;
  late final Set<String> _teacherIds = {
    ...?widget.course?.teacherIds,
    if (widget.lockedTeacherId != null) widget.lockedTeacherId!,
  };

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _topic.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      CourseFormResult(
        title: _title.text.trim(),
        description: _description.text.trim(),
        caps: Caps(
          phase: CapsData.phaseOf(_grade),
          grade: _grade,
          subject: _subject.trim(),
          term: _term,
          topic: _topic.text.trim(),
        ),
        teacherIds: _teacherIds.toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final phase = CapsData.phaseOf(_grade);
    return AlertDialog(
      title: Text(widget.course == null ? 'New course' : 'Course details'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'Title', hintText: 'e.g. Mathematics Grade 12'),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter a title'
                      : (v.trim().length > 200 ? 'Max 200 characters' : null),
                ),
                TextFormField(
                  controller: _description,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 5000,
                  decoration: const InputDecoration(labelText: 'Description (optional)'),
                ),
                const SizedBox(height: 8),
                Text('CAPS (optional)', style: Theme.of(context).textTheme.titleSmall),
                Row(children: [
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      initialValue: _grade,
                      decoration: const InputDecoration(labelText: 'Grade'),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('—')),
                        for (final g in CapsData.grades) DropdownMenuItem<String?>(value: g, child: Text('Grade $g')),
                      ],
                      onChanged: (v) => setState(() => _grade = v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      initialValue: _term,
                      decoration: const InputDecoration(labelText: 'Term'),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('All year')),
                        for (final t in CapsData.terms) DropdownMenuItem<String?>(value: t, child: Text('Term $t')),
                      ],
                      onChanged: (v) => setState(() => _term = v),
                    ),
                  ),
                ]),
                if (phase != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(CapsData.phases[phase]!, style: Theme.of(context).textTheme.bodySmall),
                  ),
                Autocomplete<String>(
                  initialValue: TextEditingValue(text: _subject),
                  optionsBuilder: (v) {
                    final q = v.text.trim().toLowerCase();
                    if (q.isEmpty) return const Iterable<String>.empty();
                    return CapsData.subjects.where((s) => s.toLowerCase().contains(q));
                  },
                  onSelected: (v) => _subject = v,
                  fieldViewBuilder: (context, controller, focus, onSubmit) => TextFormField(
                    controller: controller,
                    focusNode: focus,
                    decoration: const InputDecoration(labelText: 'Subject', hintText: 'Start typing, or type your own'),
                    onChanged: (v) => _subject = v,
                  ),
                ),
                TextFormField(
                  controller: _topic,
                  decoration: const InputDecoration(labelText: 'Topic (optional)', hintText: 'e.g. Euclidean geometry'),
                ),
                const SizedBox(height: 16),
                Text('Teachers who can edit', style: Theme.of(context).textTheme.titleSmall),
                if (widget.teachers.isEmpty)
                  const Padding(padding: EdgeInsets.only(top: 8), child: Text('No teachers yet. Invite one under People.'))
                else
                  Wrap(spacing: 8, children: [
                    for (final t in widget.teachers)
                      FilterChip(
                        label: Text(t.displayName),
                        selected: _teacherIds.contains(t.uid),
                        onSelected: t.uid == widget.lockedTeacherId
                            ? null
                            : (v) => setState(() => v ? _teacherIds.add(t.uid) : _teacherIds.remove(t.uid)),
                      ),
                  ]),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: Text(widget.course == null ? 'Create' : 'Save')),
      ],
    );
  }
}
