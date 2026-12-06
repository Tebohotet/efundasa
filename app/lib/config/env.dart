/// Build-time switches, passed with --dart-define.
///
///   flutter run -d chrome --dart-define=USE_EMULATORS=true
class Env {
  const Env._();

  /// Talk to the local Firebase emulators instead of a real project.
  static const bool useEmulators = bool.fromEnvironment('USE_EMULATORS');

  /// Demo project id used by the emulators (must match firebase/tests/package.json).
  static const String emulatorProjectId = 'demo-efundasa';

  /// Region of the Cloud Functions (must match firebase/functions/src/config.ts).
  static const String functionsRegion = 'africa-south1';
}
