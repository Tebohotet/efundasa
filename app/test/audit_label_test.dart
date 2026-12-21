import 'package:efundasa/features/admin/audit_log_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('audit actions read as plain words', () {
    expect(AuditLogScreen.label('joinCode.create'), 'Join code: create');
    expect(AuditLogScreen.label('member.setEnrollments'), 'Member: set enrollments');
    expect(AuditLogScreen.label('org'), 'Org');
  });
}
