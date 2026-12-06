import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../services/functions_api.dart';

/// "I have a class or device code": no username or password.
/// Class codes: a learner joins on their own device. Device codes: a teacher sets up a school PC/tablet once.
/// If nobody is signed in, the device gets an anonymous session first, then joins with the code.
/// Already signed-in people (e.g. a learner joining a second class) just join.
class JoinWithCodeScreen extends StatefulWidget {
  const JoinWithCodeScreen({super.key});

  @override
  State<JoinWithCodeScreen> createState() => _JoinWithCodeScreenState();
}

class _JoinWithCodeScreenState extends State<JoinWithCodeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _api = FunctionsApi();
  // Decided once: the form must not change while an anonymous session starts mid-join.
  final bool _signedIn = FirebaseAuth.instance.currentUser != null;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  static String _clean(String v) => v.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');

  Future<void> _join() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    final auth = FirebaseAuth.instance;
    final startedAnonymous = !_signedIn && auth.currentUser == null;
    try {
      if (startedAnonymous) await auth.signInAnonymously();
      await _api.joinWithCode(code: _clean(_code.text), displayName: _name.text);
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (e) {
      // Don't leave an empty anonymous session behind if joining failed.
      if (startedAnonymous) await auth.signOut();
      setState(() => _error = e.message);
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.code == 'network-request-failed'
          ? 'No internet connection. You need to be online to join a class the first time.'
          : 'Could not start a session (${e.code}).');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(_signedIn ? 'Add a course with a code' : 'Class or device code')),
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
                  Icon(Icons.key_rounded, size: 56, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  Text(
                    'Type the code from your teacher. No email or password needed.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _code,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: theme.textTheme.headlineSmall?.copyWith(letterSpacing: 4),
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(
                      labelText: 'Class code',
                      hintText: 'ABCD-EFGH',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => _clean(v ?? '').length == 8 ? null : 'The code has 8 letters and numbers',
                  ),
                  if (!_signedIn) ...[
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 60,
                      decoration: const InputDecoration(
                        labelText: 'Name (optional)',
                        helperText: "Learner: first name only. Classroom device: a name like 'Lab PC 3'.",
                        helperMaxLines: 2,
                        border: OutlineInputBorder(),
                      ),
                      onFieldSubmitted: (_) => _join(),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy ? null : _join,
                    child: _busy
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Join'),
                  ),
                  if (!_signedIn) ...[
                    const SizedBox(height: 16),
                    Text(
                      'You stay signed in on this device. If you sign out or clear the app, '
                      'you will need the code again.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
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
