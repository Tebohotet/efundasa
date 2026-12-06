import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';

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
                      : ListView(children: [for (final c in courses) _CourseTile(course: c)]),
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
    return ListView(
      children: [
        for (final role in _order)
          if (members.any((m) => m.role == role)) ...[
            SectionTitle('${Roles.label(role)}s (${members.where((m) => m.role == role).length})'),
            for (final m in members.where((m) => m.role == role))
              ListTile(
                leading: CircleAvatar(child: Text(m.displayName.isEmpty ? '?' : m.displayName[0].toUpperCase())),
                title: Text(m.displayName),
                subtitle: Text([
                  if (m.grade != null) 'Grade ${m.grade}',
                  if (m.isMinor) 'Minor',
                  if (!m.isActive) m.status,
                ].join(' · ')),
              ),
          ],
      ],
    );
  }
}

class _CourseTile extends StatelessWidget {
  const _CourseTile({required this.course});

  final Course course;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.menu_book),
      title: Text(course.title),
      subtitle: Text([
        if (course.capsSubject != null) course.capsSubject!,
        if (course.capsGrade != null) 'Grade ${course.capsGrade}',
      ].join(' · ')),
      trailing: Chip(label: Text(course.status)),
    );
  }
}
