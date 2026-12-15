// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// يرسم شاشة الخزنة بعد ما بقت تعرض رصيد الخزائن (خزنة فرع + عهدة مندوب +
// حساب نقدي من غير خزنة):
//
//   flutter test --update-goldens test/manual/cash_treasury_render_manual.dart
//
// الـPNG بينزل في test/manual/goldens/.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/core/network/supabase_client_provider.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/domain/entities/cash_report_entities.dart';
import 'package:hesabi/features/cash/presentation/pages/cash_register_page.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';

// بيانات الديمو اللي QA شافها على build 543:
//   الدرج 44,462.75 + عهد المندوبين 2,554.00 + حساب البطاقة 291.20 = 47,307.95
// والعهد من غير `salesRepName` (زي الداتا الحقيقية) — الاسم موجود في اسم
// الخزنة نفسها «عهد خالد إبراهيم»، والسطر لازم يقوله.
const List<TreasuryBalance> _treasuries = <TreasuryBalance>[
  TreasuryBalance(
    treasuryId: 't-main',
    name: 'خزنة الفرع الرئيسي',
    kind: 'main',
    cashAccountId: 'a-main',
    balance: 44462.75,
  ),
  TreasuryBalance(
    treasuryId: 't-custody',
    name: 'عهد خالد إبراهيم',
    kind: 'rep_custody',
    cashAccountId: 'a-custody',
    balance: 2554.00,
  ),
  TreasuryBalance(
    treasuryId: null,
    name: 'حساب بطاقة المتجر',
    kind: 'account',
    cashAccountId: 'a-card',
    balance: 291.20,
  ),
];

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
      file.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
    );
  }
  await cairo.load();

  for (final String root in <String>[
    '${Platform.environment['HOME']}/flutter-sdk/flutter',
    '${Platform.environment['HOME']}/flutter-sdk',
    '${Platform.environment['HOME']}/flutter',
  ]) {
    final File icons = File(
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      final FontLoader materialIcons = FontLoader('MaterialIcons');
      materialIcons.addFont(
        icons.readAsBytes().then(
              (Uint8List bytes) => ByteData.sublistView(bytes),
            ),
      );
      await materialIcons.load();
      break;
    }
  }
}

Widget _app() => ProviderScope(
      overrides: <Override>[
        supabaseClientProvider.overrideWithValue(null),
        networkStatusStreamProvider.overrideWith(
          (Ref ref) => Stream<NetworkStatus>.value(NetworkStatus.online),
        ),
        cashOverviewProvider.overrideWith(() => _FakeOverview()),
        cashTransactionsProvider.overrideWith(() => _FakeTransactions()),
        activeShiftProvider.overrideWith(() => _FakeShift()),
        treasuryBalancesProvider.overrideWith((Ref ref) async => _treasuries),
        // وارد/صادر اليوم بقت من الداتابيز — أرقام QA نفسها.
        cashDayTotalsProvider.overrideWith(
          (Ref ref) async => const CashFlowSummary(
            openingBalance: 0,
            totalIn: 168182.95,
            totalOut: 120875.00,
            transactionCount: 412,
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

void main() {
  setUpAll(_loadFonts);

  testWidgets('الخزنة — شكل ب موبايل 390x844', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/cash_treasury_shape_b_390x844.png'),
    );
  });

  testWidgets('الخزنة — شكل ب ديسكتوب 1366x768', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/cash_treasury_shape_b_1366x768.png'),
    );
  });
}

class _FakeOverview extends CashOverviewNotifier {
  @override
  Future<CashOverview> build() async => const CashOverview(
        balances: <CashAccountBalance>[],
        totalBalance: 47307.95,
      );
}

class _FakeTransactions extends CashTransactionsNotifier {
  @override
  Future<List<CashTransaction>> build() async {
    final DateTime base = DateTime(2026, 12, 15, 10, 48);
    CashTransaction tx(int i, String label, double amount, CashDirection dir) =>
        CashTransaction(
          id: 'tx$i',
          companyId: 'c-demo',
          accountId: 'a-main',
          accountName: 'الدرج الرئيسي',
          accountType: CashAccountType.cash,
          direction: dir,
          amount: amount,
          sourceType: 'manual',
          transactionDate: base.subtract(Duration(minutes: i * 7)),
        );
    return <CashTransaction>[
      tx(0, 'تحصيل نقدي', 185, CashDirection.inFlow),
      tx(1, 'مصروف وردية', 32, CashDirection.outFlow),
      tx(2, 'فاتورة بيع نقدي', 260, CashDirection.inFlow),
      tx(3, 'فاتورة بيع نقدي', 145, CashDirection.inFlow),
    ];
  }
}

class _FakeShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => Shift(
        id: 's1',
        companyId: 'c-demo',
        cashierId: 'u1',
        openedAt: DateTime(2026, 12, 15, 9, 15),
        openingBalance: 1000,
        status: 'open',
        businessDate: DateTime(2026, 12, 15),
      );
}
