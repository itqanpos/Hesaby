// test/admin_report_csv_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/admin/data/models/admin_dates.dart';
import 'package:hesabi/features/admin/data/models/admin_report_rows.dart';
import 'package:hesabi/features/admin/data/services/admin_report_csv.dart';

void main() {
  group('escapeCsv', () {
    test('leaves plain text alone', () {
      expect(escapeCsv('شركة حمزة'), 'شركة حمزة');
      expect(escapeCsv(null), '');
    });

    test('quotes a value that contains a comma, so the column survives', () {
      expect(escapeCsv('أحمد, محمد'), '"أحمد, محمد"');
    });

    test('doubles inner quotes', () {
      expect(escapeCsv('شركة "النور"'), '"شركة ""النور"""');
    });

    test('quotes a value with a newline', () {
      expect(escapeCsv('سطر\nثاني'), '"سطر\nثاني"');
    });
  });

  group('formatReportAmount', () {
    test('drops the trailing zero on a whole amount', () {
      expect(formatReportAmount(1500), '1500');
      expect(formatReportAmount(150.25), '150.25');
      expect(formatReportAmount(null), '0');
    });
  });

  group('companiesCsv', () {
    test('writes the header and one row per company', () {
      final String csv = companiesCsv(const <AdminCompanyReportRow>[
        AdminCompanyReportRow(
          name: 'شركة, حمزة',
          isActive: true,
          subscriptionStatus: 'active',
          phone: '01000000000',
          createdAt: null,
        ),
        AdminCompanyReportRow(
          name: 'شركة موقوفة',
          isActive: false,
          subscriptionStatus: 'trial',
        ),
      ]);

      final List<String> lines = csv.trim().split('\n');
      expect(lines.first, 'اسم الشركة,الهاتف,الحالة,حالة الاشتراك,تاريخ التسجيل');
      expect(lines.length, 3);
      expect(lines[1], contains('"شركة, حمزة"'));
      expect(lines[1], contains('نشطة'));
      expect(lines[1], endsWith(','), reason: 'a missing date stays blank');
      expect(lines[2], contains('موقوفة'));
    });
  });

  group('revenueCsv', () {
    test('keeps a payment without a date or a company name readable', () {
      final String csv = revenueCsv(const <AdminRevenueReportRow>[
        AdminRevenueReportRow(amount: 1500, notes: 'تجديد — اشتراك سنوي'),
      ]);

      final List<String> lines = csv.trim().split('\n');
      expect(lines.first, 'التاريخ,الشركة,المبلغ,ملاحظات');
      expect(lines[1], ',,1500,تجديد — اشتراك سنوي');
    });
  });

  group('usersCsv', () {
    test('marks platform admins and banned accounts', () {
      final String csv = usersCsv(const <AdminUserReportRow>[
        AdminUserReportRow(
          isPlatformAdmin: true,
          isBanned: false,
          fullName: 'حمزة',
          email: 'hamza@gmail.com',
        ),
        AdminUserReportRow(
          isPlatformAdmin: false,
          isBanned: true,
          fullName: 'مستخدم محظور',
          email: 'user@example.com',
        ),
      ]);

      final List<String> lines = csv.trim().split('\n');
      expect(lines[1], contains('نعم'));
      expect(lines[1], contains('نشط'));
      expect(lines[2], contains('لا'));
      expect(lines[2], contains('محظور'));
    });
  });

  group('parseAdminDate', () {
    test('reads a Postgres timestamp with a +00 suffix', () {
      expect(
        parseAdminDate('2026-10-25 08:10:00+00')?.toUtc(),
        DateTime.utc(2026, 10, 25, 8, 10),
      );
    });

    test('returns null for a missing or broken value', () {
      expect(parseAdminDate(null), isNull);
      expect(parseAdminDate('not a date'), isNull);
    });
  });
}
