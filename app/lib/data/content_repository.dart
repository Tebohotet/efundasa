import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../models/models.dart';
import 'upload/put_file_stub.dart' if (dart.library.io) 'upload/put_file_io.dart';

/// Courses and lessons: create, edit, order, publish, and lesson files in Cloud Storage.
/// Writes go straight to Firestore/Storage; the security rules decide who may write
/// (admins, and teachers listed on the course).
class ContentRepository {
  ContentRepository({FirebaseFirestore? db, FirebaseStorage? storage})
      : _db = db ?? FirebaseFirestore.instance,
        _storage = storage ?? FirebaseStorage.instance;

  final FirebaseFirestore _db;
  final FirebaseStorage _storage;

  // Same limits as storage.rules.
  static const maxVideoBytes = 500 * 1024 * 1024;
  static const maxOtherBytes = 50 * 1024 * 1024;

  CollectionReference<Map<String, dynamic>> _courses(String orgId) =>
      _db.collection('orgs').doc(orgId).collection('courses');

  CollectionReference<Map<String, dynamic>> _lessons(String orgId, String courseId) =>
      _courses(orgId).doc(courseId).collection('lessons');

  // ---------------- courses ----------------

  Stream<Course?> watchCourse(String orgId, String courseId) =>
      _courses(orgId).doc(courseId).snapshots().map((d) => d.exists ? Course.fromDoc(d) : null);

  /// Creates a draft course and returns its id.
  Future<String> createCourse(
    String orgId, {
    required String createdBy,
    required String title,
    required String description,
    required List<String> teacherIds,
    required Caps caps,
  }) async {
    final ref = _courses(orgId).doc();
    await ref.set({
      'title': title.trim(),
      'description': description.trim(),
      'status': 'draft',
      'teacherIds': teacherIds,
      'createdBy': createdBy,
      'caps': caps.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  Future<void> updateCourse(
    String orgId,
    String courseId, {
    String? title,
    String? description,
    List<String>? teacherIds,
    Caps? caps,
    String? status,
  }) {
    return _courses(orgId).doc(courseId).update({
      'title': ?title?.trim(),
      'description': ?description?.trim(),
      'teacherIds': ?teacherIds,
      'caps': ?caps?.toMap(),
      'status': ?status,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ---------------- lessons ----------------

  Stream<List<Lesson>> watchLessons(String orgId, String courseId) {
    return _lessons(orgId, courseId)
        .orderBy('order')
        .snapshots()
        .map((s) => s.docs.map(Lesson.fromDoc).toList());
  }

  /// A new lesson id, so a file can be uploaded before the lesson is saved.
  String newLessonId(String orgId, String courseId) => _lessons(orgId, courseId).doc().id;

  /// Creates or replaces a lesson. Fields that do not apply to the type are left out.
  Future<void> saveLesson(
    String orgId,
    String courseId, {
    required String lessonId,
    required bool isNew,
    required String title,
    required num order,
    required String type,
    required String status,
    required bool downloadable,
    String? body,
    String? storagePath,
    String? externalUrl,
    String? meetingUrl,
    DateTime? startsAt,
  }) {
    final data = <String, dynamic>{
      'title': title.trim(),
      'order': order,
      'type': type,
      'status': status,
      'downloadable': downloadable,
      if (type == LessonTypes.text) 'body': body ?? '',
      if (LessonTypes.usesFile(type) && storagePath != null) 'storagePath': storagePath,
      if (type == LessonTypes.link && externalUrl != null) 'externalUrl': externalUrl.trim(),
      if (type == LessonTypes.live && meetingUrl != null) 'meetingUrl': meetingUrl.trim(),
      if (type == LessonTypes.live && startsAt != null) 'startsAt': Timestamp.fromDate(startsAt),
      'updatedAt': FieldValue.serverTimestamp(),
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
    };
    final ref = _lessons(orgId, courseId).doc(lessonId);
    // Replace the whole lesson so fields of an old type do not linger; keep createdAt.
    return isNew ? ref.set(data) : _db.runTransaction((tx) async {
      final old = await tx.get(ref);
      final createdAt = old.data()?['createdAt'];
      tx.set(ref, {...data, 'createdAt': ?createdAt});
    });
  }

  Future<void> setLessonStatus(String orgId, String courseId, String lessonId, String status) =>
      _lessons(orgId, courseId).doc(lessonId).update({'status': status, 'updatedAt': FieldValue.serverTimestamp()});

  /// Saves a new order after drag-and-drop: lesson i gets order i + 1.
  Future<void> reorderLessons(String orgId, String courseId, List<String> lessonIdsInOrder) {
    final batch = _db.batch();
    for (var i = 0; i < lessonIdsInOrder.length; i++) {
      batch.update(_lessons(orgId, courseId).doc(lessonIdsInOrder[i]), {'order': i + 1});
    }
    return batch.commit();
  }

  /// Deletes the lesson and its file (if any). Learner progress records are kept.
  Future<void> deleteLesson(String orgId, String courseId, Lesson lesson) async {
    await _lessons(orgId, courseId).doc(lesson.id).delete();
    final path = lesson.storagePath;
    if (path != null) await deleteFile(path);
  }

  // ---------------- files ----------------

  /// Lets the teacher pick a PDF or video. Returns null if they cancel. (file_picker 13 API)
  Future<PlatformFile?> pickFile(String lessonType) {
    return FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: lessonType == LessonTypes.pdf ? const ['pdf'] : const ['mp4', 'webm', 'mov', 'm4v'],
    );
  }

  static String? contentTypeOf(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    return switch (ext) {
      'pdf' => 'application/pdf',
      'mp4' || 'm4v' => 'video/mp4',
      'webm' => 'video/webm',
      'mov' => 'video/quicktime',
      _ => null,
    };
  }

  /// Checks type and size before uploading, with the same limits as storage.rules.
  /// If the size cannot be read here, the Storage rules still refuse files that are too big.
  static Future<String?> checkFile(PlatformFile file) async {
    final type = contentTypeOf(file.name);
    if (type == null) return 'Only PDF, MP4, WEBM and MOV files can be uploaded.';
    final max = type.startsWith('video/') ? maxVideoBytes : maxOtherBytes;
    final size = file.lengthSync() ?? await file.length();
    if (size != null && size > max) return 'The file is too big (max ${max ~/ (1024 * 1024)} MB).';
    return null;
  }

  /// Starts an upload to orgs/{orgId}/courses/{courseId}/{lessonId}_{time}.{ext}.
  /// Call [checkFile] first. Listen to [UploadTask.snapshotEvents] for progress.
  Future<UploadTask> uploadLessonFile(String orgId, String courseId, String lessonId, PlatformFile file) {
    final ext = file.name.split('.').last.toLowerCase();
    final ref = _storage.ref('orgs/$orgId/courses/$courseId/${lessonId}_${DateTime.now().millisecondsSinceEpoch}.$ext');
    return putPicked(ref, file, SettableMetadata(contentType: contentTypeOf(file.name)));
  }

  /// A link to open a lesson file (teacher preview; Step 5 adds the learner viewer).
  /// Note: Firebase download links keep working for anyone who has the link until the file is
  /// replaced or deleted. Fine for course material; never use them for personal documents.
  Future<String> fileUrl(String storagePath) => _storage.ref(storagePath).getDownloadURL();

  Future<void> deleteFile(String storagePath) async {
    try {
      await _storage.ref(storagePath).delete();
    } on FirebaseException catch (e) {
      if (e.code != 'object-not-found') rethrow; // already gone is fine
    }
  }
}
