import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../widgets/async_views.dart';
import 'learner_home.dart';

/// Parent: only the children the school has linked to them, with each child's courses and progress.
class ParentHome extends StatelessWidget {
  const ParentHome({super.key, required this.membership, required this.repo});

  final Membership membership;
  final Repository repo;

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
        return ListView(
          children: [
            for (final child in children)
              ExpansionTile(
                initiallyExpanded: children.length == 1,
                leading: const CircleAvatar(child: Icon(Icons.child_care)),
                title: Text(child.learnerDisplayName),
                subtitle: Text('You are linked as: ${child.relationship}'),
                children: [
                  LearnerCourses(
                    orgId: membership.orgId,
                    learnerUid: child.learnerUid,
                    repo: repo,
                    heading: 'Courses',
                    shrinkWrap: true,
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}
