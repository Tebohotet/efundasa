import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';
import '../codes/course_codes_sheet.dart';

/// Owner/admin: everyone in the organisation and all courses.
/// Adding people, enrolling and linking parents come in Step 3.
class AdminHome extends StatelessWidget {
  const AdminHome({super.key, required this.membership, required this.repo});

  final Membership membership;
  final Repository repo;

  @override
  Widget build(BuildContext context) {
    final orgId = membership.orgId;
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(tabs: [Tab(text: 'People'), Tab(text: 'Courses')]),
          Expanded(
            child: TabBarView(
              children: [
                StreamView<List<Membership>>(
                  stream: repo.watchMembers(orgId),
                  builder: (context, members) => _PeopleList(members: members),
                ),
                StreamView<List<Course>>(
                  stream: repo.watchAllCourses(orgId),
                  builder: (context, courses) => courses.isEmpty
                      ? const EmptyMessage(icon: Icons.menu_book, text: 'No courses yet.')
                      : ListView(children: [
                          for (final c in courses)
                            _CourseTile(
                              course: c,
                              onCodes: () => showCourseCodes(context, orgId: orgId, course: c, repo: repo),
                            ),
                        ]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PeopleList extends StatelessWidget {
  const _PeopleList({required this.members});

  final List<Membership> members;

  static const _order = [Roles.owner, Roles.admin, Roles.teacher, Roles.learner, Roles.parent];

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) {
      return const EmptyMessage(icon: Icons.people_outline, text: 'No people yet.');
    }
    final people = members.where((m) => !m.isDevice).toList();
    final devices = members.where((m) => m.isDevice).toList();
    return ListView(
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
                  if (!m.isActive) m.status,
                ].join(' · ')),
              ),
          ],
        if (devices.isNotEmpty) ...[
          SectionTitle('Classroom devices (${devices.length})'),
          for (final d in devices)
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.devices_rounded)),
              title: Text(d.displayName),
              subtitle: Text(d.isActive ? 'No login · shared by the class' : d.status),
            ),
        ],
      ],
    );
  }
}

class _CourseTile extends StatelessWidget {
  const _CourseTile({required this.course, required this.onCodes});

  final Course course;
  final VoidCallback onCodes;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.menu_book),
      title: Text(course.title),
      subtitle: Text([
        if (course.capsSubject != null) course.capsSubject!,
        if (course.capsGrade != null) 'Grade ${course.capsGrade}',
      ].join(' · ')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Chip(label: Text(course.status)),
          IconButton(tooltip: 'Class codes', icon: const Icon(Icons.key_rounded), onPressed: onCodes),
        ],
      ),
    );
  }
}
