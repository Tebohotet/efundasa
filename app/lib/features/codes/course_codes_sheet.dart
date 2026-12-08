import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../services/functions_api.dart';
import '../../widgets/async_views.dart';

/// Opens the class-code panel for one course (teachers of the course and admins).
Future<void> showCourseCodes(BuildContext context, {required String orgId, required Course course, required Repository repo}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.85,
      child: CourseCodesSheet(orgId: orgId, course: course, repo: repo),
    ),
  );
}

class CourseCodesSheet extends StatefulWidget {
  const CourseCodesSheet({super.key, required this.orgId, required this.course, required this.repo});

  final String orgId;
  final Course course;
  final Repository repo;

  @override
  State<CourseCodesSheet> createState() => _CourseCodesSheetState();
}

class _CourseCodesSheetState extends State<CourseCodesSheet> {
  final _api = FunctionsApi();
  late final Stream<List<JoinCode>> _codes = widget.repo.watchJoinCodes(widget.orgId, widget.course.id);
  bool _busy = false;

  static const _expiryChoices = {7: '1 week', 30: '1 month', 90: '3 months', 365: '1 year'};

  String _shareText(String display, {bool device = false}) => device
      ? 'Set up a classroom device for "${widget.course.title}": open eFundaSA on the device, tap '
          '"I have a class or device code" and enter $display. Do this once per device.'
      : 'Join "${widget.course.title}" on eFundaSA: open the app, tap "I have a class or device code" and enter $display';

  Future<void> _copy(String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$what copied')));
  }

  Future<void> _create() async {
    final options = await showDialog<_NewCodeOptions>(context: context, builder: (_) => const _NewCodeDialog(choices: _expiryChoices));
    if (options == null) return;
    setState(() => _busy = true);
    final CreatedJoinCode created;
    try {
      created = await _api.createJoinCode(
        orgId: widget.orgId,
        courseIds: [widget.course.id],
        label: options.label,
        expiresInDays: options.days,
        maxUses: options.maxUses,
        purpose: options.device ? 'device' : 'learner',
      );
    } on ApiException catch (e) {
      _snack(e.message);
      return;
    } finally {
      // Stop the spinner before the result dialog opens.
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(created.purpose == 'device' ? 'New device setup code' : 'New class code'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableText(created.display, style: Theme.of(ctx).textTheme.displaySmall?.copyWith(letterSpacing: 4)),
              const SizedBox(height: 8),
              Text(created.purpose == 'device'
                  ? 'Type it once on each school PC or tablet. Works for ${created.maxUses} devices until ${_date(created.expiresAt)}.'
                  : 'Works for ${created.maxUses} learners until ${_date(created.expiresAt)}.'),
            ],
          ),
          actions: [
            TextButton(onPressed: () => _copy(created.display, 'Code'), child: const Text('Copy code')),
            TextButton(
              onPressed: () => _copy(_shareText(created.display, device: created.purpose == 'device'), 'Message'),
              child: const Text('Copy message'),
            ),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
          ],
        ),
      );
  }

  Future<void> _revoke(JoinCode code) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Switch off ${code.display}?'),
        content: const Text('Nobody new can join with it. Learners who already joined keep their access.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Switch off')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.revokeJoinCode(code.code);
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  static String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text('Class codes · ${widget.course.title}'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _create,
        icon: _busy
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.add),
        label: const Text('New code'),
      ),
      body: StreamView<List<JoinCode>>(
        stream: _codes,
        builder: (context, codes) {
          if (codes.isEmpty) {
            return const EmptyMessage(
              icon: Icons.key_rounded,
              text: 'No class codes yet. Create one and give it to your learners: '
                  'they open the course without an email or password.',
            );
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              for (final c in codes)
                ListTile(
                  leading: Icon(!c.isUsable
                      ? Icons.key_off_rounded
                      : c.isDeviceCode
                          ? Icons.devices_rounded
                          : Icons.key_rounded),
                  title: Text(c.display, style: const TextStyle(fontFamily: 'monospace', letterSpacing: 2)),
                  subtitle: Text([
                    if (c.isDeviceCode) 'Device setup',
                    if (c.label != null) c.label!,
                    '${c.uses}/${c.maxUses} used',
                    if (!c.active) 'switched off'
                    else if (c.isExpired) 'expired'
                    else if (c.expiresAt != null) 'until ${_date(c.expiresAt!)}',
                  ].join(' · ')),
                  trailing: Wrap(
                    children: [
                      IconButton(
                        tooltip: 'Copy message',
                        icon: const Icon(Icons.copy),
                        onPressed: () => _copy(_shareText(c.display, device: c.isDeviceCode), 'Message'),
                      ),
                      if (c.active)
                        IconButton(
                          tooltip: 'Switch off',
                          icon: const Icon(Icons.block),
                          onPressed: () => _revoke(c),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _NewCodeOptions {
  _NewCodeOptions(this.days, this.maxUses, this.label, this.device);
  final int days;
  final int maxUses;
  final String? label;
  final bool device;
}

class _NewCodeDialog extends StatefulWidget {
  const _NewCodeDialog({required this.choices});
  final Map<int, String> choices;

  @override
  State<_NewCodeDialog> createState() => _NewCodeDialogState();
}

class _NewCodeDialogState extends State<_NewCodeDialog> {
  int _days = 30;
  bool _device = false;
  final _maxUses = TextEditingController(text: '100');
  final _label = TextEditingController();

  @override
  void dispose() {
    _maxUses.dispose();
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final uses = int.tryParse(_maxUses.text);
    final valid = uses != null && uses >= 1 && uses <= 2000;
    return AlertDialog(
      title: const Text('New class code'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, icon: Icon(Icons.person), label: Text('Learners')),
              ButtonSegment(value: true, icon: Icon(Icons.devices_rounded), label: Text('School devices')),
            ],
            selected: {_device},
            onSelectionChanged: (v) => setState(() => _device = v.first),
          ),
          const SizedBox(height: 8),
          Text(
            _device
                ? 'Type it once on each school device. After that, anyone using the device sees the course without logging in.'
                : 'Learners type it on their own phone or computer. No email or password needed.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          TextField(
            controller: _label,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Label (optional)', hintText: 'e.g. Grade 12 A'),
          ),
          DropdownButtonFormField<int>(
            initialValue: _days,
            decoration: const InputDecoration(labelText: 'Works for'),
            items: [
              for (final e in widget.choices.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _days = v ?? 30),
          ),
          TextField(
            controller: _maxUses,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: _device ? 'How many devices can use it' : 'How many learners can use it',
              errorText: valid ? null : '1 to 2000',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: valid
              ? () => Navigator.pop(context, _NewCodeOptions(_days, uses, _label.text.trim().isEmpty ? null : _label.text.trim(), _device))
              : null,
          child: const Text('Create'),
        ),
      ],
    );
  }
}
