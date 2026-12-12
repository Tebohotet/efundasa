import 'package:cloud_functions/cloud_functions.dart';

import '../config/env.dart';

/// Thrown with a message that is safe to show to the person.
class ApiException implements Exception {
  ApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

class CreatedJoinCode {
  CreatedJoinCode({
    required this.code,
    required this.display,
    required this.expiresAt,
    required this.maxUses,
    required this.purpose,
  });
  final String code;
  final String purpose;
  final String display;
  final DateTime expiresAt;
  final int maxUses;
}

class JoinResult {
  JoinResult({required this.orgId, required this.courseIds, required this.newMember, required this.purpose});
  final String orgId;
  final String purpose;
  final List<String> courseIds;
  final bool newMember;
}

/// Calls to our Cloud Functions (firebase/functions). One method per function.
class FunctionsApi {
  FunctionsApi([FirebaseFunctions? functions])
      : _fn = functions ?? FirebaseFunctions.instanceFor(region: Env.functionsRegion);

  final FirebaseFunctions _fn;

  Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
    try {
      final result = await _fn.httpsCallable(name).call<Object?>(data);
      final value = result.data;
      return value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      // Our functions return friendly messages for expected problems.
      final friendly = switch (e.code) {
        'unavailable' || 'deadline-exceeded' => 'No connection to eFundaSA. Check your internet and try again.',
        'internal' => 'Something went wrong on our side. Please try again.',
        _ => e.message ?? 'Something went wrong.',
      };
      throw ApiException(friendly);
    }
  }

  Future<CreatedJoinCode> createJoinCode({
    required String orgId,
    required List<String> courseIds,
    String? label,
    String? grade,
    int expiresInDays = 30,
    int maxUses = 100,
    String purpose = 'learner',
  }) async {
    final r = await _call('createJoinCode', {
      'orgId': orgId,
      'courseIds': courseIds,
      if (label != null && label.isNotEmpty) 'label': label,
      if (grade != null && grade.isNotEmpty) 'grade': grade,
      'expiresInDays': expiresInDays,
      'maxUses': maxUses,
      'purpose': purpose,
    });
    return CreatedJoinCode(
      code: r['code'] as String,
      display: r['display'] as String,
      expiresAt: DateTime.parse(r['expiresAt'] as String),
      maxUses: (r['maxUses'] as num).toInt(),
      purpose: (r['purpose'] as String?) ?? purpose,
    );
  }

  Future<void> revokeJoinCode(String code) => _call('revokeJoinCode', {'code': code});

  Future<JoinResult> joinWithCode({required String code, String? displayName}) async {
    final r = await _call('joinWithCode', {
      'code': code,
      if (displayName != null && displayName.trim().isNotEmpty) 'displayName': displayName.trim(),
    });
    return JoinResult(
      orgId: r['orgId'] as String,
      courseIds: (r['courseIds'] as List?)?.whereType<String>().toList() ?? const [],
      newMember: r['newMember'] == true,
      purpose: (r['purpose'] as String?) ?? 'learner',
    );
  }

  // ---------- invites ----------

  Future<CreatedInvite> createInvite({
    required String orgId,
    required String role,
    required String displayName,
    String? email,
    String? phone,
    String? grade,
    bool isMinor = false,
    String? guardianOfLearnerUid,
    String relationship = 'guardian',
    bool consentGiven = false,
  }) async {
    final r = await _call('createInvite', {
      'orgId': orgId,
      'role': role,
      'displayName': displayName.trim(),
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
      if (grade != null && grade.trim().isNotEmpty) 'grade': grade.trim(),
      'isMinor': isMinor,
      if (guardianOfLearnerUid != null)
        'guardianOf': {'learnerUid': guardianOfLearnerUid, 'relationship': relationship, 'consentGiven': consentGiven},
    });
    return CreatedInvite(
      code: r['code'] as String,
      display: r['display'] as String,
      expiresAt: DateTime.parse(r['expiresAt'] as String),
    );
  }

  Future<void> revokeInvite(String code) => _call('revokeInvite', {'code': code});

  /// Returns the organisation joined.
  Future<String> acceptInvite(String code) async {
    final r = await _call('acceptInvite', {'code': code});
    return r['orgId'] as String;
  }

  /// Joins every pending invite sent to this person's verified email or phone. Returns how many.
  Future<int> acceptMyInvites() async {
    final r = await _call('acceptMyInvites', {});
    return (r['joined'] as List?)?.length ?? 0;
  }

  // ---------- student-number accounts ----------

  Future<ManagedCredentials> createManagedLearner({
    required String orgId,
    required String studentNumber,
    required String displayName,
    String? grade,
    List<String> courseIds = const [],
  }) async {
    final r = await _call('createManagedLearner', {
      'orgId': orgId,
      'studentNumber': studentNumber.trim(),
      'displayName': displayName.trim(),
      if (grade != null && grade.trim().isNotEmpty) 'grade': grade.trim(),
      'courseIds': courseIds,
    });
    return ManagedCredentials.fromMap(r);
  }

  Future<ManagedCredentials> resetManagedPassword({required String orgId, required String learnerUid}) async {
    final r = await _call('resetManagedPassword', {'orgId': orgId, 'learnerUid': learnerUid});
    return ManagedCredentials.fromMap(r);
  }

  // ---------- members ----------

  /// Removes someone from the organisation. Leave [uid] out to remove yourself (devices and code sessions only).
  Future<void> removeMember({required String orgId, String? uid}) =>
      _call('removeMember', {'orgId': orgId, 'uid': ?uid});

  /// Edit a person: name, grade (empty string clears it), or status ('active' / 'suspended').
  Future<void> updateMember({
    required String orgId,
    required String uid,
    String? displayName,
    String? grade,
    String? status,
  }) =>
      _call('updateMember', {
        'orgId': orgId,
        'uid': uid,
        'displayName': ?displayName,
        'grade': ?grade,
        'status': ?status,
      });

  // ---------- enrolments and parents (Step 3c) ----------

  /// Adds and/or removes learners on one course (admins, or teachers of the course).
  Future<void> setEnrollments({
    required String orgId,
    required String courseId,
    List<String> add = const [],
    List<String> remove = const [],
  }) =>
      _call('setEnrollments', {'orgId': orgId, 'courseId': courseId, 'add': add, 'remove': remove});

  Future<void> linkGuardian({
    required String orgId,
    required String parentUid,
    required String learnerUid,
    required String relationship,
    required bool consentGiven,
  }) =>
      _call('linkGuardian', {
        'orgId': orgId,
        'parentUid': parentUid,
        'learnerUid': learnerUid,
        'relationship': relationship,
        'consentGiven': consentGiven,
      });

  Future<void> unlinkGuardian({required String orgId, required String parentUid, required String learnerUid}) =>
      _call('unlinkGuardian', {'orgId': orgId, 'parentUid': parentUid, 'learnerUid': learnerUid});
}

class CreatedInvite {
  CreatedInvite({required this.code, required this.display, required this.expiresAt});
  final String code;
  final String display;
  final DateTime expiresAt;
}

/// Shown to the admin once. eFundaSA does not store the password.
class ManagedCredentials {
  ManagedCredentials({required this.schoolCode, required this.studentNumber, required this.temporaryPassword});
  factory ManagedCredentials.fromMap(Map<String, dynamic> r) => ManagedCredentials(
        schoolCode: (r['schoolCode'] as String?) ?? '',
        studentNumber: (r['studentNumber'] as String?) ?? '',
        temporaryPassword: r['temporaryPassword'] as String,
      );
  final String schoolCode;
  final String studentNumber;
  final String temporaryPassword;

  String get message => 'eFundaSA sign-in\nSchool code: $schoolCode\nStudent number: $studentNumber\n'
      'Temporary password: $temporaryPassword';
}
