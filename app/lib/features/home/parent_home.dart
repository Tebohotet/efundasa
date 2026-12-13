import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';
import '../parent/child_course_screen.dart';
import 'learner_home.dart';

/// Parent: only the children the school has linked to them. For each child: courses with
/// "x of y lessons completed", when they were last active, and a lesson-by-lesson page.
class ParentHome extends StatelessWidget {
  const ParentHome({super.key, required this.membership, required this.repo});

  final Membership membership;
  final Repository repo;

  static const _relationships = {'mother': 'Mother', 'father': 'Father', 'guardian': 'Guardian', 'other': 'Other'};

  @override
  Widget build(BuildContext context) {
    return StreamView<List<GuardianLink>>(
      stream: repo.watchMyChildren(membership.orgId, membership.uid),
      builder: (context, children) {
        if (children.isEmpty) {
          return const EmptyMessage(
            icon: Icons.family_restroom,
            text: 'No children are linked to your account yet. Ask the school to link you.',
          );
        }
        final sorted = [...children]..sort((a, b) => a.learnerDisplayName.compareTo(b.learnerDisplayName));
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const SectionTitle('My children'),
            for (final child in sorted)
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: ExpansionTile(
                  initiallyExpanded: sorted.length == 1,
                  leading: CircleAvatar(
                    child: Text(child.learnerDisplayName.isEmpty ? '?' : child.learnerDisplayName[0].toUpperCase()),
                  ),
                  title: Text(child.learnerDisplayName),
                  subtitle: Text('You are linked as ${_relationships[child.relationship] ?? child.relationship}'),
                  children: [
                    LearnerCourses(
                      orgId: membership.orgId,
                      learnerUid: child.learnerUid,
                      repo: repo,
                      heading: 'Courses',
                      shrinkWrap: true,
                      showLastActivity: true,
                      onOpen: (course) => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => ChildCourseScreen(orgId: membership.orgId, child: child, course: course, repo: repo),
                      )),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
