import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../orgs/signed_in_root.dart';
import 'login_screen.dart';

/// Shows the login screen when signed out, and the app when signed in.
/// Signing out from anywhere returns here automatically.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final user = snap.data;
        if (user == null) return const LoginScreen();
        // Key by uid so a different user never sees the previous user's screens.
        return SignedInRoot(key: ValueKey(user.uid), user: user);
      },
    );
  }
}
