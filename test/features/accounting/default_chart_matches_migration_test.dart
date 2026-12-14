// test/features/accounting/default_chart_matches_migration_test.dart
//
// الدليل اللي في التطبيق واللي الميجريشن بتزرعه لازم يكونوا نفس الحاجة.
// لو حد غيّر كود أو اسم حساب في مكان واحد بس، الاختبار ده بيفشل — بدل ما
// القيد يتحط على حساب والتقرير يدوّر على غيره.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/accounting/domain/default_chart.dart';
import 'package:hesabi/features/accounting/domain/entities/gl_account.dart';

const List<String> _migrationPaths = <String>[
  'supabase/migrations/202612140071_gl_chart_and_journal.sql',
  'supabase/migrations/202612140072_gl_posting_and_reports.sql',
];

void main() {
  late String sql;

  setUpAll(() {
    final StringBuffer buffer = StringBuffer();
    for (final String path in _migrationPaths) {
      final File file = File(path);
      expect(file.existsSync(), isTrue,
          reason: 'ملف الميجريشن لازم يكون في المستودع: $path');
      buffer.writeln(file.readAsStringSync());
    }
    sql = buffer.toString();
  });

  test('every seeded account exists in the migration with the same name', () {
    expect(kDefaultChart, isNotEmpty);
    for (final GlAccount account in kDefaultChart) {
      expect(
        sql.contains("'${account.code}'"),
        isTrue,
        reason: 'الحساب ${account.code} مش موجود في الميجريشن',
      );
      expect(
        sql.contains(account.name),
        isTrue,
        reason: 'اسم الحساب ${account.code} مختلف بين التطبيق والميجريشن',
      );
      expect(
        sql.contains("'${account.kind.name}'"),
        isTrue,
        reason: 'نوع الحساب ${account.code} مش مطابق',
      );
    }
  });

  test('the migration seeds nothing the app does not know about', () {
    // كل صف في الـseed شكله: (p_company_id, '1101', 'النقدية بالخزنة', 'asset', 'debit'),
    final RegExp row = RegExp(
      r"\(p_company_id,\s*'(\d{4})',\s*'([^']+)',\s*'([a-z]+)',\s*'([a-z]+)'\)",
    );
    final Iterable<RegExpMatch> matches = row.allMatches(sql);
    expect(matches, isNotEmpty, reason: 'مفيش صفوف seed اتقرت من الملف');

    final Set<String> seededCodes =
        matches.map((RegExpMatch m) => m.group(1)!).toSet();
    final Set<String> appCodes =
        kDefaultChart.map((GlAccount a) => a.code).toSet();

    expect(seededCodes, appCodes,
        reason: 'قايمة الحسابات مختلفة بين الميجريشن والتطبيق');
  });

  test('the chart has the accounts the sale posting rules use', () {
    final Map<String, GlAccount> byCode = <String, GlAccount>{
      for (final GlAccount account in kDefaultChart) account.code: account,
    };

    for (final String code in <String>[
      GlCodes.cash,
      GlCodes.bank,
      GlCodes.receivable,
      GlCodes.inventory,
      GlCodes.vatReceivable,
      GlCodes.salesRevenue,
      GlCodes.salesDiscount,
      GlCodes.vatPayable,
    ]) {
      expect(byCode.containsKey(code), isTrue, reason: 'ناقص الحساب $code');
      expect(byCode[code]!.isPostable, isTrue,
          reason: 'الحساب $code لازم يقبل قيود');
    }

    // خصم مسموح به حساب إيرادات لكن طبيعته مدينة (حساب مقابل).
    expect(byCode[GlCodes.salesDiscount]!.kind, GlAccountKind.revenue);
    expect(byCode[GlCodes.salesDiscount]!.normalSide, GlNormalSide.debit);

    // الأصول مدينة، الالتزامات وحقوق الملكية دائنة.
    expect(byCode[GlCodes.cash]!.normalSide, GlNormalSide.debit);
    expect(byCode[GlCodes.vatPayable]!.kind, GlAccountKind.liability);
    expect(byCode[GlCodes.vatPayable]!.normalSide, GlNormalSide.credit);
  });
}
