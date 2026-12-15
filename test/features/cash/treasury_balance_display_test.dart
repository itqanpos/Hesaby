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
/// «حسابات» بدل الخزائن، فعهدة المندوب مكانت موجودة أصلًا.
///
/// وبعد اختيار محمد للشكل «ب»: الرقم الكبير بقى **إجمالي النقدية**، والدرج
/// والعهد بقوا **صفّين منفصلين تحته** — عشان فلوس العهدة ماتبانش كأنها جوّه
/// الدرج. الاختبار بيثبت الاتنين: الرقم لسه مجموع أرصدة الخزائن، والمكوّنات
/// ظاهرة كل واحد بسطر ورقمه.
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

  Widget app({
    bool withExtraAccount = false,
    bool withNamedCustodyOnly = false,
  }) =>
      ProviderScope(
        overrides: <Override>[
          supabaseClientProvider.overrideWithValue(null),
          networkStatusStreamProvider.overrideWith(
            (Ref ref) => Stream<NetworkStatus>.value(NetworkStatus.online),
          ),
          cashOverviewProvider.overrideWith(() => _FakeOverview()),
          cashTransactionsProvider.overrideWith(() => _FakeTransactions()),
          activeShiftProvider.overrideWith(() => _FakeShift()),
          treasuryBalancesProvider.overrideWith(
            (Ref ref) async => <TreasuryBalance>[
              if (withNamedCustodyOnly)
                const TreasuryBalance(
                  treasuryId: 't2',
                  name: 'عهد خالد إبراهيم',
                  kind: 'rep_custody',
                  cashAccountId: 'a2',
                  balance: 2500,
                )
              else
                ...treasuries,
              // حساب نقدي من غير خزنة: لازم يظهر بسطره، وإلا مجموعه يفضل
              // جوّه الرقم الكبير من غير ما يبان.
              if (withExtraAccount)
                const TreasuryBalance(
                  treasuryId: null,
                  name: 'حساب بطاقة المتجر',
                  kind: 'account',
                  cashAccountId: 'a3',
                  balance: 812.40,
                ),
            ],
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

  testWidgets('الإجمالي = مجموع أرصدة الخزائن، والدرج والعهد صفّين تحته', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // الرقم الكبير: إجمالي النقدية = مجموع أرصدة الخزائن (مش صافي حركة).
    expect(find.text('إجمالي النقدية'), findsOneWidget);
    expect(find.text(money.format(47189.95)), findsWidgets);

    // المكوّنات: كل واحد سطره ورقمه، مش جوّه التاني.
    expect(find.text('رصيد الدرج الرئيسي'), findsOneWidget);
    expect(find.text('عهد المندوبين'), findsWidgets);
    expect(find.text('مندوب واحد (خالد إبراهيم)'), findsOneWidget);
    expect(find.text(money.format(44689.95)), findsWidgets);
    expect(find.text(money.format(2500)), findsWidgets);

    // مفيش تكرار: الرقم الكبير مش هو رصيد الدرج.
    expect(find.text(money.format(47189.95)), findsOneWidget);
  });

  testWidgets('حساب نقدي من غير خزنة بياخد سطره — الفلوس ماتختفيش', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app(withExtraAccount: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 44,689.95 + 2,500 + 812.40 = 48,002.35
    expect(find.text('حساب بطاقة المتجر'), findsWidgets);
    expect(find.text(money.format(812.40)), findsWidgets);
    expect(find.text(money.format(48002.35)), findsOneWidget);

    // العنوان لازم يوصف نفس الصفوف: الرقم بيدخل فيه الحساب، فالسطر بيقول اسمه.
    expect(
      find.text('رصيد الدرج وعهد المندوبين وحساب بطاقة المتجر'),
      findsOneWidget,
    );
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

  testWidgets('عهد المندوبين بيسّمّي المندوب حتى لو salesRepName فاضي', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app(withNamedCustodyOnly: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // الخزنة اسمها «عهد خالد إبراهيم» ومفيش sales_rep_id — الاسم بيطلع من
    // اسم الخزنة، مش «مندوب واحد» مجهول.
    expect(find.text('عهد المندوبين'), findsWidgets);
    expect(find.text('مندوب واحد (خالد إبراهيم)'), findsOneWidget);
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
