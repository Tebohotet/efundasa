import 'package:efunda_chat/efunda_chat.dart' hide AuditEntry;
import 'package:efunda_core/efunda_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'app.dart';
import 'features/chat/chat_pages.dart';
import 'services/app_log_sink.dart';
import 'services/firebase_bootstrap.dart';

/// Shown in error logs. Keep in step with the version in pubspec.yaml.
const appVersion = '1.0.0';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized(); // video playback (Step 5)
  await initFirebase();
  // Crashes go to Super admin → Error logs (efunda_core).
  AppLog.currentUserId = () => FirebaseAuth.instance.currentUser?.uid;
  AppLog.install(FirestoreLogSink(), version: appVersion);
  // Chat (efunda_chat). The location of each message is read when it is sent and sealed on the server; nobody in
  // the chat sees it. The server decides who may chat (firebase/functions/src/chat/chat.ts).
  EfundaChat.init(const ChatConfig(
    app: 'efundasa',
    location: LocationRule.optional,
    features: ChatFeatures(photos: true, voice: true, video: true, files: true),
    isStaff: isChatStaff,
  ));
  ChatAlerts.start(
    messenger: appMessengerKey,
    open: (id) => appNavigatorKey.currentState?.push(MaterialPageRoute<void>(builder: (_) => ChatThread(conversationId: id))),
  );
  runApp(const EFundaSAApp());
}
