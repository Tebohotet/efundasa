import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../config/env.dart';
import '../../services/auth_service.dart';
import '../join/join_with_code_screen.dart';
import 'create_account_screen.dart';

/// Every way in, on one screen. Which ones an organisation accepts is checked by the server
/// when the person joins (invite or class code), so this screen offers all of them.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

enum _Mode { email, student }

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _schoolCode = TextEditingController();
  final _studentNumber = TextEditingController();
  final _auth = AuthService();
  _Mode _mode = _Mode.email;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _schoolCode.dispose();
    _studentNumber.dispose();
    super.dispose();
  }

  /// Runs a sign-in action; AuthGate switches screens on success.
  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = AuthService.friendly(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _signIn() {
    if (!_formKey.currentState!.validate()) return;
    _run(() => _mode == _Mode.email
        ? _auth.signInWithEmail(_email.text, _password.text)
        : _auth.signInWithStudentNumber(
            schoolCode: _schoolCode.text, studentNumber: _studentNumber.text, password: _password.text));
  }

  Future<void> _resetPassword() async {
    if (_mode == _Mode.student) {
      setState(() => _error = 'Ask your teacher or school office to reset your password.');
      return;
    }
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Type your email address first, then tap "Forgot password".');
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('If $email has an account, a reset link is on its way. Check your inbox and spam folder.')),
      );
    } on FirebaseAuthException catch (e) {
      setState(() => _error = AuthService.friendly(e));
    }
  }

  void _push(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final student = _mode == _Mode.student;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.school_rounded, size: 64, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  Text('eFundaSA', textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 4),
                  Text('Learn anywhere, even offline.', textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 24),
                  SegmentedButton<_Mode>(
                    segments: const [
                      ButtonSegment(value: _Mode.email, icon: Icon(Icons.email_outlined), label: Text('Email')),
                      ButtonSegment(value: _Mode.student, icon: Icon(Icons.badge_outlined), label: Text('Student number')),
                    ],
                    selected: {_mode},
                    onSelectionChanged: _busy ? null : (s) => setState(() {
                      _mode = s.first;
                      _error = null;
                    }),
                  ),
                  const SizedBox(height: 16),
                  if (!student)
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                      validator: (v) => (v == null || !v.contains('@')) ? 'Enter your email address' : null,
                    )
                  else ...[
                    TextFormField(
                      controller: _schoolCode,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'School code',
                        helperText: 'Your school gives you this, e.g. sunrise',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().length < 2) ? 'Enter your school code' : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _studentNumber,
                      autocorrect: false,
                      decoration: const InputDecoration(labelText: 'Student number', border: OutlineInputBorder()),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter your student number' : null,
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
                    validator: (v) => (v == null || v.isEmpty) ? 'Enter your password' : null,
                    onFieldSubmitted: (_) => _signIn(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _signIn,
                    child: _busy
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Sign in'),
                  ),
                  TextButton(onPressed: _busy ? null : _resetPassword, child: const Text('Forgot password')),
                  const SizedBox(height: 8),
                  Row(children: [
                    const Expanded(child: Divider()),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('or', style: theme.textTheme.bodySmall)),
                    const Expanded(child: Divider()),
                  ]),
                  const SizedBox(height: 8),
                  if (AuthService.providersSupported) ...[
                    OutlinedButton.icon(
                      icon: const Icon(Icons.g_mobiledata_rounded),
                      label: const Text('Continue with Google'),
                      onPressed: _busy ? null : () => _run(_auth.signInWithGoogle),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.window_rounded),
                      label: const Text('Continue with Microsoft (Teams / Office 365)'),
                      onPressed: _busy ? null : () => _run(_auth.signInWithMicrosoft),
                    ),
                    const SizedBox(height: 8),
                  ],
                  OutlinedButton.icon(
                    icon: const Icon(Icons.key_rounded),
                    label: const Text('I have a class or device code'),
                    onPressed: _busy ? null : () => _push(const JoinWithCodeScreen()),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _busy ? null : () => _push(const CreateAccountScreen()),
                    child: const Text('Got an invite? Create an account'),
                  ),
                  if (Env.useEmulators) ...[
                    const SizedBox(height: 16),
                    Card(
                      color: theme.colorScheme.tertiaryContainer,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'EMULATOR MODE (demo data)\n'
                          'admin@demo.test · teacher@demo.test · learner@demo.test · parent@demo.test\n'
                          'Password: Demo-Pass-2026\n'
                          'Student number: school code sunrise · student 2026001 · password Demo-Pass-2026\n'
                          'Learner class code: MATH-KZN7 · Classroom device code: LABS-PC22\n'
                          'Invite code (teacher): NVTE-TCH2',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
