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

/// CAPS tags on a course. All optional; schools fill in what they use.
class Caps {
  const Caps({this.phase, this.grade, this.subject, this.term, this.topic});

  final String? phase;
  final String? grade;
  final String? subject;
  final String? term;
  final String? topic;

  bool get isEmpty => [phase, grade, subject, term, topic].every((v) => v == null || v.isEmpty);

  /// Short line for lists, e.g. "Grade 12 · Mathematics · Term 1".
  String get summary => [
        if (grade != null && grade!.isNotEmpty) 'Grade $grade',
        if (subject != null && subject!.isNotEmpty) subject!,
        if (term != null && term!.isNotEmpty) 'Term $term',
        if (topic != null && topic!.isNotEmpty) topic!,
      ].join(' · ');

  Json toMap() => {
        if (phase != null && phase!.isNotEmpty) 'phase': phase,
        if (grade != null && grade!.isNotEmpty) 'grade': grade,
        if (subject != null && subject!.isNotEmpty) 'subject': subject,
        if (term != null && term!.isNotEmpty) 'term': term,
        if (topic != null && topic!.isNotEmpty) 'topic': topic,
      };

  factory Caps.fromMap(Object? v) {
    final m = v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};
    String? s(String k) => m[k] is String ? m[k] as String : null;
    return Caps(phase: s('phase'), grade: s('grade'), subject: s('subject'), term: s('term'), topic: s('topic'));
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
    this.createdBy = '',
    this.caps = const Caps(),
    this.outline = const [],
    this.lessonCount,
  });

  final String id;
  final String title;
  final String description;

  /// 'draft' | 'published' | 'archived'
  final String status;
  final List<String> teacherIds;
  final String createdBy;
  final Caps caps;

  /// Published lessons (id, title, type), kept up to date by a Cloud Function. Parents use it
  /// because they may not open lessons.
  final List<OutlineItem> outline;

  /// Number of published lessons; null until the server has filled it in.
  final int? lessonCount;

  String? get capsGrade => caps.grade;
  String? get capsSubject => caps.subject;

  bool get isPublished => status == 'published';
  bool get isArchived => status == 'archived';

  factory Course.fromDoc(DocumentSnapshot<Json> doc) {
    final d = doc.data() ?? const {};
    return Course(
      id: doc.id,
      title: _str(d, 'title', '(untitled)'),
      description: _str(d, 'description'),
      status: _str(d, 'status', 'draft'),
      teacherIds: (d['teacherIds'] as List?)?.whereType<String>().toList() ?? const [],
      createdBy: _str(d, 'createdBy'),
      caps: Caps.fromMap(d['caps']),
      outline: (d['outline'] as List?)
              ?.whereType<Map>()
              .map((m) => OutlineItem(
                    id: '${m['id'] ?? ''}',
                    title: '${m['title'] ?? ''}',
                    type: '${m['type'] ?? 'text'}',
                  ))
              .toList() ??
          const [],
      lessonCount: d['lessonCount'] is int ? d['lessonCount'] as int : null,
    );
  }
}

/// One published lesson in a course outline.
class OutlineItem {
  const OutlineItem({required this.id, required this.title, required this.type});
  final String id;
  final String title;
  final String type;
}

/// Lesson types, exactly as stored and checked by firestore.rules.
class LessonTypes {
  const LessonTypes._();
  static const text = 'text';
  static const pdf = 'pdf';
  static const video = 'video';
  static const link = 'link';
  static const live = 'live';

  static const all = [text, pdf, video, link, live];

  static String label(String t) => switch (t) {
        text => 'Text',
        pdf => 'PDF document',
        video => 'Video file',
        link => 'Link (YouTube, website)',
        live => 'Live class (Meet / Zoom / Teams)',
        _ => t,
      };

  /// Types whose content is a file in Cloud Storage.
  static bool usesFile(String t) => t == pdf || t == video;
}

/// orgs/{orgId}/courses/{courseId}/lessons/{lessonId}
class Lesson {
  Lesson({
    required this.id,
    required this.title,
    required this.order,
    required this.type,
    required this.status,
    this.body,
    this.storagePath,
    this.externalUrl,
    this.meetingUrl,
    this.startsAt,
    this.downloadable = true,
  });

  final String id;
  final String title;
  final num order;
  final String type;

  /// 'draft' | 'published'
  final String status;
  final String? body;
  final String? storagePath;
  final String? externalUrl;
  final String? meetingUrl;
  final DateTime? startsAt;
  final bool downloadable;

  bool get isPublished => status == 'published';

  factory Lesson.fromDoc(DocumentSnapshot<Json> doc) {
    final d = doc.data() ?? const {};
    final starts = d['startsAt'];
    return Lesson(
      id: doc.id,
      title: _str(d, 'title', '(untitled)'),
      order: d['order'] is num ? d['order'] as num : 0,
      type: _str(d, 'type', LessonTypes.text),
      status: _str(d, 'status', 'draft'),
      body: d['body'] as String?,
      storagePath: d['storagePath'] as String?,
      externalUrl: d['externalUrl'] as String?,
      meetingUrl: d['meetingUrl'] as String?,
      startsAt: starts is Timestamp ? starts.toDate() : null,
      downloadable: d['downloadable'] == true,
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
  Progress({
    required this.courseId,
    required this.lessonId,
    required this.completed,
    this.learnerUid = '',
    this.completedAt,
    this.updatedAt,
  });

  final String learnerUid;
  final String courseId;
  final String lessonId;
  final bool completed;
  final DateTime? completedAt;
  final DateTime? updatedAt;

  factory Progress.fromDoc(DocumentSnapshot<Json> doc) {
    final d = doc.data() ?? const {};
    return Progress(
      courseId: _str(d, 'courseId'),
      lessonId: _str(d, 'lessonId'),
      completed: d['completed'] == true,
      learnerUid: _str(d, 'learnerUid'),
      completedAt: d['completedAt'] is Timestamp ? (d['completedAt'] as Timestamp).toDate() : null,
      updatedAt: d['updatedAt'] is Timestamp ? (d['updatedAt'] as Timestamp).toDate() : null,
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

/// orgs/{orgId}/auditLog/{id}: who did what, written only by the server.
class AuditEntry {
  AuditEntry({required this.id, required this.action, required this.actorUid, this.targetUid, this.details = const {}, this.at});

  final String id;
  final String action;
  final String actorUid;
  final String? targetUid;
  final Json details;
  final DateTime? at;

  factory AuditEntry.fromDoc(DocumentSnapshot<Json> doc) {
    final d = doc.data() ?? const {};
    return AuditEntry(
      id: doc.id,
      action: _str(d, 'action', '?'),
      actorUid: _str(d, 'actorUid', '?'),
      targetUid: d['targetUid'] is String ? d['targetUid'] as String : null,
      details: d['details'] is Map ? Map<String, dynamic>.from(d['details'] as Map) : const {},
      at: (d['at'] as Timestamp?)?.toDate(),
    );
  }
}
