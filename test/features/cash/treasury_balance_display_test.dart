// test/features/cash/treasury_balance_display_test.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/utils/formatters.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/core/network/supabase_client_provider.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/pages/cash_register_page.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';

/// الشاشة كانت بتعرض «إجمالي الخزنة» = صافي حركة الحسابات النقدية، وبقايمة
/// «حسابات» بدل الخزائن، فعهدة المندوب مكانت موجودة أصلًا. الاختبار ده بيثبت
/// إن الرقم بقى مجموع أرصدة الخزائن وإن العهدة ظاهرة.
void main() {
  const List<TreasuryBalance> treasuries = <TreasuryBalance>[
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
      cashAccountId: 'a2',
      balance: 2500,
      salesRepName: 'خالد إبراهيم',
    ),
  ];

  final NumberFormat money = NumberFormat.currency(
    locale: 'en_US',
    symbol: '${AppFormatters.currencySymbol} ',
    decimalDigits: 2,
  );

  Widget app() => ProviderScope(
        overrides: <Override>[
          supabaseClientProvider.overrideWithValue(null),
          networkStatusStreamProvider.overrideWith(
            (Ref ref) => Stream<NetworkStatus>.value(NetworkStatus.online),
          ),
          cashOverviewProvider.overrideWith(() => _FakeOverview()),
          cashTransactionsProvider.overrideWith(() => _FakeTransactions()),
          activeShiftProvider.overrideWith(() => _FakeShift()),
          treasuryBalancesProvider
              .overrideWith((Ref ref) async => treasuries),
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

  testWidgets('رصيد الخزنة = مجموع أرصدة الخزائن وعهدة المندوب ظاهرة', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('رصيد الخزنة'), findsOneWidget);
    expect(find.text(money.format(47189.95)), findsWidgets);
    expect(find.text('خزائن'), findsOneWidget);
    expect(find.text('2'), findsWidgets);

    // القايمة الجانبية: خزنة الفرع + عهدة المندوب باسم صاحبها.
    expect(find.text('خزنة الفرع الرئيسي'), findsWidgets);
    expect(find.text('عهدة خالد إبراهيم'), findsWidgets);
    expect(find.text(money.format(44689.95)), findsWidgets);
    expect(find.text(money.format(2500)), findsWidgets);
  });

  testWidgets('الرصيد مش صافي حركة الفترة: صفر حركة والرصيد زي ما هو', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // مفيش أي حركة في القايمة، وبرضه الرصيد 47,189.95 — يعني الرقم رصيد
    // متراكم مش صافي حركة.
    expect(find.text(money.format(47189.95)), findsWidgets);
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
