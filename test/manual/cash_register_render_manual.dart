// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// بيرسم شاشة الخزنة على الديسكتوب عشان تبان صفوف الشيبس فوق (وارد/صادر/صافي)
// وكارت «الوردية الحالية» تحتها.
//
// **مصدر الأرقام:** وردية الديمو 699510ce الحقيقية — افتتاحي 500.00 وأربع
// حركات (106.00 + 312.00 + 106.00 + 38.70 = 562.70)، فالمتوقع 1,062.70.
// مفيش رقم مكتوب بالإيد.
//
//   SHOT_TAG=after flutter test --no-pub --update-goldens \
//     test/manual/cash_register_render_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/domain/entities/cash_report_entities.dart';
import 'package:hesabi/features/cash/presentation/pages/cash_register_page.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';

final String _tag = Platform.environment['SHOT_TAG'] ?? 'after';

Future<void> _loadFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final File file = File(path);
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
  }
  await cairo.load();
  final File icons = File(
    '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

final Shift _shift = Shift(
  id: 'sh-699510ce',
  companyId: 'company-1',
  cashierId: 'user-1',
  openedAt: DateTime(2026, 12, 16, 3, 24),
  openingBalance: 500,
  status: 'open',
);

CashTransaction _tx(String id, double amount, String source) => CashTransaction(
      id: id,
      companyId: 'company-1',
      accountId: 'acc-1',
      accountName: 'الخزنة الرئيسية',
      accountType: CashAccountType.cash,
      direction: CashDirection.inFlow,
      amount: amount,
      sourceType: source,
      transactionDate: DateTime(2026, 12, 16, 10, 15),
      shiftId: 'sh-699510ce',
    );

final List<CashTransaction> _txs = <CashTransaction>[
  _tx('t1', 106, 'sale'),
  _tx('t2', 312, 'customer_payment'),
  _tx('t3', 106, 'sale'),
  _tx('t4', 38.70, 'customer_payment'),
];

class _FakeActiveShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => _shift;
}

Widget _app() {
  return ProviderScope(
    overrides: <Override>[
      activeShiftProvider.overrideWith(_FakeActiveShift.new),
      shiftTransactionsProvider
          .overrideWith((Ref ref, String id) async => _txs),
      treasuryBalancesProvider.overrideWith(
        (Ref ref) async => <TreasuryBalance>[
          const TreasuryBalance(
            treasuryId: 'tr-1',
            name: 'الخزنة الرئيسية',
            kind: 'main',
            cashAccountId: 'acc-1',
            balance: 1062.70,
          ),
        ],
      ),
      cashDayTotalsProvider.overrideWith(
        (Ref ref) async => const CashFlowSummary(
          openingBalance: 500,
          totalIn: 562.70,
          totalOut: 0,
          transactionCount: 4,
        ),
      ),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: CashRegisterPage(),
      ),
    ),
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('cash register desktop', (WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(
          onListen: (Object? args, MockStreamHandlerEventSink sink) {}),
    );
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/cash_register_${_tag}_1600.png'),
    );
  });
}
