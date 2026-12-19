// مصدر واحد للحقيقة: نفس الصلاحية بتحجب المسار في الراوتر وبتخفي البند من
// السايد بار، فالتست بيتأكد من الخريطة نفسها ومن سلوك الكاشير الافتراضي.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/domain/entities/member_permission.dart';
import 'package:hesabi/shared/permissions/route_access.dart';

CompanyMember member({
  String role = MemberRole.cashier,
  List<String> denied = const <String>[],
  bool isActive = true,
}) {
  final DateTime now = DateTime(2026, 12, 19);
  return CompanyMember(
    id: 'm-1',
    companyId: 'c-1',
    userId: 'u-1',
    role: role,
    isActive: isActive,
    deniedPermissions: denied,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('routePermissionsFor', () {
    test('يعرف صلاحية كل مسار في القايمة', () {
      expect(routePermissionsFor('/pos'), <String>[MemberPermission.posUse]);
      expect(
        routePermissionsFor('/purchases/new'),
        <String>[MemberPermission.purchasesView],
      );
      expect(routePermissionsFor('/reports'), isNotNull);
    });

    test('المسار غير المعروف مفتوح', () {
      expect(routePermissionsFor('/'), isNull);
      expect(routePermissionsFor('/notifications'), isNull);
    });

    test('/settings بيتفتح بأي واحدة من صلاحياته', () {
      expect(
        routePermissionsFor('/settings'),
        containsAll(<String>[
          MemberPermission.settingsCompany,
          MemberPermission.settingsPrinter,
          MemberPermission.membersView,
        ]),
      );
    });

    test('أطول بادئة هي اللي تفوز', () {
      // /custody/requests مسار أخص من /custody وله نفس الصلاحية، وأي مسار
      // أخص يتضاف بعدين بيرث صلاحية الأب من غير ترتيب في الجدول.
      expect(
        routePermissionsFor('/custody/requests'),
        <String>[MemberPermission.inventoryView],
      );
    });
  });

  group('memberCanOpenPath', () {
    test('المالك بيفتح كل حاجة مهما كانت المسحوبات', () {
      final CompanyMember owner = member(
        role: MemberRole.owner,
        denied: MemberPermission.all,
      );
      expect(memberCanOpenPath(owner, '/settings'), isTrue);
      expect(memberCanOpenPath(owner, '/purchases'), isTrue);
    });

    test('عضو لسه بيتحمّل بيمرّ (مفيش وميض منع)', () {
      expect(memberCanOpenPath(null, '/settings'), isTrue);
    });

    test('عضو موقوف مبيعديش', () {
      expect(
        memberCanOpenPath(member(denied: const <String>[], isActive: false), '/pos'),
        isFalse,
      );
    });

    test('كاشير بالافتراضي بيفتح شغله اليومي بس', () {
      final CompanyMember cashier =
          member(denied: MemberPermission.cashierDefaults);

      // شغله اليومي
      for (final String path in <String>[
        '/pos',
        '/sales',
        '/sales/sale-1',
        '/returns',
        '/cash',
      ]) {
        expect(memberCanOpenPath(cashier, path), isTrue, reason: path);
      }

      // اللي مالوش لازمة عنده
      for (final String path in <String>[
        '/products',
        '/inventory',
        '/purchases',
        '/purchases/new',
        '/suppliers',
        '/customers',
        '/custody',
        '/employees',
        '/advances',
        '/salaries',
        '/expenses',
        '/targets',
        '/accounting',
        '/reports',
        '/settings',
      ]) {
        expect(memberCanOpenPath(cashier, path), isFalse, reason: path);
      }
    });

    test('الكاشير بيلغي فاتورته (قرار 2026-12-14) بس مبيعدّلش بنودها', () {
      final CompanyMember cashier =
          member(denied: MemberPermission.cashierDefaults);
      expect(cashier.hasPermission(MemberPermission.salesCancel), isTrue);
      expect(cashier.hasPermission(MemberPermission.salesEdit), isFalse);
      expect(cashier.hasPermission(MemberPermission.salesDelete), isFalse);
      expect(cashier.hasPermission(MemberPermission.salesCreate), isTrue);
      expect(cashier.hasPermission(MemberPermission.returnsCreate), isTrue);
      expect(cashier.hasPermission(MemberPermission.shiftsWrite), isTrue);
    });

    test('صلاحية واحدة كافية: طابعة بس تفتح /settings', () {
      final CompanyMember printerOnly = member(
        denied: <String>[
          for (final String code in MemberPermission.all)
            if (code != MemberPermission.settingsPrinter) code,
        ],
      );
      expect(memberCanOpenPath(printerOnly, '/settings'), isTrue);
      expect(memberCanOpenPath(printerOnly, '/pos'), isFalse);
    });

    test('صلاحية واحدة مسحوبة تقفل مسارها بس', () {
      final CompanyMember noReports =
          member(role: MemberRole.manager, denied: const <String>[MemberPermission.reportsView]);
      expect(memberCanOpenPath(noReports, '/reports'), isFalse);
      expect(memberCanOpenPath(noReports, '/accounting'), isTrue);
    });
  });
}
