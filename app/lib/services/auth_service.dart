import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// All the ways to sign in. Each organisation decides which ones it accepts
/// (orgs/{orgId}.settings.auth); the server checks that when someone joins.
class AuthService {
  AuthService([FirebaseAuth? auth]) : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  /// Student-number accounts use a made-up email that never receives mail.
  /// Must match studentEmail() in firebase/functions/src/lib/signin.ts.
  static const studentEmailDomain = 'students.efundasa.com';

  static String studentEmail(String studentNumber, String schoolCode) =>
      '${studentNumber.trim().toLowerCase()}.${schoolCode.trim().toLowerCase()}@$studentEmailDomain';

  static bool isStudentEmail(String? email) => email != null && email.endsWith('@$studentEmailDomain');

  /// Google and Microsoft sign-in work on web, Android, iOS and macOS.
  /// FlutterFire does not support them on Windows and Linux desktop yet, so those show email,
  /// student number and class codes only. (Checked against FlutterFire docs at the time of writing;
  /// re-check when upgrading firebase_auth.)
  static bool get providersSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  Future<void> signInWithEmail(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  Future<void> signInWithStudentNumber({
    required String schoolCode,
    required String studentNumber,
    required String password,
  }) =>
      _auth.signInWithEmailAndPassword(email: studentEmail(studentNumber, schoolCode), password: password);

  /// Creates an email account and sends the verification email.
  /// Invites sent to this email are picked up automatically once it is verified.
  Future<void> createAccount({required String name, required String email, required String password}) async {
    final cred = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
    await cred.user?.updateDisplayName(name.trim());
    await cred.user?.sendEmailVerification();
  }

  Future<void> signInWithGoogle() => _provider(GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'}));

  /// Microsoft 365 / Entra ID work and school accounts (Teams users) and personal Microsoft accounts.
  Future<void> signInWithMicrosoft() =>
      _provider(MicrosoftAuthProvider()..setCustomParameters({'prompt': 'select_account'}));

  Future<void> _provider(AuthProvider provider) async {
    if (kIsWeb) {
      await _auth.signInWithPopup(provider);
    } else {
      await _auth.signInWithProvider(provider);
    }
  }

  /// Messages that are safe to show. Wrong email/password stays vague on purpose.
  static String friendly(FirebaseAuthException e) => switch (e.code) {
        'invalid-email' => 'That email address does not look right.',
        'user-disabled' => 'This account has been disabled. Contact your school or organisation.',
        'too-many-requests' => 'Too many attempts. Wait a few minutes and try again.',
        'network-request-failed' => 'No internet connection. You need to be online to sign in the first time.',
        'email-already-in-use' => 'There is already an account with this email. Sign in instead, or use "Forgot password".',
        'weak-password' => 'Choose a longer password (at least 8 characters).',
        'account-exists-with-different-credential' =>
          'You already have an account with this email. Sign in the way you did before.',
        'popup-closed-by-user' || 'web-context-canceled' || 'canceled' => 'Sign-in was cancelled.',
        'operation-not-allowed' => 'This sign-in method is not switched on yet.',
        _ => 'Sign-in details are incorrect.',
      };
}
