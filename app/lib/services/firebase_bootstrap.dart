import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../config/env.dart';
import '../firebase_options_dev.dart' as dev;
import '../firebase_options_prod.dart' as prod;

/// Starts Firebase, turns on the offline cache and, in emulator mode,
/// points Auth, Firestore, Functions and Storage at the local emulators.
Future<void> initFirebase() async {
  if (Env.useEmulators) {
    await Firebase.initializeApp(options: _emulatorOptions());
  } else {
    await Firebase.initializeApp(
      options: Env.isProd ? prod.DefaultFirebaseOptions.currentPlatform : dev.DefaultFirebaseOptions.currentPlatform,
    );
  }

  // Offline cache: everything a user has opened stays readable without data,
  // and writes (e.g. "lesson completed") are queued until the connection returns.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );

  if (Env.useEmulators) {
    final host = _emulatorHost();
    FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
    FirebaseFunctions.instanceFor(region: Env.functionsRegion).useFunctionsEmulator(host, 5001);
    await FirebaseStorage.instance.useStorageEmulator(host, 9199);
    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  }
}

/// The Android emulator reaches the PC through 10.0.2.2; everything else uses localhost.
String _emulatorHost() {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return '10.0.2.2';
  return '127.0.0.1';
}

/// Fake options: the emulators accept any values as long as the project id is a demo id.
FirebaseOptions _emulatorOptions() {
  return const FirebaseOptions(
    apiKey: 'demo-api-key',
    appId: '1:000000000000:web:0000000000000000000000',
    messagingSenderId: '000000000000',
    projectId: Env.emulatorProjectId,
    storageBucket: '${Env.emulatorProjectId}.appspot.com',
  );
}
