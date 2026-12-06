import 'package:efundasa/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('role labels', () {
    expect(Roles.label(Roles.teacher), 'Teacher');
    expect(Roles.label('something-else'), 'something-else');
  });

  test('only owner and admin count as admin', () {
    expect(Roles.isAdmin(Roles.owner), isTrue);
    expect(Roles.isAdmin(Roles.admin), isTrue);
    expect(Roles.isAdmin(Roles.teacher), isFalse);
    expect(Roles.isAdmin(Roles.parent), isFalse);
  });
}
