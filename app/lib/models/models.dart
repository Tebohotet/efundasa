import 'package:cloud_firestore/cloud_firestore.dart';

typedef Json = Map<String, dynamic>;

/// Role names, exactly as stored in Firestore and checked by the security rules.
class Roles {
  const Roles._();
  static const owner = 'owner';
  static const admin = 'admin';
  static const teacher = 'teacher';
  static const learner = 'learner';
  static const parent = 'parent';

  static bool isAdmin(String role) => role == owner || role == admin;

  static String label(String role) => switch (role) {
        owner => 'Owner',
        admin => 'Admin',
        teacher => 'Teacher',
        learner => 'Learner',
        parent => 'Parent',
        _ => role,
      };
}

String _str(Json d, String key, [String fallback = '']) {
  final v = d[key];
  return v is String ? v : fallback;
}

/// A person's role in one organisation: orgs/{orgId}/members/{uid}.
class Membership {
  Membership({
    required this.orgId,
    required this.uid,
    required this.role,
    required this.status,
    required this.displayName,
    required this.isMinor,
    this.grade,
  });

  final String orgId;
  final String uid;
  final String role;
  final String status;
  final String displayName;
  final bool isMinor;
  final String? grade;

  bool get isActive => status == 'active';

  factory Membership.fromDoc(DocumentSnapshot<Json> doc) {
    final d = doc.data() ?? const {};
    return Membership(
      // members/{uid} lives under orgs/{orgId}
      orgId: doc.reference.parent.parent!.id,
      uid: _str(d, 'uid', doc.id),
      role: _str(d, 'role'),
      status: _str(d, 'status'),
      displayName: _str(d, 'displayName', '(no name)'),
      isMinor: d['isMinor'] == true,
      grade: d['grade'] as String?,
    );
  }
}

/// orgs/{orgId}
class Org {
  Org({required this.id, required this.name, required this.type});

  final String id;
  final String name;
  final String type;

  factory Org.fromDoc(DocumentSnapshot<Json> doc) {
    final d = doc.data() ?? const {};
    return Org(id: doc.id, name: _str(d, 'name', doc.id), type: _str(d, 'type'));
  }
}

/// orgs/{orgId}/courses/{courseId}
class Course {
  Course({
    required this.id,
    required this.title,
    required this.description,
    required this.status,
    required this.teacherIds,
    this.capsGrade,
    this.capsSubject,
  });

  final String id;
  final String title;
  final String description;
  final String status;
  final List<String> teacherIds;
  final String? capsGrade;
  final String? capsSubject;

  bool get isPublished => status == 'published';

  factory Course.fromDoc(DocumentSnapshot<Json> doc) {
    final d = doc.data() ?? const {};
    final caps = d['caps'] is Map ? Map<String, dynamic>.from(d['caps'] as Map) : const <String, dynamic>{};
    return Course(
      id: doc.id,
      title: _str(d, 'title', '(untitled)'),
      description: _str(d, 'description'),
      status: _str(d, 'status', 'draft'),
      teacherIds: (d['teacherIds'] as List?)?.whereType<String>().toList() ?? const [],
      capsGrade: caps['grade'] as String?,
      capsSubject: caps['subject'] as String?,
    );
  }
}

/// orgs/{orgId}/enrollments/{courseId}_{learnerUid}
class Enrollment {
  Enrollment({required this.courseId, required this.learnerUid});

  final String courseId;
  final String learnerUid;

  factory Enrollment.fromDoc(DocumentSnapshot<Json> doc) {
    final d = doc.data() ?? const {};
    return Enrollment(courseId: _str(d, 'courseId'), learnerUid: _str(d, 'learnerUid'));
  }
}

/// orgs/{orgId}/progress/{learnerUid}_{lessonId}
class Progress {
  Progress({required this.courseId, required this.lessonId, required this.completed});

  final String courseId;
  final String lessonId;
  final bool completed;

  factory Progress.fromDoc(DocumentSnapshot<Json> doc) {
    final d = doc.data() ?? const {};
    return Progress(
      courseId: _str(d, 'courseId'),
      lessonId: _str(d, 'lessonId'),
      completed: d['completed'] == true,
    );
  }
}

/// orgs/{orgId}/guardianLinks/{parentUid}_{learnerUid}
class GuardianLink {
  GuardianLink({
    required this.parentUid,
    required this.learnerUid,
    required this.learnerDisplayName,
    required this.relationship,
  });

  final String parentUid;
  final String learnerUid;
  final String learnerDisplayName;
  final String relationship;

  factory GuardianLink.fromDoc(DocumentSnapshot<Json> doc) {
    final d = doc.data() ?? const {};
    return GuardianLink(
      parentUid: _str(d, 'parentUid'),
      learnerUid: _str(d, 'learnerUid'),
      learnerDisplayName: _str(d, 'learnerDisplayName', '(child)'),
      relationship: _str(d, 'relationship'),
    );
  }
}
