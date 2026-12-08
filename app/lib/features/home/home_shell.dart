import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../services/functions_api.dart';
import '../../widgets/sign_out.dart';
import '../join/join_with_code_screen.dart';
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
                m.isDevice ? 'Classroom device · ${m.displayName}' : '${m.displayName} · ${Roles.label(m.role)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        // Classroom devices: no sign-out or switching for learners; one teacher button instead.
        actions: m.isDevice
            ? [
                IconButton(
                  tooltip: 'Teacher options',
                  icon: const Icon(Icons.admin_panel_settings_outlined),
                  onPressed: () => _teacherOptions(context),
                ),
              ]
            : [
          IconButton(
            tooltip: 'Switch organisation',
            icon: const Icon(Icons.swap_horiz),
            onPressed: widget.onSwitchOrg,
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => confirmSignOut(context),
          ),
        ],
      ),
      body: _bodyFor(m),
    );
  }

  Future<void> _teacherOptions(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Teacher options'),
              subtitle: Text('For the teacher only. Learners do not need anything here.'),
            ),
            ListTile(
              leading: const Icon(Icons.add_circle_outline),
              title: const Text('Add a course to this device'),
              subtitle: const Text('Type another class or device code'),
              onTap: () => Navigator.pop(ctx, 'add'),
            ),
            ListTile(
              leading: const Icon(Icons.link_off),
              title: const Text('Remove this device from the school'),
              onTap: () => Navigator.pop(ctx, 'remove'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted || choice == null) return;
    if (choice == 'add') {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const JoinWithCodeScreen()));
    } else if (choice == 'remove') {
      await _confirmRemoveDevice(context);
    }
  }

  /// Typing REMOVE stops a learner from unlinking the device by tapping around.
  Future<void> _confirmRemoveDevice(BuildContext context) async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Remove this device?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('The device will need a device code again to show the courses. Type REMOVE to confirm.'),
              TextField(controller: controller, autofocus: true, onChanged: (_) => setState(() {})),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: controller.text.trim().toUpperCase() == 'REMOVE' ? () => Navigator.pop(ctx, true) : null,
              child: const Text('Remove'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (ok != true) return;
    // Take the device off the school's People list, then sign out. If that fails (e.g. offline),
    // sign out anyway: an admin can remove the device under People.
    try {
      await FunctionsApi().removeMember(orgId: widget.membership.orgId);
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${e.message} The device is signed out; an admin can remove it under People.'),
        ));
      }
    }
    await FirebaseAuth.instance.signOut();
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
