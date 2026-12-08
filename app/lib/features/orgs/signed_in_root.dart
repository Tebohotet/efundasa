import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../../models/models.dart';
import '../../services/functions_api.dart';
import '../home/home_shell.dart';
import 'org_picker_screen.dart';

/// Holds which organisation the signed-in person is working in.
/// No organisation chosen yet -> picker. Chosen -> that organisation's home screen.
class SignedInRoot extends StatefulWidget {
  const SignedInRoot({super.key, required this.user});

  final User user;

  @override
  State<SignedInRoot> createState() => _SignedInRootState();
}

class _SignedInRootState extends State<SignedInRoot> {
  final _repo = Repository();
  Membership? _selected;

  // Go straight in when someone belongs to exactly one organisation,
  // but not after they have tapped "Switch organisation".
  bool _autoSelect = true;

  @override
  void initState() {
    super.initState();
    // Pick up invites sent to this person's verified email or phone. Best effort: offline or
    // an error just means they can still type the invite code.
    if (!widget.user.isAnonymous) {
      FunctionsApi().acceptMyInvites().then((_) {}, onError: (Object _) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    if (selected == null) {
      return OrgPickerScreen(
        user: widget.user,
        repo: _repo,
        autoSelectSingle: _autoSelect,
        onSelected: (m) => setState(() => _selected = m),
      );
    }
    return HomeShell(
      user: widget.user,
      membership: selected,
      repo: _repo,
      onSwitchOrg: () => setState(() {
        _selected = null;
        _autoSelect = false;
      }),
    );
  }
}
