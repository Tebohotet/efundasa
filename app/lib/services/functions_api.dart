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
}
