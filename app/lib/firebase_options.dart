// PLACEHOLDER. Replace by running, in the app folder:
//
//   flutterfire configure --project=efundasa-dev
//
// That command overwrites this file with the real settings for each platform.
// Until then the app only works against the emulators (USE_EMULATORS=true).

import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    throw UnsupportedError(
      'Firebase is not configured yet. Run "flutterfire configure --project=efundasa-dev", '
      'or start the app with --dart-define=USE_EMULATORS=true.',
    );
  }
}
