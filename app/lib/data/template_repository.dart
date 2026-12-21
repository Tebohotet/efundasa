import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:efunda_core/efunda_core.dart';

import '../models/models.dart';

/// Reads for the shared template features: streaks, audit log and the platform admin area.
/// Every query here has a rules test in firebase/tests/firestore.rules.test.js.
class TemplateRepository {
  TemplateRepository([FirebaseFirestore? db]) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Streak, points and badges of one learner (worked out by the server).
  Stream<Engagement> watchEngagement(String orgId, String learnerUid) => _db
      .doc('orgs/$orgId/engagement/$learnerUid')
      .snapshots()
      .map((s) => Engagement.fromMap(s.data()));

  /// Latest entries of an organisation's audit log (admins and platform staff).
  Stream<List<AuditEntry>> watchAuditLog(String orgId, {int limit = 200}) => _db
      .collection('orgs/$orgId/auditLog')
      .orderBy('at', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map(AuditEntry.fromDoc).toList());

  /// Every organisation (platform staff only).
  Stream<List<Org>> watchAllOrgs() => _db
      .collection('orgs')
      .snapshots()
      .map((s) => s.docs.map(Org.fromDoc).toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())));

  /// Latest app error logs (platform staff only).
  Future<List<LogEntry>> loadLogs({int limit = 300}) async {
    final s = await _db.collection('appLogs').orderBy('at', descending: true).limit(limit).get();
    return [
      for (final d in s.docs)
        LogEntry(
          id: d.id,
          level: (d.data()['level'] as String?) ?? 'info',
          message: (d.data()['message'] as String?) ?? '',
          source: d.data()['source'] as String?,
          stack: d.data()['stack'] as String?,
          userId: d.data()['userId'] as String?,
          orgId: d.data()['orgId'] as String?,
          appVersion: d.data()['appVersion'] as String?,
          platform: d.data()['platform'] as String?,
          time: (d.data()['at'] as Timestamp?)?.toDate(),
        ),
    ];
  }

  /// Deletes the given log entries (platform staff only), 400 per batch.
  Future<void> deleteLogs(List<LogEntry> entries) async {
    final ids = [for (final e in entries) if (e.id != null) e.id!];
    for (var i = 0; i < ids.length; i += 400) {
      final batch = _db.batch();
      for (final id in ids.skip(i).take(400)) {
        batch.delete(_db.collection('appLogs').doc(id));
      }
      await batch.commit();
    }
  }
}
