import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:efunda_core/efunda_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Sends caught errors to Firestore appLogs (read by platform staff in Super admin → Error logs).
/// Only when someone is signed in (the rules require it). Never put names, ID numbers or
/// children's details in a log message.
class FirestoreLogSink implements LogSink {
  @override
  Future<void> write(LogEntry entry) async {
    if (FirebaseAuth.instance.currentUser == null) return;
    await FirebaseFirestore.instance.collection('appLogs').add({
      ...entry.toMap(),
      'at': FieldValue.serverTimestamp(),
    });
  }
}
