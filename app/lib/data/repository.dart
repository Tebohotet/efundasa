import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/models.dart';

/// All Firestore reads the app does in Step 2. Every query here has a matching
/// test in firebase/tests/firestore.rules.test.js ("app queries").
class Repository {
  Repository([FirebaseFirestore? db]) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Json> _org(String orgId, String sub) =>
      _db.collection('orgs').doc(orgId).collection(sub);

  /// Every organisation this person belongs to.
  Stream<List<Membership>> watchMyMemberships(String uid) {
    return _db
        .collectionGroup('members')
        .where('uid', isEqualTo: uid)
        .snapshots()
        // Chats keep their own members/{uid} entries (efunda_chat); only orgs/{orgId}/members are schools.
        .map((s) => s.docs.where((d) => d.reference.parent.parent?.parent.id == 'orgs').map(Membership.fromDoc).toList());
  }

  Future<Org?> getOrg(String orgId) async {
    final doc = await _db.collection('orgs').doc(orgId).get();
    return doc.exists ? Org.fromDoc(doc) : null;
  }

  /// Returns null when the course does not exist or this person may not see it
  /// (for example a course that went back to draft).
  Future<Course?> getCourse(String orgId, String courseId) async {
    try {
      final doc = await _org(orgId, 'courses').doc(courseId).get();
      return doc.exists ? Course.fromDoc(doc) : null;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return null;
      rethrow;
    }
  }

  /// Courses a teacher is assigned to.
  Stream<List<Course>> watchTeacherCourses(String orgId, String teacherUid) {
    return _org(orgId, 'courses')
        .where('teacherIds', arrayContains: teacherUid)
        .snapshots()
        .map((s) => s.docs.map(Course.fromDoc).toList()..sort((a, b) => a.title.compareTo(b.title)));
  }

  /// All courses in the organisation (admins).
  Stream<List<Course>> watchAllCourses(String orgId) {
    return _org(orgId, 'courses')
        .snapshots()
        .map((s) => s.docs.map(Course.fromDoc).toList()..sort((a, b) => a.title.compareTo(b.title)));
  }

  /// Enrolments of one learner (the learner themself, staff, or a linked parent).
  Stream<List<Enrollment>> watchEnrollments(String orgId, String learnerUid) {
    return _org(orgId, 'enrollments')
        .where('learnerUid', isEqualTo: learnerUid)
        .snapshots()
        .map((s) => s.docs.map(Enrollment.fromDoc).toList());
  }

  /// Progress records of one learner.
  Stream<List<Progress>> watchProgress(String orgId, String learnerUid) {
    return _org(orgId, 'progress')
        .where('learnerUid', isEqualTo: learnerUid)
        .snapshots()
        .map((s) => s.docs.map(Progress.fromDoc).toList());
  }

  /// Everyone in the organisation (admins and teachers).
  Stream<List<Membership>> watchMembers(String orgId) {
    return _org(orgId, 'members')
        .snapshots()
        .map((s) => s.docs.map(Membership.fromDoc).toList()
          ..sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase())));
  }

  /// Children linked to this parent by the school.
  Stream<List<GuardianLink>> watchMyChildren(String orgId, String parentUid) {
    return _org(orgId, 'guardianLinks')
        .where('parentUid', isEqualTo: parentUid)
        .snapshots()
        .map((s) => s.docs.map(GuardianLink.fromDoc).toList());
  }

  /// Class codes for one course (staff only). Newest first is not guaranteed; sorted in the app.
  Stream<List<JoinCode>> watchJoinCodes(String orgId, String courseId) {
    return _db
        .collection('joinCodes')
        .where('orgId', isEqualTo: orgId)
        .where('courseIds', arrayContains: courseId)
        .snapshots()
        .map((s) => s.docs.map(JoinCode.fromDoc).toList()
          ..sort((a, b) => (b.expiresAt ?? DateTime(0)).compareTo(a.expiresAt ?? DateTime(0))));
  }

  Stream<Org?> watchOrg(String orgId) =>
      _db.collection('orgs').doc(orgId).snapshots().map((d) => d.exists ? Org.fromDoc(d) : null);

  /// Pending invites of the organisation (owners and admins).
  Stream<List<Invite>> watchPendingInvites(String orgId) {
    return _db
        .collection('invites')
        .where('orgId', isEqualTo: orgId)
        .snapshots()
        .map((s) => s.docs.map(Invite.fromDoc).where((i) => i.isPending).toList()
          ..sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase())));
  }

  /// Saves which sign-in methods the organisation accepts (owners and admins; checked by the rules).
  Future<void> saveSignInSettings(String orgId, {required List<String> methods, required List<String> domains}) {
    return _db.collection('orgs').doc(orgId).update({
      'settings.auth': {'methods': methods, 'allowedEmailDomains': domains},
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Learners enrolled in one course (staff).
  Stream<List<Enrollment>> watchCourseEnrollments(String orgId, String courseId) {
    return _org(orgId, 'enrollments')
        .where('courseId', isEqualTo: courseId)
        .snapshots()
        .map((s) => s.docs.map(Enrollment.fromDoc).toList());
  }

  /// Parent links of one learner (admins).
  Stream<List<GuardianLink>> watchLinksOfLearner(String orgId, String learnerUid) {
    return _org(orgId, 'guardianLinks')
        .where('learnerUid', isEqualTo: learnerUid)
        .snapshots()
        .map((s) => s.docs.map(GuardianLink.fromDoc).toList());
  }
}
