import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import 'admin_home.dart';
import 'learner_home.dart';
import 'parent_home.dart';
import 'teacher_home.dart';

/// Frame around every home screen: organisation name, role, switch and sign-out.
/// The body is chosen by the person's role in this organisation.
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.user,
    required this.membership,
    required this.repo,
    required this.onSwitchOrg,
  });

  final User user;
  final Membership membership;
  final Repository repo;
  final VoidCallback onSwitchOrg;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final Future<Org?> _org = widget.repo.getOrg(widget.membership.orgId);

  @override
  Widget build(BuildContext context) {
    final m = widget.membership;
    return Scaffold(
      appBar: AppBar(
        title: FutureBuilder<Org?>(
          future: _org,
          builder: (context, snap) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(snap.data?.name ?? 'eFundaSA'),
              Text(
                '${m.displayName} · ${Roles.label(m.role)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Switch organisation',
            icon: const Icon(Icons.swap_horiz),
            onPressed: widget.onSwitchOrg,
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: _bodyFor(m),
    );
  }

  Widget _bodyFor(Membership m) {
    final repo = widget.repo;
    switch (m.role) {
      case Roles.owner:
      case Roles.admin:
        return AdminHome(membership: m, repo: repo);
      case Roles.teacher:
        return TeacherHome(membership: m, repo: repo);
      case Roles.learner:
        return LearnerHome(membership: m, repo: repo);
      case Roles.parent:
        return ParentHome(membership: m, repo: repo);
      default:
        return Center(child: Text('Unknown role "${m.role}". Contact your administrator.'));
    }
  }
}
