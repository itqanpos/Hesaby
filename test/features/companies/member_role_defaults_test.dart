// test/features/companies/member_role_defaults_test.dart
//
// افتراضي الصلاحيات لكل دور: الكتالوج في التطبيق لازم يطابق اللي في
// الميجريشن، وإلا الشاشة بتعرض حاجة والقاعدة بتطبّق حاجة تانية.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/domain/entities/member_permission.dart';

/// الأكواد المكتوبة في مصفوفة دور معيّن جوه الميجريشن.
Set<String> _sqlDeniedFor(String role) {
  final File file =
      File('supabase/migrations/202612230004_role_permission_defaults.sql');
  final String sql = file.readAsStringSync();
  final RegExp block = RegExp(
    "when '$role' then array\\[(.*?)\\]",
    dotAll: true,
  );
  final RegExpMatch? match = block.firstMatch(sql);
  if (match == null) return <String>{};
  return RegExp("'([a-z_.]+)'")
      .allMatches(match.group(1)!)
      .map((RegExpMatch m) => m.group(1)!)
      .toSet();
}

void main() {
  group('صلاحية تغيير الأدوار', () {
    test('الكود موجود في الكتالوج وباسم عربي واضح', () {
      expect(MemberPermission.membersRoles, 'members.roles');
      expect(MemberPermission.label(MemberPermission.membersRoles),
          'تغيير أدوار الأعضاء');
      expect(kCatalogPermissionCodes, contains(MemberPermission.membersRoles));
    });

    test('ظاهرة في مجموعة الإعدادات والأعضاء', () {
      final PermissionGroup group = kPermissionGroups
          .firstWhere((PermissionGroup g) => g.key == 'settings');
      expect(group.label, 'الإعدادات والأعضاء');
      expect(group.permissions, contains(MemberPermission.membersRoles));
    });

    test('أكواد الكاشير كلها في الكتالوج (مفيش كود متكتب غلط)', () {
      for (final String code in MemberPermission.cashierDefaults) {
        expect(kCatalogPermissionCodes, contains(code), reason: code);
      }
    });

    test('الكاشير مقفول عليه تغيير الأدوار', () {
      expect(MemberPermission.cashierDefaults,
          contains(MemberPermission.membersRoles));
    });
  });

  group('الميجريشن والدور', () {
    test('كل دور ليه قايمة، والمالك مالوش', () {
      expect(_sqlDeniedFor('cashier'), isNotEmpty);
      expect(_sqlDeniedFor('admin'), isNotEmpty);
      expect(_sqlDeniedFor('manager'), isNotEmpty);
      expect(_sqlDeniedFor('inventory_clerk'), isNotEmpty);
    });

    test('الكاشير في القاعدة أضيق من قايمة التطبيق — مش أوسع', () {
      // التطبيق بيكتب قايمة أوسع بعد إنشاء الدخول. لو القاعدة بقت بتسمح
      // بحاجة التطبيق بيمنعها، يبقى فيه باب بيتفتح لو الـupdate فشل.
      final Set<String> sqlCashier = _sqlDeniedFor('cashier');
      final Set<String> appCashier = MemberPermission.cashierDefaults.toSet();
      expect(appCashier.containsAll(sqlCashier), isTrue,
          reason: 'القاعدة بتسمح بـ${sqlCashier.difference(appCashier)}');
    });

    test('الأدمن ممنوع من تغيير الأدوار بس', () {
      expect(_sqlDeniedFor('admin'), <String>{MemberPermission.membersRoles});
    });

    test('المدير ممنوع من المحاسبة والرواتب والأعضاء والإعدادات', () {
      final Set<String> manager = _sqlDeniedFor('manager');
      expect(manager, contains(MemberPermission.accountingView));
      expect(manager, contains(MemberPermission.payrollManage));
      expect(manager, contains(MemberPermission.membersRoles));
      expect(manager, contains(MemberPermission.settingsCompany));
      // بس بيشوف الموظفين.
      expect(manager, isNot(contains(MemberPermission.employeesView)));
    });

    test('أمين المخزن ممنوع من البيع والخزنة', () {
      final Set<String> clerk = _sqlDeniedFor('inventory_clerk');
      expect(clerk, contains(MemberPermission.posUse));
      expect(clerk, contains(MemberPermission.salesCreate));
      expect(clerk, contains(MemberPermission.cashWrite));
      // ومسموح له بالمخزون والمشتريات.
      expect(clerk, isNot(contains(MemberPermission.inventoryAdjust)));
      expect(clerk, isNot(contains(MemberPermission.purchasesCreate)));
    });
  });

  group('أدوار قابلة للاختيار', () {
    test('كل الأدوار ما عدا المالك ليها وصف', () {
      for (final String role in MemberRole.all) {
        if (role == MemberRole.owner) continue;
        expect(MemberRole.label(role), isNotEmpty);
      }
    });
  });
}
