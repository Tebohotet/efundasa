import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';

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
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: StreamView<List<Membership>>(
        stream: repo.watchMyMemberships(user.uid),
        builder: (context, memberships) {
          final active = memberships.where((m) => m.isActive).toList();
          if (active.isEmpty) {
            return EmptyMessage(
              icon: Icons.domain_disabled,
              text: 'You are signed in as ${user.email}, but no organisation has added you yet '
                  '(or your access is suspended). Contact your school or organisation.',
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
