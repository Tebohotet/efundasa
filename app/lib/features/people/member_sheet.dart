import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../services/functions_api.dart';
import '../../widgets/async_views.dart';
import '../reports/learner_report_screen.dart';
import 'people_dialogs.dart';

/// Everything an admin can do for one person or device: edit, suspend, courses, parents/children,
/// reset password, remove. Every change goes through a Cloud Function and is in the audit log.
Future<void> showMemberSheet(
  BuildContext context, {
  required Membership member,
  required bool canManage,
  required Repository repo,
  required List<Membership> everyone,
  required List<Course> courses,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.85,
      child: _MemberSheet(member: member, canManage: canManage, repo: repo, everyone: everyone, courses: courses),
    ),
  );
}

const _relationships = {'mother': 'Mother', 'father': 'Father', 'guardian': 'Guardian', 'other': 'Other'};

class _MemberSheet extends StatefulWidget {
  const _MemberSheet({
    required this.member,
    required this.canManage,
    required this.repo,
    required this.everyone,
    required this.courses,
  });

  final Membership member;
  final bool canManage;
  final Repository repo;
  final List<Membership> everyone;
  final List<Course> courses;

  @override
  State<_MemberSheet> createState() => _MemberSheetState();
}

class _MemberSheetState extends State<_MemberSheet> {
  final _api = FunctionsApi();
  late Membership _m = widget.member;
  late final String _orgId = widget.member.orgId;
  late final Stream<List<Enrollment>> _enrolments = widget.repo.watchEnrollments(_orgId, _m.uid);
  late final Stream<List<GuardianLink>> _parents = widget.repo.watchLinksOfLearner(_orgId, _m.uid);
  late final Stream<List<GuardianLink>> _children = widget.repo.watchMyChildren(_orgId, _m.uid);
  bool _busy = false;

  bool get _isLearner => _m.role == Roles.learner;
  bool get _isParent => _m.role == Roles.parent;

  String _nameOf(String uid) =>
      widget.everyone.where((p) => p.uid == uid).map((p) => p.displayName).firstOrNull ?? 'Unknown person';

  void _snack(String msg) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// Runs one server call with a spinner and a friendly error.
  Future<bool> _run(Future<void> Function() action, {String? done}) async {
    setState(() => _busy = true);
    try {
      await action();
      if (done != null) _snack(done);
      return true;
    } on ApiException catch (e) {
      _snack(e.message);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------- edit / suspend ----------

  Future<void> _edit() async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _EditDialog(name: _m.displayName, grade: _m.grade ?? '', showGrade: _isLearner),
    );
    if (result == null) return;
    final (name, grade) = result;
    final ok = await _run(
      () => _api.updateMember(orgId: _orgId, uid: _m.uid, displayName: name, grade: _isLearner ? grade : null),
      done: 'Saved',
    );
    if (ok && mounted) {
      setState(() => _m = Membership(
            orgId: _m.orgId,
            uid: _m.uid,
            role: _m.role,
            status: _m.status,
            displayName: name,
            isMinor: _m.isMinor,
            grade: grade.isEmpty ? null : grade,
            accountType: _m.accountType,
            studentNumber: _m.studentNumber,
          ));
    }
  }

  Future<void> _toggleSuspend() async {
    final suspend = _m.isActive;
    if (suspend) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Suspend ${_m.displayName}?'),
          content: const Text('They keep their account and records but cannot open anything in this organisation '
              'until you reactivate them.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Suspend')),
          ],
        ),
      );
      if (ok != true) return;
    }
    final status = suspend ? 'suspended' : 'active';
    final ok = await _run(() => _api.updateMember(orgId: _orgId, uid: _m.uid, status: status),
        done: suspend ? 'Suspended' : 'Reactivated');
    if (ok && mounted) {
      setState(() => _m = Membership(
            orgId: _m.orgId,
            uid: _m.uid,
            role: _m.role,
            status: status,
            displayName: _m.displayName,
            isMinor: _m.isMinor,
            grade: _m.grade,
            accountType: _m.accountType,
            studentNumber: _m.studentNumber,
          ));
    }
  }

  Future<void> _resetPassword() async {
    setState(() => _busy = true);
    try {
      final creds = await _api.resetManagedPassword(orgId: _orgId, learnerUid: _m.uid);
      if (mounted) await showCredentials(context, creds);
    } on ApiException catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${_m.displayName}?'),
        content: Text(_m.isManaged || _m.hasNoLogin
            ? 'Their course enrolments and parent links are removed, and their login is deleted.'
            : 'Their course enrolments and parent links in this organisation are removed. '
                'Their own account stays; they can be invited again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    final removed = await _run(() => _api.removeMember(orgId: _orgId, uid: _m.uid), done: '${_m.displayName} removed');
    if (removed && mounted) Navigator.pop(context);
  }

  // ---------- parents / children ----------

  Future<void> _link({required bool pickParent}) async {
    final options = widget.everyone
        .where((p) => pickParent ? p.role == Roles.parent : (p.role == Roles.learner && !p.isDevice))
        .toList();
    if (options.isEmpty) {
      _snack(pickParent ? 'No parents in this organisation yet. Invite one first.' : 'No learners yet.');
      return;
    }
    final result = await showDialog<_LinkChoice>(
      context: context,
      builder: (_) => _LinkDialog(options: options, pickParent: pickParent),
    );
    if (result == null) return;
    await _run(
      () => _api.linkGuardian(
        orgId: _orgId,
        parentUid: pickParent ? result.otherUid : _m.uid,
        learnerUid: pickParent ? _m.uid : result.otherUid,
        relationship: result.relationship,
        consentGiven: result.consent,
      ),
      done: 'Linked',
    );
  }

  Future<void> _unlink(GuardianLink l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove this parent link?'),
        content: Text('${_nameOf(l.parentUid)} will no longer see ${l.learnerDisplayName}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove link')),
        ],
      ),
    );
    if (ok == true) {
      await _run(() => _api.unlinkGuardian(orgId: _orgId, parentUid: l.parentUid, learnerUid: l.learnerUid),
          done: 'Link removed');
    }
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final m = _m;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(m.displayName),
        bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(4), child: LinearProgressIndicator()) : null,
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          ListTile(
            title: Text(m.isDevice ? 'Classroom device' : Roles.label(m.role)),
            subtitle: Text([
              if (m.grade != null) 'Grade ${m.grade}',
              if (m.isMinor) 'Minor',
              if (m.studentNumber != null) 'Student number ${m.studentNumber}',
              if (m.isCodeOnly) 'Joined with a class code',
              if (!m.isActive) m.status.toUpperCase(),
            ].join(' · ')),
          ),
          if (widget.canManage) ...[
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(_isLearner ? 'Edit name and grade' : 'Edit name'),
              enabled: !_busy,
              onTap: _edit,
            ),
            ListTile(
              leading: Icon(m.isActive ? Icons.pause_circle_outline : Icons.play_circle_outline),
              title: Text(m.isActive ? 'Suspend' : 'Reactivate'),
              enabled: !_busy,
              onTap: _toggleSuspend,
            ),
            if (m.isManaged)
              ListTile(
                leading: const Icon(Icons.password_rounded),
                title: const Text('Reset password'),
                subtitle: const Text('Gives a new temporary password and signs them out everywhere'),
                enabled: !_busy,
                onTap: _resetPassword,
              ),
          ],

          if (_isLearner)
            ListTile(
              leading: const Icon(Icons.insights_outlined),
              title: const Text('Progress report'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => LearnerReportScreen(orgId: _orgId, learner: _m),
              )),
            ),

          // Learner: courses
          if (_isLearner) ...[
            const SectionTitle('Courses'),
            if (widget.courses.isEmpty)
              const ListTile(title: Text('No courses in this organisation yet.'))
            else
              StreamBuilder<List<Enrollment>>(
                stream: _enrolments,
                builder: (context, snap) {
                  final enrolled = (snap.data ?? const []).map((e) => e.courseId).toSet();
                  return Column(children: [
                    for (final c in widget.courses)
                      CheckboxListTile(
                        value: enrolled.contains(c.id),
                        title: Text(c.title),
                        subtitle: c.isPublished ? null : Text(c.status),
                        onChanged: _busy || (!m.isActive && !enrolled.contains(c.id))
                            ? null
                            : (v) => _run(() => _api.setEnrollments(
                                  orgId: _orgId,
                                  courseId: c.id,
                                  add: v == true ? [m.uid] : const [],
                                  remove: v == true ? const [] : [m.uid],
                                )),
                      ),
                  ]);
                },
              ),
          ],

          // Learner: parents
          if (_isLearner && !m.isDevice) ...[
            const SectionTitle('Parents'),
            StreamBuilder<List<GuardianLink>>(
              stream: _parents,
              builder: (context, snap) => Column(children: [
                for (final l in snap.data ?? const <GuardianLink>[])
                  _LinkTile(
                    title: _nameOf(l.parentUid),
                    link: l,
                    onRemove: widget.canManage && !_busy ? () => _unlink(l) : null,
                  ),
                if (widget.canManage)
                  ListTile(
                    leading: const Icon(Icons.add_link),
                    title: const Text('Link a parent'),
                    enabled: !_busy,
                    onTap: () => _link(pickParent: true),
                  ),
              ]),
            ),
          ],

          // Parent: children
          if (_isParent) ...[
            const SectionTitle('Children'),
            StreamBuilder<List<GuardianLink>>(
              stream: _children,
              builder: (context, snap) => Column(children: [
                for (final l in snap.data ?? const <GuardianLink>[])
                  _LinkTile(
                    title: l.learnerDisplayName,
                    link: l,
                    onRemove: widget.canManage && !_busy ? () => _unlink(l) : null,
                  ),
                if (widget.canManage)
                  ListTile(
                    leading: const Icon(Icons.add_link),
                    title: const Text('Link a child'),
                    enabled: !_busy,
                    onTap: () => _link(pickParent: false),
                  ),
              ]),
            ),
          ],

          if (widget.canManage) ...[
            const Divider(height: 32),
            ListTile(
              leading: Icon(Icons.person_remove_outlined, color: theme.colorScheme.error),
              title: Text(m.isDevice ? 'Remove device' : 'Remove from organisation',
                  style: TextStyle(color: theme.colorScheme.error)),
              enabled: !_busy,
              onTap: _remove,
            ),
          ],
        ],
      ),
    );
  }
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({required this.title, required this.link, required this.onRemove});

  final String title;
  final GuardianLink link;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.family_restroom),
      title: Text(title),
      subtitle: Text([
        _relationships[link.relationship] ?? link.relationship,
        link.consentGiven ? 'Consent on file' : 'No consent recorded',
      ].join(' · ')),
      trailing: onRemove == null
          ? null
          : IconButton(tooltip: 'Remove link', icon: const Icon(Icons.link_off), onPressed: onRemove),
    );
  }
}

// ---------- dialogs ----------

class _EditDialog extends StatefulWidget {
  const _EditDialog({required this.name, required this.grade, required this.showGrade});
  final String name;
  final String grade;
  final bool showGrade;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.name);
  late final _grade = TextEditingController(text: widget.grade);

  @override
  void dispose() {
    _name.dispose();
    _grade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit'),
      content: Form(
        key: _formKey,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name'),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
          ),
          if (widget.showGrade)
            TextFormField(controller: _grade, decoration: const InputDecoration(labelText: 'Grade (empty = none)')),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) Navigator.pop(context, (_name.text.trim(), _grade.text.trim()));
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _LinkChoice {
  _LinkChoice(this.otherUid, this.relationship, this.consent);
  final String otherUid;
  final String relationship;
  final bool consent;
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog({required this.options, required this.pickParent});
  final List<Membership> options;
  final bool pickParent;

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  String? _other;
  String _relationship = 'guardian';
  bool _consent = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.pickParent ? 'Link a parent' : 'Link a child'),
      content: SizedBox(
        width: 400,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            initialValue: _other,
            decoration: InputDecoration(labelText: widget.pickParent ? 'Parent' : 'Learner'),
            items: [
              for (final p in widget.options)
                DropdownMenuItem(
                  value: p.uid,
                  child: Text(p.grade == null ? p.displayName : '${p.displayName} (Grade ${p.grade})'),
                ),
            ],
            onChanged: (v) => setState(() => _other = v),
          ),
          DropdownButtonFormField<String>(
            initialValue: _relationship,
            decoration: const InputDecoration(labelText: 'Relationship'),
            items: [for (final e in _relationships.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() => _relationship = v ?? 'guardian'),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _consent,
            onChanged: (v) => setState(() => _consent = v ?? false),
            title: const Text('The school has this parent\'s consent on file (POPIA)'),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _other == null ? null : () => Navigator.pop(context, _LinkChoice(_other!, _relationship, _consent)),
          child: const Text('Link'),
        ),
      ],
    );
  }
}
