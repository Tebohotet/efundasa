import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';
import '../codes/course_codes_sheet.dart';
import '../courses/course_editor_screen.dart';
import '../courses/course_learners_sheet.dart';

/// Teacher: the courses assigned to them, each with its learners and class codes.
class TeacherHome extends StatelessWidget {
  const TeacherHome({super.key, required this.membership, required this.repo});

  final Membership membership;
  final Repository repo;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => createCourseFlow(context, me: membership, repo: repo),
        icon: const Icon(Icons.add),
        label: const Text('New course'),
      ),
      body: StreamView<List<Course>>(
      stream: repo.watchTeacherCourses(membership.orgId, membership.uid),
      builder: (context, courses) {
        if (courses.isEmpty) {
          return const EmptyMessage(
            icon: Icons.menu_book,
            text: 'No courses yet. Tap "New course", or ask your admin to add you to one.',
          );
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            const SectionTitle('My courses'),
            for (final c in courses)
              ListTile(
                leading: const Icon(Icons.menu_book),
                title: Text(c.title),
                subtitle: Text(c.caps.isEmpty ? c.description : c.caps.summary, maxLines: 2, overflow: TextOverflow.ellipsis),
                onTap: () => openCourseEditor(context, me: membership, courseId: c.id, repo: repo),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Chip(label: Text(c.status)),
                    IconButton(
                      tooltip: 'Learners',
                      icon: const Icon(Icons.groups_outlined),
                      onPressed: () => showCourseLearners(context, orgId: membership.orgId, course: c, repo: repo),
                    ),
                    IconButton(
                      tooltip: 'Class codes',
                      icon: const Icon(Icons.key_rounded),
                      onPressed: () => showCourseCodes(context, orgId: membership.orgId, course: c, repo: repo),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
      ),
    );
  }
}
