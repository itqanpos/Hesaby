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
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/core/network/supabase_client_provider.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/pages/cash_register_page.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';

const List<TreasuryBalance> _treasuries = <TreasuryBalance>[
  TreasuryBalance(
    treasuryId: 't1',
    name: 'خزنة الفرع الرئيسي',
    kind: 'main',
    cashAccountId: 'a1',
    balance: 44689.95,
  ),
  TreasuryBalance(
    treasuryId: 't2',
    name: 'عهدة خالد إبراهيم',
    kind: 'rep_custody',
    // زي الداتا الحقيقية: العهدة مش مربوطة بحساب نقدي، رصيدها من treasury_id.
    cashAccountId: null,
    balance: 2500,
    salesRepName: 'خالد إبراهيم',
  ),
  // حساب نقدي من غير خزنة: لازم يظهر عشان فلوسه ما تختفيش من الإجمالي.
  TreasuryBalance(
    treasuryId: null,
    name: 'حساب بطاقة المتجر',
    kind: 'account',
    cashAccountId: 'a3',
    balance: 812.40,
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

  testWidgets('الخزنة — رصيد الخزائن وعهد المندوبين', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/cash_treasury_balance_1600x900.png'),
    );
  });
}

class _FakeOverview extends CashOverviewNotifier {
  @override
  Future<CashOverview> build() async => const CashOverview(
        balances: <CashAccountBalance>[],
        totalBalance: 47189.95,
      );
}

class _FakeTransactions extends CashTransactionsNotifier {
  @override
  Future<List<CashTransaction>> build() async => const <CashTransaction>[];
}

class _FakeShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => null;
}
