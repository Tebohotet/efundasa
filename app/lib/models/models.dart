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
    this.accountType = 'full',
    this.studentNumber,
  });

  final String orgId;
  final String uid;
  final String role;
  final String status;
  final String displayName;
  final bool isMinor;
  final String? grade;

  /// 'full' (normal login), 'anonymous' (joined with a class code, no login), 'managed' (school-made account).
  final String accountType;

  bool get isActive => status == 'active';
  bool get isCodeOnly => accountType == 'anonymous';

  /// A shared school PC/tablet set up with a device code: no login, no personal data.
  bool get isDevice => accountType == 'device';

  /// A school-made account: school code + student number + password.
  bool get isManaged => accountType == 'managed';
  final String? studentNumber;

  /// Devices and class-code sessions have no login to come back to.
  bool get hasNoLogin => isDevice || isCodeOnly;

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
      accountType: _str(d, 'accountType', 'full'),
      studentNumber: d['studentNumber'] as String?,
    );
  }
}

/// joinCodes/{code}: a class code learners type instead of logging in.
class JoinCode {
  JoinCode({
    required this.code,
    required this.courseIds,
    required this.uses,
    required this.maxUses,
    required this.active,
    this.label,
    this.expiresAt,
    this.purpose = 'learner',
  });

  final String code;
  final List<String> courseIds;
  final int uses;
  final int maxUses;
  final bool active;
  final String? label;
  final DateTime? expiresAt;

  /// 'learner' (typed by a learner) or 'device' (sets up a classroom PC/tablet).
  final String purpose;
  bool get isDeviceCode => purpose == 'device';

  String get display => '${code.substring(0, 4)}-${code.substring(4)}';
  bool get isExpired => expiresAt != null && expiresAt!.isBefore(DateTime.now());
  bool get isUsable => active && !isExpired && uses < maxUses;

  factory JoinCode.fromDoc(DocumentSnapshot<Json> doc) {
    final d = doc.data() ?? const {};
    final exp = d['expiresAt'];
    return JoinCode(
      code: doc.id,
      courseIds: (d['courseIds'] as List?)?.whereType<String>().toList() ?? const [],
      uses: (d['uses'] as num?)?.toInt() ?? 0,
      maxUses: (d['maxUses'] as num?)?.toInt() ?? 0,
      active: d['active'] == true,
      label: d['label'] as String?,
      expiresAt: exp is Timestamp ? exp.toDate() : null,
      purpose: _str(d, 'purpose', 'learner'),
    );
  }
}

/// Sign-in methods, exactly as stored in orgs/{orgId}.settings.auth.methods
/// and checked by firebase/functions/src/lib/signin.ts.
class SignInMethods {
  const SignInMethods._();
  static const password = 'password';
  static const google = 'google.com';
  static const microsoft = 'microsoft.com';
  static const facebook = 'facebook.com';
  static const phone = 'phone';
  static const studentNumber = 'studentNumber';
  static const classCode = 'classCode';

  static const all = [password, google, microsoft, facebook, phone, studentNumber, classCode];

  static String label(String m) => switch (m) {
        password => 'Email and password',
        google => 'Google',
        microsoft => 'Microsoft 365 / Teams',
        facebook => 'Facebook',
        phone => 'Phone number (SMS)',
        studentNumber => 'Student number (school-made accounts)',
        classCode => 'Class codes and classroom devices (no login)',
        _ => m,
      };
}

/// orgs/{orgId}
class Org {
  Org({
    required this.id,
    required this.name,
    required this.type,
    this.slug = '',
    this.authMethods = const [],
    this.allowedEmailDomains = const [],
  });

  final String id;
  final String name;
  final String type;

  /// Short school code, e.g. "sunrise". Learners type it with their student number.
  final String slug;

  /// Empty = every method allowed.
  final List<String> authMethods;
  final List<String> allowedEmailDomains;

  bool allows(String method) => authMethods.isEmpty || authMethods.contains(method);

  factory Org.fromDoc(DocumentSnapshot<Json> doc) {
    final d = doc.data() ?? const {};
    final settings = d['settings'] is Map ? Map<String, dynamic>.from(d['settings'] as Map) : const <String, dynamic>{};
    final auth = settings['auth'] is Map ? Map<String, dynamic>.from(settings['auth'] as Map) : const <String, dynamic>{};
    List<String> list(Object? v) => (v as List?)?.whereType<String>().toList() ?? const [];
    return Org(
      id: doc.id,
      name: _str(d, 'name', doc.id),
      type: _str(d, 'type'),
      slug: _str(d, 'slug'),
      authMethods: list(auth['methods']),
      allowedEmailDomains: list(auth['allowedEmailDomains']),
    );
  }
}

/// invites/{code}: someone an admin added before they signed in.
class Invite {
  Invite({
    required this.code,
    required this.role,
    required this.displayName,
    required this.status,
    this.email,
    this.phone,
    this.expiresAt,
  });

  final String code;
  final String role;
  final String displayName;
  final String status;
  final String? email;
  final String? phone;
  final DateTime? expiresAt;

  String get display => '${code.substring(0, 4)}-${code.substring(4)}';
  bool get isExpired => expiresAt != null && expiresAt!.isBefore(DateTime.now());
  bool get isPending => status == 'pending' && !isExpired;

  factory Invite.fromDoc(DocumentSnapshot<Json> doc) {
    final d = doc.data() ?? const {};
    final exp = d['expiresAt'];
    return Invite(
      code: doc.id,
      role: _str(d, 'role'),
      displayName: _str(d, 'displayName'),
      status: _str(d, 'status'),
      email: d['email'] as String?,
      phone: d['phone'] as String?,
      expiresAt: exp is Timestamp ? exp.toDate() : null,
    );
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
    this.consentGiven = false,
  });

  final String parentUid;
  final String learnerUid;
  final String learnerDisplayName;
  final String relationship;
  final bool consentGiven;

  factory GuardianLink.fromDoc(DocumentSnapshot<Json> doc) {
    final d = doc.data() ?? const {};
    return GuardianLink(
      parentUid: _str(d, 'parentUid'),
      learnerUid: _str(d, 'learnerUid'),
      learnerDisplayName: _str(d, 'learnerDisplayName', '(child)'),
      relationship: _str(d, 'relationship'),
      consentGiven: d['consentGiven'] == true,
    );
  }
}
