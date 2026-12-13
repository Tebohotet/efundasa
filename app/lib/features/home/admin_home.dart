import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../services/functions_api.dart';
import '../../widgets/async_views.dart';
import '../codes/course_codes_sheet.dart';
import '../courses/course_editor_screen.dart';
import '../courses/course_learners_sheet.dart';
import '../people/member_sheet.dart';
import '../people/people_dialogs.dart';
import '../reports/reports_tab.dart';
import '../settings/sign_in_settings.dart';

/// Owner/admin: people (invite, student accounts, remove), courses and sign-in settings.
class AdminHome extends StatelessWidget {
  const AdminHome({super.key, required this.membership, required this.repo});

  final Membership membership;
  final Repository repo;

  @override
  Widget build(BuildContext context) {
    final orgId = membership.orgId;
    return DefaultTabController(
      length: 4,
      child: Column(
        children: [
          const TabBar(tabs: [Tab(text: 'People'), Tab(text: 'Courses'), Tab(text: 'Reports'), Tab(text: 'Sign-in')]),
          Expanded(
            child: TabBarView(
              children: [
                _PeopleTab(me: membership, repo: repo),
                Scaffold(
                  floatingActionButton: FloatingActionButton.extended(
                    onPressed: () => createCourseFlow(context, me: membership, repo: repo),
                    icon: const Icon(Icons.add),
                    label: const Text('New course'),
                  ),
                  body: StreamView<List<Course>>(
                    stream: repo.watchAllCourses(orgId),
                    builder: (context, courses) => courses.isEmpty
                        ? const EmptyMessage(icon: Icons.menu_book, text: 'No courses yet. Tap "New course".')
                        : ListView(padding: const EdgeInsets.only(bottom: 88), children: [
                            for (final c in courses)
                              _CourseTile(
                                course: c,
                                onOpen: () => openCourseEditor(context, me: membership, courseId: c.id, repo: repo),
                                onCodes: () => showCourseCodes(context, orgId: orgId, course: c, repo: repo),
                                onLearners: () => showCourseLearners(context, orgId: orgId, course: c, repo: repo),
                              ),
                          ]),
                  ),
                ),
                ReportsTab(orgId: orgId),
                SignInSettings(orgId: orgId, repo: repo),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PeopleTab extends StatefulWidget {
  const _PeopleTab({required this.me, required this.repo});

  final Membership me;
  final Repository repo;

  @override
  State<_PeopleTab> createState() => _PeopleTabState();
}

class _PeopleTabState extends State<_PeopleTab> {
  late final String _orgId = widget.me.orgId;
  late final Stream<List<Membership>> _members = widget.repo.watchMembers(_orgId);
  late final Stream<List<Invite>> _invites = widget.repo.watchPendingInvites(_orgId);
  final _subs = <StreamSubscription<Object?>>[];

  List<Membership> _latestMembers = const [];
  List<Course> _latestCourses = const [];
  Org? _latestOrg;

  bool get _isOwner => widget.me.role == Roles.owner;

  @override
  void initState() {
    super.initState();
    // Keep the latest values for the "Add" menu; the lists below rebuild from their own streams.
    _subs
      ..add(widget.repo.watchOrg(_orgId).listen((o) => _latestOrg = o, onError: (Object _) {}))
      ..add(widget.repo.watchAllCourses(_orgId).listen((c) => _latestCourses = c, onError: (Object _) {}));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  Future<void> _add() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.mark_email_read_outlined),
            title: const Text('Invite a person'),
            subtitle: const Text('Teacher, parent, learner or admin. They sign in their own way.'),
            onTap: () => Navigator.pop(ctx, 'invite'),
          ),
          ListTile(
            leading: const Icon(Icons.badge_outlined),
            title: const Text('Create a student account'),
            subtitle: const Text('For learners without email: student number + password'),
            onTap: () => Navigator.pop(ctx, 'student'),
          ),
        ]),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'invite') {
      await showInviteDialog(
        context,
        orgId: _orgId,
        canInviteAdmin: _isOwner,
        isSchool: _latestOrg?.type == 'school',
        learners: _latestMembers.where((m) => m.role == Roles.learner && !m.isDevice).toList(),
      );
    } else {
      await showCreateStudentDialog(context, orgId: _orgId, courses: _latestCourses);
    }
  }

  /// Mirrors the server: nobody manages themself or the owner; only an owner manages admins.
  bool _canManage(Membership m) =>
      m.uid != widget.me.uid && m.role != Roles.owner && (m.role != Roles.admin || _isOwner);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add'),
      ),
      body: StreamView<List<Membership>>(
        stream: _members,
        builder: (context, members) {
          _latestMembers = members;
          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              _PeopleList(
                members: members,
                onTap: (m) => showMemberSheet(
                  context,
                  member: m,
                  canManage: _canManage(m),
                  repo: widget.repo,
                  everyone: members,
                  courses: _latestCourses,
                ),
              ),
              StreamBuilder<List<Invite>>(
                stream: _invites,
                builder: (context, snap) => _InviteList(invites: snap.data ?? const []),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InviteList extends StatelessWidget {
  const _InviteList({required this.invites});
  final List<Invite> invites;

  Future<void> _revoke(BuildContext context, Invite i) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Cancel the invite for ${i.displayName}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cancel invite')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await FunctionsApi().revokeInvite(i.code);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (invites.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle('Waiting to join (${invites.length})'),
        for (final i in invites)
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.hourglass_empty_rounded)),
            title: Text(i.displayName),
            subtitle: Text([Roles.label(i.role), 'code ${i.display}', if (i.email != null) i.email!, if (i.phone != null) i.phone!].join(' · ')),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: 'Copy code',
                icon: const Icon(Icons.copy_rounded),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: i.display));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code copied')));
                  }
                },
              ),
              IconButton(tooltip: 'Cancel invite', icon: const Icon(Icons.close_rounded), onPressed: () => _revoke(context, i)),
            ]),
          ),
      ],
    );
  }
}

class _PeopleList extends StatelessWidget {
  const _PeopleList({required this.members, required this.onTap});

  final List<Membership> members;
  final ValueChanged<Membership> onTap;

  static const _order = [Roles.owner, Roles.admin, Roles.teacher, Roles.learner, Roles.parent];

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) {
      return const EmptyMessage(icon: Icons.people_outline, text: 'No people yet.');
    }
    final people = members.where((m) => !m.isDevice).toList();
    final devices = members.where((m) => m.isDevice).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final role in _order)
          if (people.any((m) => m.role == role)) ...[
            SectionTitle('${Roles.label(role)}s (${people.where((m) => m.role == role).length})'),
            for (final m in people.where((m) => m.role == role))
              ListTile(
                leading: CircleAvatar(child: Text(m.displayName.isEmpty ? '?' : m.displayName[0].toUpperCase())),
                title: Text(m.displayName),
                subtitle: Text([
                  if (m.grade != null) 'Grade ${m.grade}',
                  if (m.isMinor) 'Minor',
                  if (m.isCodeOnly) 'Joined with class code',
                  if (m.isManaged) 'Student no. ${m.studentNumber ?? ''}',
                  if (!m.isActive) m.status,
                ].join(' · ')),
                onTap: () => onTap(m),
              ),
          ],
        if (devices.isNotEmpty) ...[
          SectionTitle('Classroom devices (${devices.length})'),
          for (final d in devices)
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.devices_rounded)),
              title: Text(d.displayName),
              subtitle: Text(d.isActive ? 'No login · shared by the class' : d.status),
              onTap: () => onTap(d),
            ),
        ],
      ],
    );
  }
}

class _CourseTile extends StatelessWidget {
  const _CourseTile({required this.course, required this.onOpen, required this.onCodes, required this.onLearners});

  final Course course;
  final VoidCallback onOpen;
  final VoidCallback onCodes;
  final VoidCallback onLearners;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.menu_book),
      title: Text(course.title),
      subtitle: Text(course.caps.summary),
      onTap: onOpen,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Chip(label: Text(course.status)),
          IconButton(tooltip: 'Learners', icon: const Icon(Icons.groups_outlined), onPressed: onLearners),
          IconButton(tooltip: 'Class codes', icon: const Icon(Icons.key_rounded), onPressed: onCodes),
        ],
      ),
    );
  }
}
