import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';

/// Admin tab: which ways of signing in this organisation accepts.
/// The server checks this whenever someone joins (invite or class code).
/// People who already joined keep their access; change a person's access under People.
class SignInSettings extends StatelessWidget {
  const SignInSettings({super.key, required this.orgId, required this.repo});

  final String orgId;
  final Repository repo;

  @override
  Widget build(BuildContext context) {
    return StreamView<Org?>(
      stream: repo.watchOrg(orgId),
      builder: (context, org) => org == null
          ? const EmptyMessage(icon: Icons.error_outline, text: 'Organisation not found.')
          // Key by the saved values so the form resets when they change elsewhere.
          : _Form(key: ValueKey('${org.authMethods}|${org.allowedEmailDomains}'), org: org, repo: repo),
    );
  }
}

class _Form extends StatefulWidget {
  const _Form({super.key, required this.org, required this.repo});
  final Org org;
  final Repository repo;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  late final Set<String> _methods =
      widget.org.authMethods.isEmpty ? SignInMethods.all.toSet() : widget.org.authMethods.toSet();
  late final _domains = TextEditingController(text: widget.org.allowedEmailDomains.join(', '));
  bool _busy = false;

  @override
  void dispose() {
    _domains.dispose();
    super.dispose();
  }

  List<String> _parseDomains() => _domains.text
      .split(RegExp(r'[,\s]+'))
      .map((d) => d.trim().toLowerCase().replaceFirst(RegExp('^@'), ''))
      .where((d) => d.isNotEmpty)
      .toSet()
      .toList();

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_methods.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Choose at least one way to sign in.')));
      return;
    }
    final domains = _parseDomains();
    final bad = domains.where((d) => !RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+$').hasMatch(d)).toList();
    if (bad.isNotEmpty) {
      messenger.showSnackBar(SnackBar(content: Text('Check these domains: ${bad.join(', ')}')));
      return;
    }
    setState(() => _busy = true);
    try {
      // Everything ticked is stored as "no limit" so methods added later are allowed by default.
      final all = _methods.length == SignInMethods.all.length;
      await widget.repo.saveSignInSettings(widget.org.id,
          methods: all ? const [] : SignInMethods.all.where(_methods.contains).toList(), domains: domains);
      messenger.showSnackBar(const SnackBar(content: Text('Sign-in settings saved')));
    } on FirebaseException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not save (${e.code}).')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('How can people sign in to ${widget.org.name}?', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text('Checked when someone joins with an invite or class code. People who already joined keep their access.',
            style: theme.textTheme.bodySmall),
        for (final m in SignInMethods.all)
          CheckboxListTile(
            value: _methods.contains(m),
            title: Text(SignInMethods.label(m)),
            subtitle: m == SignInMethods.studentNumber && widget.org.slug.isNotEmpty
                ? Text('School code: ${widget.org.slug}')
                : null,
            onChanged: (v) => setState(() => v == true ? _methods.add(m) : _methods.remove(m)),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _domains,
          decoration: const InputDecoration(
            labelText: 'Only these email domains (optional)',
            hintText: 'sunrise.co.za, staff.sunrise.co.za',
            helperText: 'For email, Google, Microsoft and Facebook. Leave empty to accept any email.',
            helperMaxLines: 2,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save')),
      ],
    );
  }
}
