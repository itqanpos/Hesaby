// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// يرسم شيت «إضافة حركة خزنة» بالبيانات اللي QA شافها: أول حساب في القايمة
// «الخزنة النقدية» (539.75)، والدرج الرئيسي حساب تاني (44,462.75).
//
//   flutter test --update-goldens test/manual/cash_movement_account_picker_manual.dart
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
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/cash/presentation/widgets/add_cash_transaction_sheet.dart';

final DateTime _createdAt = DateTime(2026, 1, 1);

final List<CashAccount> _accounts = <CashAccount>[
  // الأول في القايمة — وده اللي الشيت كان بيختاره افتراضيًا.
  CashAccount(
    id: 'a-legacy',
    companyId: 'c-demo',
    name: 'الخزنة النقدية',
    isActive: true,
    createdAt: _createdAt,
    type: CashAccountType.cash,
  ),
  CashAccount(
    id: 'a-main',
    companyId: 'c-demo',
    name: 'درج الفرع الرئيسي',
    isActive: true,
    createdAt: _createdAt,
    type: CashAccountType.cash,
  ),
  CashAccount(
    id: 'a-card',
    companyId: 'c-demo',
    name: 'حساب بطاقة المتجر',
    isActive: true,
    createdAt: _createdAt,
    type: CashAccountType.card,
  ),
];

const List<TreasuryBalance> _treasuries = <TreasuryBalance>[
  TreasuryBalance(
    treasuryId: 't-main',
    name: 'خزنة الفرع الرئيسي',
    kind: 'main',
    cashAccountId: 'a-main',
    balance: 44462.75,
    branchId: 'b1',
  ),
  TreasuryBalance(
    treasuryId: 't-custody',
    name: 'عهد خالد إبراهيم',
    kind: 'rep_custody',
    cashAccountId: null,
    balance: 2554.00,
  ),
];

final CashOverview _overview = CashOverview(
  balances: <CashAccountBalance>[
    CashAccountBalance(account: _accounts[0], balance: 539.75),
    CashAccountBalance(account: _accounts[1], balance: 44462.75),
    CashAccountBalance(account: _accounts[2], balance: 291.20),
  ],
  totalBalance: 45293.70,
);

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
        cashAccountsProvider.overrideWith(() => _FakeAccounts()),
        cashCategoriesProvider.overrideWith(() => _FakeCategories()),
        cashOverviewProvider.overrideWith(() => _FakeOverview()),
        activeShiftProvider.overrideWith(() => _FakeShift()),
        treasuryBalancesProvider.overrideWith((Ref ref) async => _treasuries),
        // عشان الشيت يعرض رصيد الحساب نفسه مش نقد الوردية.
        shiftAvailableCashProvider.overrideWith((Ref ref) async => null),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (BuildContext context) => Center(
                child: TextButton(
                  onPressed: () => showAddCashTransactionSheet(
                    context: context,
                  ),
                  child: const Text('فتح'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  setUpAll(_loadFonts);

  testWidgets('إضافة حركة خزنة — الحساب الافتراضي والرصيد جنبه', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/cash_movement_account_picker_390x844.png'),
    );
  });
}

class _FakeAccounts extends CashAccountsNotifier {
  @override
  Future<List<CashAccount>> build() async => _accounts;
}

class _FakeCategories extends CashCategoriesNotifier {
  @override
  Future<List<CashCategory>> build() async => const <CashCategory>[];
}

class _FakeOverview extends CashOverviewNotifier {
  @override
  Future<CashOverview> build() async => _overview;
}

class _FakeShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => Shift(
        id: 's1',
        companyId: 'c-demo',
        cashierId: 'u1',
        branchId: 'b1',
        openedAt: DateTime(2026, 12, 15, 9, 15),
        openingBalance: 500,
        status: 'open',
        businessDate: DateTime(2026, 12, 15),
      );
}
