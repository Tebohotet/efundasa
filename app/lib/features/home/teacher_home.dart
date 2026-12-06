import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';

/// Teacher: the courses assigned to them. Creating and editing courses comes in Step 4.
class TeacherHome extends StatelessWidget {
  const TeacherHome({super.key, required this.membership, required this.repo});

  final Membership membership;
  final Repository repo;

  @override
  Widget build(BuildContext context) {
    return StreamView<List<Course>>(
      stream: repo.watchTeacherCourses(membership.orgId, membership.uid),
      builder: (context, courses) {
        if (courses.isEmpty) {
          return const EmptyMessage(
            icon: Icons.menu_book,
            text: 'No courses are assigned to you yet.',
          );
        }
        return ListView(
          children: [
            const SectionTitle('My courses'),
            for (final c in courses)
              ListTile(
                leading: const Icon(Icons.menu_book),
                title: Text(c.title),
                subtitle: Text(c.description, maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: Chip(label: Text(c.status)),
              ),
          ],
        );
      },
    );
  }
}
