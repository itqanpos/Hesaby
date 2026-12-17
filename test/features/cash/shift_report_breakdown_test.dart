// test/features/cash/shift_report_breakdown_test.dart
//
// تقرير الوردية بقى بيعرض نفس تفصيل شيت القفل من نفس `ShiftTotals` — قبل كده
// كان بيعرض «إجمالي النقدي / مرتجعات وإلغاءات» بينما الشيت بيقول «بيع نقدي /
// مرتجعات / دفعة مورد / أخرى». رقمين لنفس الحاجة في شاشتين = باج.
//
// البيانات مصنوعة: بيع 2,000 ومصروف 57.50 على وردية افتتاحها 500.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/pages/shift_report_page.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/companies/presentation/providers/members_providers.dart';

final DateTime _now = DateTime(2026, 12, 17, 11, 0);

final Company _company = Company(
  id: 'company-1',
  name: 'شركة الديمو',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
  subscriptionStatus: 'active',
  subscribedUntil: DateTime(2027, 12, 31),
);

final Branch _branch = Branch(
  id: 'branch-1',
  companyId: 'company-1',
  name: 'الفرع الرئيسي',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
);

final CompanyMember _me = CompanyMember(
  id: 'm2',
  companyId: 'company-1',
  userId: 'user-2',
  role: MemberRole.cashier,
  isActive: true,
  deniedPermissions: const <String>[],
  createdAt: _now,
  updatedAt: _now,
  displayName: 'منى فتحي',
);

final Shift _shift = Shift(
  id: 'sh-b',
  companyId: 'company-1',
  branchId: 'branch-1',
  cashierId: 'm2',
  userId: 'user-2',
  openedAt: DateTime(2026, 12, 17, 9, 5),
  openingBalance: 500,
  openingFloat: 500,
  businessDate: DateTime(2026, 12, 17),
  status: 'open',
);

CashTransaction _tx(
  String id,
  double amount, {
  required CashDirection direction,
  required String sourceType,
  required DateTime at,
}) =>
    CashTransaction(
      id: id,
      companyId: 'company-1',
      accountId: 'acc-1',
      accountName: 'الخزنة الرئيسية',
      accountType: CashAccountType.cash,
      direction: direction,
      amount: amount,
      sourceType: sourceType,
      transactionDate: at,
      shiftId: 'sh-b',
    );

final List<CashTransaction> _txs = <CashTransaction>[
  _tx('b1', 2000,
      direction: CashDirection.inFlow,
      sourceType: 'sale',
      at: DateTime(2026, 12, 17, 9, 40)),
  _tx('b2', 57.50,
      direction: CashDirection.outFlow,
      sourceType: 'expense',
      at: DateTime(2026, 12, 17, 10, 33)),
];

class _CompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
        currentBranch: _branch,
      );
}

class _FakeCurrentMember extends CurrentMemberNotifier {
  @override
  Future<CompanyMember?> build() async => _me;
}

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
}

Widget _app() => ProviderScope(
      overrides: <Override>[
        companyContextProvider.overrideWith(_CompanyContext.new),
        currentMemberProvider.overrideWith(_FakeCurrentMember.new),
        shiftByIdProvider.overrideWith((Ref ref, String id) async => _shift),
        shiftTransactionsProvider.overrideWith(
          (Ref ref, String id) async => _txs,
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: ShiftReportPage(shiftId: 'sh-b'),
        ),
      ),
    );

void main() {
  setUpAll(_loadFonts);

  testWidgets('التقرير بيعرض نفس بنود الشيت مش تجميع مختلف', (
    WidgetTester tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(
        onListen: (Object? args, MockStreamHandlerEventSink sink) {},
      ),
    );
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    // نفس بنود شيت القفل.
    expect(find.text('بيع نقدي'), findsOneWidget);
    expect(find.text('مرتجعات'), findsOneWidget);
    expect(find.text('دفعة مورد'), findsOneWidget);
    // المصروف مش من الثلاثة، فبيظهر في «أخرى» بدل ما يختفي.
    expect(find.text('أخرى'), findsOneWidget);
    expect(find.text('صافي النقد'), findsOneWidget);

    // 500 + (2,000 − 57.50) = 2,442.50.
    expect(find.textContaining('2,442.50'), findsWidgets);
    // الصفر بيتكتب بلا إشارة (مفيش «-0.00»).
    expect(find.textContaining('-0.00'), findsNothing);
  });
}
