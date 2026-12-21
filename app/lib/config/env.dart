/// Build-time switches, passed with --dart-define.
///
///   Emulators:  flutter run -d chrome --dart-define=USE_EMULATORS=true
///   Dev:        flutter run -d chrome --dart-define=APP_ENV=dev
///   Pilot/live: flutter build web --dart-define=APP_ENV=prod
class Env {
  const Env._();

  /// Talk to the local Firebase emulators instead of a real project.
  static const bool useEmulators = bool.fromEnvironment('USE_EMULATORS');

  /// Which real Firebase project: 'dev' (efundasa-dev, test data only) or 'prod' (efundasa-prod, real schools).
  /// Defaults to dev, so a build can never reach real learners' data by accident.
  static const String appEnv = String.fromEnvironment('APP_ENV', defaultValue: 'dev');
  static bool get isProd => appEnv == 'prod';

  /// Demo project id used by the emulators (must match firebase/tests/package.json).
  static const String emulatorProjectId = 'demo-efundasa';

  /// Web push key per project (Firebase console → Project settings → Cloud Messaging → Web Push certificates →
  /// Key pair). It is public (every browser receives it), so it may be in the code. Empty: no web notifications.
  static const String _webPushKeyDev = '';
  static const String _webPushKeyProd = '';
  static String get webPushKey => isProd ? _webPushKeyProd : _webPushKeyDev;

  /// Region of the Cloud Functions (must match firebase/functions/src/config.ts).
  static const String functionsRegion = 'africa-south1';
}
