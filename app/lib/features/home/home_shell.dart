import 'package:efunda_chat/efunda_chat.dart' hide AuditEntry;
import 'package:efunda_core/efunda_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../data/template_repository.dart';
import '../../models/models.dart';
import '../../services/functions_api.dart';
import '../../widgets/sign_out.dart';
import '../admin/audit_log_screen.dart';
import '../admin/super_admin_page.dart';
import '../chat/chat_pages.dart';
import '../join/join_with_code_screen.dart';
import '../reports/reports_tab.dart';
import '../settings/sign_in_settings.dart';
import 'admin_home.dart';
import 'learner_home.dart';
import 'parent_home.dart';
import 'teacher_home.dart';

/// Frame around every home screen, built on the shared template (efunda_core EfundaShell):
/// organisation name, role, profile menu, and navigation that fits the screen (bottom bar on
/// phones, side rail on tablets and PCs). The pages depend on the person's role here.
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
  // The organisation and the platform-staff claim are loaded together, so the navigation
  // is built once with the right pages.
  late final Future<(Org?, bool)> _setup = () async {
    final org = await widget.repo.getOrg(widget.membership.orgId);
    final token = await widget.user.getIdTokenResult();
    return (org, token.claims?['platformAdmin'] == true);
  }();

  // Two listeners (title-bar streak and the progress page): one stream each.
  late final Stream<Engagement> _streak = _watchEngagement();
  late final Stream<Engagement> _engagement = _watchEngagement();

  Stream<Engagement> _watchEngagement() =>
      TemplateRepository().watchEngagement(widget.membership.orgId, widget.membership.uid);

  @override
  void initState() {
    super.initState();
    AppLog.currentOrgId = () => widget.membership.orgId;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(Org?, bool)>(
      future: _setup,
      builder: (context, snap) {
        if (!snap.hasData && !snap.hasError) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final (org, platformAdmin) = snap.data ?? (null, false);
        return _shell(context, org, platformAdmin);
      },
    );
  }

  Widget _shell(BuildContext context, Org? org, bool platformAdmin) {
    final m = widget.membership;
    final orgName = org?.name ?? 'eFundaSA';
    final showStreak = m.role == Roles.learner && !m.isDevice;
    return EfundaShell(
      title: orgName,
      subtitle: m.isDevice ? 'Classroom device · ${m.displayName}' : '${m.displayName} · ${Roles.label(m.role)}',
      destinations: [
        ..._destinationsFor(m),
        // Chat: not on shared classroom devices or class-code sessions (nobody to answer to).
        if (!m.hasNoLogin)
          ShellDestination(
            label: 'Messages',
            icon: Icons.forum_outlined,
            selectedIcon: Icons.forum,
            builder: (_) => const MessagesPage(),
          ),
        if (platformAdmin && !m.isDevice)
          ShellDestination(
            label: 'Super admin',
            icon: Icons.shield_outlined,
            selectedIcon: Icons.shield,
            builder: (_) => SuperAdminPage(repo: widget.repo),
          ),
      ],
      actions: [
        if (showStreak)
          StreamBuilder<Engagement>(
            stream: _streak,
            builder: (context, snap) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: StreakChip(engagement: snap.data ?? Engagement.empty, today: dayKey(DateTime.now())),
            ),
          ),
        // Classroom devices: no sign-out or switching for learners; one teacher button instead.
        if (m.isDevice)
          IconButton(
            tooltip: 'Teacher options',
            icon: const Icon(Icons.admin_panel_settings_outlined),
            onPressed: () => _teacherOptions(context),
          ),
      ],
      profileMenu: m.isDevice
          ? null
          : ProfileMenu(
              name: m.displayName,
              detail: '${Roles.label(m.role)} · $orgName',
              photoUrl: widget.user.photoURL,
              items: [
                if (Roles.isAdmin(m.role))
                  ProfileMenuItem(
                    label: 'Activity log',
                    icon: Icons.history,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => AuditLogScreen(orgId: m.orgId, orgName: orgName, repo: widget.repo),
                    )),
                  ),
                if (Roles.isAdmin(m.role))
                  ProfileMenuItem(
                    label: 'School chat settings',
                    icon: Icons.forum_outlined,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => SchoolChatSettingsPage(orgId: m.orgId),
                    )),
                  ),
                if (!m.hasNoLogin) ProfileMenuItem(label: 'Get help', icon: Icons.help_outline, onTap: () => startHelpChat(context)),
                ProfileMenuItem(label: 'Switch organisation', icon: Icons.swap_horiz, onTap: widget.onSwitchOrg),
                ProfileMenuItem(
                  label: 'Sign out',
                  icon: Icons.logout,
                  danger: true,
                  dividerBefore: true,
                  onTap: () => confirmSignOut(context),
                ),
              ],
            ),
    );
  }

  List<ShellDestination> _destinationsFor(Membership m) {
    final repo = widget.repo;
    switch (m.role) {
      case Roles.owner:
      case Roles.admin:
        return [
          ShellDestination(label: 'People', icon: Icons.people_outline, selectedIcon: Icons.people,
              builder: (_) => AdminPeoplePage(me: m, repo: repo)),
          ShellDestination(label: 'Courses', icon: Icons.menu_book_outlined, selectedIcon: Icons.menu_book,
              builder: (_) => AdminCoursesPage(membership: m, repo: repo)),
          ShellDestination(label: 'Reports', icon: Icons.insights_outlined, selectedIcon: Icons.insights,
              builder: (_) => ReportsTab(orgId: m.orgId)),
          ShellDestination(label: 'Settings', icon: Icons.settings_outlined, selectedIcon: Icons.settings,
              builder: (_) => SignInSettings(orgId: m.orgId, repo: repo)),
        ];
      case Roles.teacher:
        return [
          ShellDestination(label: 'Courses', icon: Icons.menu_book_outlined, selectedIcon: Icons.menu_book,
              builder: (_) => TeacherHome(membership: m, repo: repo)),
        ];
      case Roles.learner:
        return [
          ShellDestination(label: 'Courses', icon: Icons.menu_book_outlined, selectedIcon: Icons.menu_book,
              builder: (_) => LearnerHome(membership: m, repo: repo)),
          // A shared classroom device has no personal streak.
          if (!m.isDevice)
            ShellDestination(label: 'My progress', icon: Icons.emoji_events_outlined, selectedIcon: Icons.emoji_events,
                builder: (_) => _MyProgress(stream: _engagement)),
        ];
      case Roles.parent:
        return [
          ShellDestination(label: 'Children', icon: Icons.family_restroom,
              builder: (_) => ParentHome(membership: m, repo: repo)),
        ];
      default:
        return [
          ShellDestination(label: 'Home', icon: Icons.home_outlined,
              builder: (_) => Center(child: Text('Unknown role "${m.role}". Contact your administrator.'))),
        ];
    }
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
}

/// Learner: streak, points and badges (worked out by the server).
class _MyProgress extends StatelessWidget {
  const _MyProgress({required this.stream});

  final Stream<Engagement> stream;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Engagement>(
      stream: stream,
      builder: (context, snap) => ListView(
        padding: const EdgeInsets.all(12),
        children: [
          EngagementCard(engagement: snap.data ?? Engagement.empty, today: dayKey(DateTime.now())),
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('Finish a lesson to earn 10 points. Finish a whole course for 50 more. '
                'Learn every day to build your streak.'),
          ),
        ],
      ),
    );
  }
}
