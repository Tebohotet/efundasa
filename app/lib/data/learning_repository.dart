import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../models/models.dart';
import 'offline/offline_files_stub.dart' if (dart.library.io) 'offline/offline_files_io.dart';

/// What a learner (or a classroom device) needs: published lessons, progress, and lesson files,
/// opened from the device when saved for offline use.
class LearningRepository {
  LearningRepository({FirebaseFirestore? db, FirebaseStorage? storage, OfflineFiles? offline})
      : _db = db ?? FirebaseFirestore.instance,
        _storage = storage ?? FirebaseStorage.instance,
        offline = offline ?? OfflineFiles();

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;
  final OfflineFiles offline;

  static bool get offlineSupported => OfflineFiles.supported;

  DocumentReference<Map<String, dynamic>> _org(String orgId) => _db.collection('orgs').doc(orgId);

  /// Published lessons in order. The rules only allow learners to ask for published lessons.
  Stream<List<Lesson>> watchPublishedLessons(String orgId, String courseId) {
    return _org(orgId)
        .collection('courses')
        .doc(courseId)
        .collection('lessons')
        .where('status', isEqualTo: 'published')
        .orderBy('order')
        .snapshots()
        .map((s) => s.docs.map(Lesson.fromDoc).toList());
  }

  /// Ids of the lessons this learner completed in one course.
  Stream<Set<String>> watchCompleted(String orgId, String learnerUid, String courseId) {
    return _org(orgId)
        .collection('progress')
        .where('learnerUid', isEqualTo: learnerUid)
        .snapshots()
        .map((s) => s.docs
            .map(Progress.fromDoc)
            .where((p) => p.courseId == courseId && p.completed)
            .map((p) => p.lessonId)
            .toSet());
  }

  /// Marks a lesson done (or not). Works offline: Firestore queues the write until online.
  Future<void> setCompleted({
    required String orgId,
    required String courseId,
    required String lessonId,
    required String learnerUid,
    required bool completed,
  }) {
    return _org(orgId).collection('progress').doc('${learnerUid}_$lessonId').set({
      'learnerUid': learnerUid,
      'courseId': courseId,
      'lessonId': lessonId,
      'completed': completed,
      if (completed) 'completedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Where to open a lesson file: the saved copy if there is one, otherwise a download link.
  Future<({String source, bool isLocal})> fileSource(String orgId, String courseId, String storagePath) async {
    final local = await offline.localPath(orgId, courseId, storagePath);
    if (local != null) return (source: local, isLocal: true);
    return (source: await _storage.ref(storagePath).getDownloadURL(), isLocal: false);
  }

  /// Saves a lesson file on this device for offline use.
  Future<void> saveOffline(String orgId, String courseId, String storagePath,
      {void Function(double progress)? onProgress}) async {
    final url = await _storage.ref(storagePath).getDownloadURL();
    await offline.download(url, orgId, courseId, storagePath, onProgress: onProgress);
  }
}
