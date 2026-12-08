import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../services/functions_api.dart';

/// Signs out, but warns people who joined with a class code: they have no password,
/// so signing out means they need the code again and start a new (empty) session.
/// Their code-only membership is removed so it does not stay on the school's People list.
Future<void> confirmSignOut(BuildContext context) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return;
  if (!user.isAnonymous) {
    await FirebaseAuth.instance.signOut();
    return;
  }
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Sign out?'),
      content: const Text(
        'You joined with a class code and have no password. If you sign out, you will need the code '
        'again, and your progress so far will not come back on this device.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay signed in')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out')),
      ],
    ),
  );
  if (ok != true) return;
  try {
    final memberships = await Repository().watchMyMemberships(user.uid).first;
    final api = FunctionsApi();
    for (final m in memberships) {
      await api.removeMember(orgId: m.orgId);
    }
  } catch (_) {
    // Offline or already gone: sign out anyway. An admin can remove the entry under People.
  }
  await FirebaseAuth.instance.signOut();
}
