// Golden لشاشة «الأرصدة الافتتاحية» على 390: الفورم فاضي، والفورم بعد
// «احسب من الوضع الحالي».
//
// البيانات مزيّفة — الغرض تثبيت الشكل مش الأرقام.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/accounting/domain/entities/gl_account.dart';
import 'package:hesabi/features/accounting/presentation/pages/opening_balances_page.dart';
import 'package:hesabi/features/accounting/presentation/providers/accounting_providers.dart';

import 'package:hesabi/core/time/app_clock.dart';

import 'golden_harness.dart';

GlAccount _acc(
  String code,
  String name, {
  GlAccountKind kind = GlAccountKind.asset,
}) =>
    GlAccount(
      code: code,
      name: name,
      kind: kind,
      normalSide: kind == GlAccountKind.asset
          ? GlNormalSide.debit
          : GlNormalSide.credit,
    );

Future<void> _open(WidgetTester tester) => pumpGolden(
      tester,
      const OpeningBalancesPage(),
      overrides: <Override>[
        glAccountsProvider.overrideWith(
          (Ref ref) async => <GlAccount>[
            _acc('1101', 'النقدية بالخزنة'),
            _acc('1201', 'العملاء'),
            _acc('1301', 'المخزون'),
            _acc('2201', 'الموردون', kind: GlAccountKind.liability),
            _acc('3101', 'رأس المال', kind: GlAccountKind.equity),
          ],
        ),
        openingBalancesProvider.overrideWith((Ref ref) async => null),
        fiscalYearStartProvider.overrideWith((Ref ref) async => 1),
      ],
    );

void main() {
  setUpAll(loadGoldenFonts);

  // الساعة مثبّتة: اللقطات متولّدة على ٢٠٢٦-٠١-٠١، والفترة الافتراضية
  // في الشاشة بتتحسب من «النهارده» — من غير التثبيت الاختبار بيفشل أول
  // ما السنة تتغيّر.
  setUp(() => AppClock.freeze(DateTime(2026, 1, 1)));
  tearDown(AppClock.reset);

  testWidgets('الأرصدة الافتتاحية — فاضية 390', (WidgetTester tester) async {
    await _open(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/opening_balances_empty_390.png'),
    );
  });
}
