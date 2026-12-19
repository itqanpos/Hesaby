// قرار محمد (19 ديسمبر): الوردية مش شرط للبيع.
//
// التست ده بيثبت الحاجتين اللي طلبهم بالنص:
//   1) الإعداد مقفول (الافتراضي) → `ensureShiftReadyForCash` بترجع true من غير
//      أي حوار، يعني البيع مبيتوقفش على وردية.
//   2) الإعداد مشغّل → بيرجع لسلوك ما قبل 19 ديسمبر: حوار «افتح وردية».
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/cash/presentation/widgets/shift_gate.dart';
import 'package:hesabi/features/settings/domain/entities/company_settings.dart';
import 'package:hesabi/features/settings/presentation/providers/company_settings_providers.dart';

CompanySettings _settings({required bool requireShiftClose}) => CompanySettings(
      companyId: 'c1',
      defaultTaxRate: 0,
      maxDiscountPercent: 100,
      allowSaleWithoutStock: true,
      allowCreditSale: true,
      requireShiftClose: requireShiftClose,
      receiptFooter: 'شكرًا',
      printFontScale: 1,
      printFontWeight: PrintFontWeight.normal,
      printFontScaleA4: 1,
      printDirectEnabled: false,
      showTaxNumberOnPrint: false,
      showCommercialRegisterOnPrint: false,
      showCurrencySymbol: true,
      showQrOnPrint: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

/// زر بيرمي نتيجة `ensureShiftReadyForCash` في نص على الشاشة.
Widget _harness({required bool requireShiftClose, required List<bool?> out}) {
  return ProviderScope(
    overrides: <Override>[
      // مفيش وردية مفتوحة خالص.
      activeShiftProvider.overrideWith(_NoShift.new),
      companySettingsProvider.overrideWith(
        () => _FixedSettings(requireShiftClose: requireShiftClose),
      ),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => Consumer(
            builder: (BuildContext context, WidgetRef ref, _) => TextButton(
              onPressed: () async {
                final bool ready =
                    await ensureShiftReadyForCash(context, ref);
                out.add(ready);
              },
              child: const Text('pay'),
            ),
          ),
        ),
      ),
    ),
  );
}

class _NoShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => null;
}

class _FixedSettings extends CompanySettingsNotifier {
  _FixedSettings({required this.requireShiftClose});

  final bool requireShiftClose;

  @override
  Future<CompanySettings> build() async =>
      _settings(requireShiftClose: requireShiftClose);
}

void main() {
  testWidgets('الإعداد مقفول: البيع بيمشي من غير وردية ومن غير حوار', (
    WidgetTester tester,
  ) async {
    final List<bool?> out = <bool?>[];
    await tester.pumpWidget(_harness(requireShiftClose: false, out: out));
    await tester.pumpAndSettle();

    await tester.tap(find.text('pay'));
    await tester.pumpAndSettle();

    expect(out, <bool>[true]);
    // مفيش أي حوار اتعرض.
    expect(find.text('وردية مفتوحة مطلوبة'), findsNothing);
    expect(find.text('افتح وردية'), findsNothing);
  });

  testWidgets('الإعداد مشغّل: بيرجع لحوار «افتح وردية»', (
    WidgetTester tester,
  ) async {
    final List<bool?> out = <bool?>[];
    await tester.pumpWidget(_harness(requireShiftClose: true, out: out));
    await tester.pumpAndSettle();

    await tester.tap(find.text('pay'));
    await tester.pumpAndSettle();

    // الوردية مش محمّلة في التست ده، فالحوار هو اللي بيظهر.
    expect(find.text('وردية مفتوحة مطلوبة'), findsOneWidget);
    expect(out, isEmpty);
  });
}
