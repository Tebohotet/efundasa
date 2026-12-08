import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/models.dart';
import '../../services/functions_api.dart';

// Admin dialogs for People: invite someone, make a student-number account, manage one member.

Future<void> _copy(BuildContext context, String text, String what) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$what copied')));
}

String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';

// ---------------- invite ----------------

/// [learners] lets a parent invite be linked to a child. [canInviteAdmin] is true for owners only.
Future<void> showInviteDialog(
  BuildContext context, {
  required String orgId,
  required bool canInviteAdmin,
  required bool isSchool,
  required List<Membership> learners,
}) async {
  final created = await showDialog<CreatedInvite>(
    context: context,
    builder: (_) => _InviteDialog(orgId: orgId, canInviteAdmin: canInviteAdmin, isSchool: isSchool, learners: learners),
  );
  if (created == null || !context.mounted) return;
  final message = 'You are invited to eFundaSA. Open the app, sign in or create an account, '
      'then tap "I have an invite code" and enter ${created.display}. The code works until ${_date(created.expiresAt)}.';
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Invite created'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SelectableText(created.display, style: Theme.of(ctx).textTheme.displaySmall?.copyWith(letterSpacing: 4)),
          const SizedBox(height: 8),
          const Text('Send the code by email, WhatsApp or on paper. If you added their email or phone, '
              'they join automatically when they sign in with it (email must be confirmed).'),
        ],
      ),
      actions: [
        TextButton(onPressed: () => _copy(ctx, created.display, 'Code'), child: const Text('Copy code')),
        TextButton(onPressed: () => _copy(ctx, message, 'Message'), child: const Text('Copy message')),
        FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
      ],
    ),
  );
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog({required this.orgId, required this.canInviteAdmin, required this.isSchool, required this.learners});

  final String orgId;
  final bool canInviteAdmin;
  final bool isSchool;
  final List<Membership> learners;

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _grade = TextEditingController();
  String _role = Roles.teacher;
  String? _childUid;
  String _relationship = 'guardian';
  bool _consent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _grade.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final created = await FunctionsApi().createInvite(
        orgId: widget.orgId,
        role: _role,
        displayName: _name.text,
        email: _email.text,
        phone: _phone.text,
        grade: _role == Roles.learner ? _grade.text : null,
        isMinor: _role == Roles.learner && widget.isSchool,
        guardianOfLearnerUid: _role == Roles.parent ? _childUid : null,
        relationship: _relationship,
        consentGiven: _consent,
      );
      if (mounted) Navigator.pop(context, created);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final roles = [if (widget.canInviteAdmin) Roles.admin, Roles.teacher, Roles.learner, Roles.parent];
    return AlertDialog(
      title: const Text('Invite a person'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: [for (final r in roles) DropdownMenuItem(value: r, child: Text(Roles.label(r)))],
                  onChanged: (v) => setState(() => _role = v ?? Roles.teacher),
                ),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Name'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
                ),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email (optional)', helperText: 'They join automatically when they sign in with it'),
                ),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Cell number (optional)', hintText: '082 123 4567'),
                ),
                if (_role == Roles.learner)
                  TextFormField(controller: _grade, decoration: const InputDecoration(labelText: 'Grade (optional)')),
                if (_role == Roles.parent) ...[
                  DropdownButtonFormField<String?>(
                    initialValue: _childUid,
                    decoration: const InputDecoration(labelText: 'Parent of (optional)'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Link later')),
                      for (final l in widget.learners) DropdownMenuItem<String?>(value: l.uid, child: Text(l.displayName)),
                    ],
                    onChanged: (v) => setState(() => _childUid = v),
                  ),
                  if (_childUid != null) ...[
                    DropdownButtonFormField<String>(
                      initialValue: _relationship,
                      decoration: const InputDecoration(labelText: 'Relationship'),
                      items: const [
                        DropdownMenuItem(value: 'mother', child: Text('Mother')),
                        DropdownMenuItem(value: 'father', child: Text('Father')),
                        DropdownMenuItem(value: 'guardian', child: Text('Guardian')),
                        DropdownMenuItem(value: 'other', child: Text('Other')),
                      ],
                      onChanged: (v) => setState(() => _relationship = v ?? 'guardian'),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _consent,
                      onChanged: (v) => setState(() => _consent = v ?? false),
                      title: const Text('The school has this parent\'s consent on file (POPIA)'),
                    ),
                  ],
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'Creating…' : 'Create invite')),
      ],
    );
  }
}

// ---------------- student-number account ----------------

Future<void> showCreateStudentDialog(BuildContext context, {required String orgId, required List<Course> courses}) async {
  final creds = await showDialog<ManagedCredentials>(
    context: context,
    builder: (_) => _CreateStudentDialog(orgId: orgId, courses: courses),
  );
  if (creds != null && context.mounted) await showCredentials(context, creds);
}

/// Shows sign-in details once. eFundaSA does not store the password, so it cannot be shown again.
Future<void> showCredentials(BuildContext context, ManagedCredentials c) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: const Text('Sign-in details'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(c.message),
          const SizedBox(height: 12),
          const Text('Write it down or copy it now. The password is not shown again. '
              'If it is lost, use "Reset password".'),
        ],
      ),
      actions: [
        TextButton(onPressed: () => _copy(ctx, c.message, 'Sign-in details'), child: const Text('Copy')),
        FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
      ],
    ),
  );
}

class _CreateStudentDialog extends StatefulWidget {
  const _CreateStudentDialog({required this.orgId, required this.courses});
  final String orgId;
  final List<Course> courses;

  @override
  State<_CreateStudentDialog> createState() => _CreateStudentDialogState();
}

class _CreateStudentDialogState extends State<_CreateStudentDialog> {
  final _formKey = GlobalKey<FormState>();
  final _number = TextEditingController();
  final _name = TextEditingController();
  final _grade = TextEditingController();
  final _courseIds = <String>{};
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _number.dispose();
    _name.dispose();
    _grade.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final creds = await FunctionsApi().createManagedLearner(
        orgId: widget.orgId,
        studentNumber: _number.text,
        displayName: _name.text,
        grade: _grade.text,
        courseIds: _courseIds.toList(),
      );
      if (mounted) Navigator.pop(context, creds);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create a student account'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('For learners without email. They sign in with the school code, '
                    'their student number and a password you give them.'),
                TextFormField(
                  controller: _number,
                  decoration: const InputDecoration(labelText: 'Student number'),
                  validator: (v) => RegExp(r'^[A-Za-z0-9-]{1,30}$').hasMatch((v ?? '').trim())
                      ? null
                      : 'Letters, numbers and dashes only',
                ),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Name'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
                ),
                TextFormField(controller: _grade, decoration: const InputDecoration(labelText: 'Grade (optional)')),
                if (widget.courses.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Courses', style: Theme.of(context).textTheme.titleSmall),
                  for (final c in widget.courses)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: _courseIds.contains(c.id),
                      title: Text(c.title),
                      onChanged: (v) => setState(() => v == true ? _courseIds.add(c.id) : _courseIds.remove(c.id)),
                    ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'Creating…' : 'Create')),
      ],
    );
  }
}

// ---------------- one member ----------------

/// Actions for one person or device. [canRemove] follows the server rules (owners remove admins).
Future<void> showMemberSheet(BuildContext context, {required Membership member, required bool canRemove}) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(member.displayName),
            subtitle: Text([
              member.isDevice ? 'Classroom device' : Roles.label(member.role),
              if (member.studentNumber != null) 'Student number ${member.studentNumber}',
            ].join(' · ')),
          ),
          if (member.isManaged)
            ListTile(
              leading: const Icon(Icons.password_rounded),
              title: const Text('Reset password'),
              subtitle: const Text('Gives a new temporary password and signs them out everywhere'),
              onTap: () => Navigator.pop(ctx, 'reset'),
            ),
          if (canRemove)
            ListTile(
              leading: Icon(Icons.person_remove_outlined, color: Theme.of(ctx).colorScheme.error),
              title: Text(member.isDevice ? 'Remove device' : 'Remove from organisation'),
              onTap: () => Navigator.pop(ctx, 'remove'),
            ),
        ],
      ),
    ),
  );
  if (!context.mounted || choice == null) return;
  final api = FunctionsApi();
  void snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  try {
    if (choice == 'reset') {
      final creds = await api.resetManagedPassword(orgId: member.orgId, learnerUid: member.uid);
      if (context.mounted) await showCredentials(context, creds);
    } else if (choice == 'remove') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Remove ${member.displayName}?'),
          content: Text(member.isManaged || member.hasNoLogin
              ? 'Their course enrolments and parent links are removed, and their login is deleted.'
              : 'Their course enrolments and parent links in this organisation are removed. '
                  'Their own account stays; they can be invited again.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
          ],
        ),
      );
      if (ok == true) {
        await api.removeMember(orgId: member.orgId, uid: member.uid);
        if (context.mounted) snack('${member.displayName} removed');
      }
    }
  } on ApiException catch (e) {
    if (context.mounted) snack(e.message);
  }
}
