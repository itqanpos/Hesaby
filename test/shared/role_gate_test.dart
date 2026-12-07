import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/domain/entities/member_permission.dart';
import 'package:hesabi/shared/widgets/role_gate.dart';

CompanyMember _member({
  required String role,
  bool isActive = true,
  List<String> denied = const <String>[],
}) {
  return CompanyMember(
    id: 'm1',
    companyId: 'c1',
    userId: 'u1',
    role: role,
    isActive: isActive,
    deniedPermissions: denied,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

void main() {
  group('team page access', () {
    test('the owner passes', () {
      expect(RoleGate.allows(_member(role: MemberRole.owner), teamPageRoles), isTrue);
    });

    test('admin and manager pass', () {
      expect(RoleGate.allows(_member(role: MemberRole.admin), teamPageRoles), isTrue);
      expect(RoleGate.allows(_member(role: MemberRole.manager), teamPageRoles), isTrue);
    });

    test('cashier and inventory clerk are blocked', () {
      expect(RoleGate.allows(_member(role: MemberRole.cashier), teamPageRoles), isFalse);
      expect(
        RoleGate.allows(_member(role: MemberRole.inventoryClerk), teamPageRoles),
        isFalse,
      );
    });

    test('an inactive admin is blocked', () {
      expect(
        RoleGate.allows(_member(role: MemberRole.admin, isActive: false), teamPageRoles),
        isFalse,
      );
    });

    test('the owner still passes with the team permissions revoked', () {
      expect(
        RoleGate.allows(
          _member(
            role: MemberRole.owner,
            denied: <String>[
              MemberPermission.employeesView,
              MemberPermission.employeesManage,
            ],
          ),
          teamPageRoles,
        ),
        isTrue,
      );
    });

    test('a member that has not loaded yet is let through', () {
      expect(RoleGate.allows(null, teamPageRoles), isTrue);
    });
  });
}
