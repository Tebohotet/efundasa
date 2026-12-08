import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';
import '../../widgets/sign_out.dart';
import '../../services/auth_service.dart';
import '../../services/functions_api.dart';
import '../join/accept_invite_screen.dart';
import '../join/join_with_code_screen.dart';

/// Lists the organisations this person belongs to.
class OrgPickerScreen extends StatelessWidget {
  const OrgPickerScreen({
    super.key,
    required this.user,
    required this.repo,
    required this.onSelected,
    required this.autoSelectSingle,
  });

  final User user;
  final Repository repo;
  final ValueChanged<Membership> onSelected;
  final bool autoSelectSingle;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Choose organisation'),
        actions: [
          if (!user.isAnonymous)
            IconButton(
              tooltip: 'I have an invite code',
              icon: const Icon(Icons.mark_email_read_outlined),
              onPressed: () => _openInvite(context),
            ),
          IconButton(
            tooltip: 'Join with a class code',
            icon: const Icon(Icons.key_rounded),
            onPressed: () => _openJoin(context),
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => confirmSignOut(context),
          ),
        ],
      ),
      body: StreamView<List<Membership>>(
        stream: repo.watchMyMemberships(user.uid),
        builder: (context, memberships) {
          final active = memberships.where((m) => m.isActive).toList();
          if (active.isEmpty) {
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                EmptyMessage(
                  icon: Icons.domain_disabled,
                  text: user.isAnonymous
                      ? 'You are not in a class yet.'
                      : 'You are signed in as ${user.email ?? user.phoneNumber ?? 'a new user'}, but you are not in an '
                          'organisation yet (or your access is suspended).',
                ),
                if (_needsEmailCheck(user)) _VerifyEmailCard(user: user),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    if (!user.isAnonymous)
                      FilledButton.icon(
                        icon: const Icon(Icons.mark_email_read_outlined),
                        label: const Text('I have an invite code'),
                        onPressed: () => _openInvite(context),
                      ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.key_rounded),
                      label: const Text('I have a class code'),
                      onPressed: () => _openJoin(context),
                    ),
                  ],
                ),
              ],
            );
          }
          if (active.length == 1 && autoSelectSingle) {
            WidgetsBinding.instance.addPostFrameCallback((_) => onSelected(active.first));
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            children: [
              for (final m in active) _OrgTile(membership: m, repo: repo, onTap: () => onSelected(m)),
            ],
          );
        },
      ),
    );
  }
}

void _openJoin(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const JoinWithCodeScreen()));
}

void _openInvite(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AcceptInviteScreen()));
}

/// Email accounts made in the app must confirm their email before invites are matched automatically.
/// Student-number accounts have a made-up email and never verify.
bool _needsEmailCheck(User user) =>
    !user.isAnonymous &&
    !user.emailVerified &&
    user.email != null &&
    !AuthService.isStudentEmail(user.email) &&
    user.providerData.any((p) => p.providerId == 'password');

class _VerifyEmailCard extends StatefulWidget {
  const _VerifyEmailCard({required this.user});
  final User user;

  @override
  State<_VerifyEmailCard> createState() => _VerifyEmailCardState();
}

class _VerifyEmailCardState extends State<_VerifyEmailCard> {
  bool _busy = false;
  String? _note;

  Future<void> _resend() async {
    setState(() => _busy = true);
    try {
      await widget.user.sendEmailVerification();
      _note = 'Sent. Check your inbox and spam folder.';
    } on FirebaseAuthException catch (e) {
      _note = AuthService.friendly(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    try {
      await widget.user.reload();
      final fresh = FirebaseAuth.instance.currentUser;
      if (fresh == null || !fresh.emailVerified) {
        _note = 'Not confirmed yet. Open the link in the email first.';
        return;
      }
      await fresh.getIdToken(true); // the server must see email_verified = true
      final joined = await FunctionsApi().acceptMyInvites();
      _note = joined == 0
          ? 'Email confirmed. No invite found for it yet. If you have an invite code, type it in.'
          : 'Email confirmed. You have joined.';
    } on ApiException catch (e) {
      _note = e.message;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Confirm your email (${widget.user.email}) so your invite can be found automatically.'),
            if (_note != null) ...[const SizedBox(height: 8), Text(_note!)],
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              TextButton(onPressed: _busy ? null : _resend, child: const Text('Send the email again')),
              FilledButton.tonal(onPressed: _busy ? null : _check, child: const Text('I have confirmed it')),
            ]),
          ],
        ),
      ),
    );
  }
}

class _OrgTile extends StatelessWidget {
  const _OrgTile({required this.membership, required this.repo, required this.onTap});

  final Membership membership;
  final Repository repo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Org?>(
      future: repo.getOrg(membership.orgId),
      builder: (context, snap) {
        final name = snap.data?.name ?? membership.orgId;
        return ListTile(
          leading: const CircleAvatar(child: Icon(Icons.school)),
          title: Text(name),
          subtitle: Text(Roles.label(membership.role)),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        );
      },
    );
  }
}
