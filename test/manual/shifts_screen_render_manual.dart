// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// بيرسم شاشة الورديات الجديدة على 390 و360 و1366.
//
// **مصدر الأرقام:** كلها **مصنوعة** — شركة ديمو، ثلاثة ورديات مفتوحة (واحدة
// فتحت أمس)، وورديتين مقفولتين النهاردة، وحركات مكتوبة بالإيد عشان الشاشة
// تبان مليانة. مفيش أي رقم من قاعدة الإنتاج، والصور لازم تتقرا على إنها
// معاينة تصميم مش إثبات تنفيذ.
//
//   SHOT_TAG=after flutter test --no-pub --update-goldens \
//     test/manual/shifts_screen_render_manual.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/pages/shifts_page.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/companies/presentation/providers/members_providers.dart';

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

  final String home = Platform.environment['HOME'] ?? '/home/sandbox';
  final File icons = File(
    '$home/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

// ---------------------------------------------------------------------------
// بيانات مصنوعة
// ---------------------------------------------------------------------------

final DateTime _today = DateTime(2026, 12, 17, 11, 0);
final DateTime _yesterday = DateTime(2026, 12, 16, 22, 15);

final Company _company = Company(
  id: 'company-1',
  name: 'شركة الديمو',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: _today,
  updatedAt: _today,
  subscriptionStatus: 'active',
  subscribedUntil: DateTime(2027, 12, 31),
);

final Branch _branch = Branch(
  id: 'branch-1',
  companyId: 'company-1',
  name: 'الفرع الرئيسي',
  isActive: true,
  createdAt: _today,
  updatedAt: _today,
);

CompanyMember _member(String id, String userId, String name, String role) =>
    CompanyMember(
      id: id,
      companyId: 'company-1',
      userId: userId,
      role: role,
      isActive: true,
      deniedPermissions: const <String>[],
      createdAt: _today,
      updatedAt: _today,
      displayName: name,
    );

final CompanyMember _owner = _member('m0', 'user-0', 'محمد', MemberRole.owner);
final List<CompanyMember> _members = <CompanyMember>[
  _owner,
  _member('m1', 'user-1', 'أحمد سيد', MemberRole.cashier),
  _member('m2', 'user-2', 'منى فتحي', MemberRole.cashier),
  _member('m3', 'user-3', 'خالد مندوب', MemberRole.cashier),
  _member('m4', 'user-4', 'سارة عبد الله', MemberRole.cashier),
  _member('m5', 'user-5', 'محمود حسن', MemberRole.cashier),
];

Shift _shift({
  required String id,
  required String userId,
  required String cashierId,
  required DateTime openedAt,
  required double opening,
  DateTime? closedAt,
  double? expected,
  double? counted,
  double? variance,
  DateTime? businessDate,
}) =>
    Shift(
      id: id,
      companyId: 'company-1',
      branchId: 'branch-1',
      cashierId: cashierId,
      userId: userId,
      openedAt: openedAt,
      closedAt: closedAt,
      openingBalance: opening,
      openingFloat: opening,
      businessDate: businessDate ?? openedAt,
      status: closedAt == null ? 'open' : 'closed',
      expectedClosingBalance: expected,
      actualClosingBalance: counted,
      countedCash: counted,
      variance: variance,
    );

final Shift _shiftStale = _shift(
  id: 'sh-a',
  userId: 'user-1',
  cashierId: 'm1',
  openedAt: _yesterday,
  opening: 500,
);

final Shift _shiftMona = _shift(
  id: 'sh-b',
  userId: 'user-2',
  cashierId: 'm2',
  openedAt: DateTime(2026, 12, 17, 9, 5),
  opening: 500,
);

final Shift _shiftKhaled = _shift(
  id: 'sh-c',
  userId: 'user-3',
  cashierId: 'm3',
  openedAt: DateTime(2026, 12, 17, 8, 40),
  opening: 300,
);

final Shift _shiftSara = _shift(
  id: 'sh-d',
  userId: 'user-4',
  cashierId: 'm4',
  openedAt: DateTime(2026, 12, 17, 7, 30),
  closedAt: DateTime(2026, 12, 17, 8, 52),
  opening: 1000,
  expected: 1240,
  counted: 1240,
  variance: 0,
);

final Shift _shiftMahmoud = _shift(
  id: 'sh-e',
  userId: 'user-5',
  cashierId: 'm5',
  openedAt: DateTime(2026, 12, 17, 7, 45),
  closedAt: DateTime(2026, 12, 17, 9, 10),
  opening: 1600,
  expected: 1860,
  counted: 1845,
  variance: -15,
);

CashTransaction _tx(
  String id,
  String shiftId,
  double amount, {
  required CashDirection direction,
  required String sourceType,
  required DateTime at,
  CashAccountType account = CashAccountType.cash,
}) =>
    CashTransaction(
      id: id,
      companyId: 'company-1',
      accountId: 'acc-1',
      accountName: 'الخزنة الرئيسية',
      accountType: account,
      direction: direction,
      amount: amount,
      sourceType: sourceType,
      transactionDate: at,
      shiftId: shiftId,
    );

DateTime _at(int hour, int minute) => DateTime(2026, 12, 17, hour, minute);

final Map<String, List<CashTransaction>> _txsByShift =
    <String, List<CashTransaction>>{
  // وردية أمس: 3,980 بيع نقدي − 120 مرتجع − 42 دفعة مورد = 3,818 صافي.
  'sh-a': <CashTransaction>[
    _tx('a1', 'sh-a', 3980, direction: CashDirection.inFlow, sourceType: 'sale', at: DateTime(2026, 12, 16, 23, 40)),
    _tx('a2', 'sh-a', 120, direction: CashDirection.outFlow, sourceType: 'sale_return', at: DateTime(2026, 12, 17, 0, 25)),
    _tx('a3', 'sh-a', 42, direction: CashDirection.outFlow, sourceType: 'supplier_payment', at: DateTime(2026, 12, 17, 1, 5)),
  ],
  // منى: 2,000 بيع − 57.50 مصروف = 1,942.50 صافي.
  'sh-b': <CashTransaction>[
    _tx('b1', 'sh-b', 2000, direction: CashDirection.inFlow, sourceType: 'sale', at: _at(9, 40)),
    _tx('b2', 'sh-b', 57.50, direction: CashDirection.outFlow, sourceType: 'expense', at: _at(10, 33)),
  ],
  // خالد: 2,300 بيع − 46 مرتجع = 2,254 صافي.
  'sh-c': <CashTransaction>[
    _tx('c1', 'sh-c', 2300, direction: CashDirection.inFlow, sourceType: 'sale', at: _at(9, 15)),
    _tx('c2', 'sh-c', 46, direction: CashDirection.outFlow, sourceType: 'sale_return', at: _at(10, 20)),
  ],
};

class _CompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
        currentBranch: _branch,
      );
}

class _FakeMembers extends MembersNotifier {
  @override
  Future<List<CompanyMember>> build() async => _members;
}

class _FakeCurrentMember extends CurrentMemberNotifier {
  @override
  Future<CompanyMember?> build() async => _owner;
}

class _FakeActiveShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => _shiftStale;
}

Widget _app() {
  return ProviderScope(
    overrides: <Override>[
      companyContextProvider.overrideWith(_CompanyContext.new),
      membersProvider.overrideWith(_FakeMembers.new),
      currentMemberProvider.overrideWith(_FakeCurrentMember.new),
      activeShiftProvider.overrideWith(_FakeActiveShift.new),
      todayShiftsProvider.overrideWith(
        (Ref ref) async => <Shift>[
          _shiftStale,
          _shiftMona,
          _shiftKhaled,
          _shiftSara,
          _shiftMahmoud,
        ],
      ),
      openShiftsProvider.overrideWith(
        (Ref ref) async => <Shift>[_shiftStale, _shiftMona, _shiftKhaled],
      ),
      shiftTransactionsProvider.overrideWith(
        (Ref ref, String id) async =>
            _txsByShift[id] ?? const <CashTransaction>[],
      ),
      drawerCashProvider.overrideWith(
        (Ref ref) async => const DrawerCash(
          branchCash: 6760.50,
          repCustody: 2554,
          repCount: 1,
        ),
      ),
      treasuryBalancesProvider.overrideWith(
        (Ref ref) async => <TreasuryBalance>[
          const TreasuryBalance(
            treasuryId: 't-main',
            name: 'الدرج الرئيسي',
            kind: 'main',
            cashAccountId: 'acc-1',
            balance: 6760.50,
            branchId: 'branch-1',
          ),
          const TreasuryBalance(
            treasuryId: 't-rep',
            name: 'عهدة خالد',
            kind: 'rep_custody',
            cashAccountId: 'acc-2',
            balance: 2554,
            salesRepName: 'خالد مندوب',
            branchId: 'branch-1',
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
        child: ShiftsPage(),
      ),
    ),
  );
}

void _mockConnectivity() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockStreamHandler(
    const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
    MockStreamHandler.inline(
      onListen: (Object? args, MockStreamHandlerEventSink sink) {},
    ),
  );
}

Future<void> _shoot(WidgetTester tester, Size size, String name) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(_app());
  await tester.pumpAndSettle();
  while (tester.takeException() != null) {}

  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/shifts_${name}_$_tag.png'),
  );
}

Future<void> _pump(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app());
  await tester.pumpAndSettle();
  while (tester.takeException() != null) {}
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('shifts 390 bottom', (WidgetTester tester) async {
    _mockConnectivity();
    await _pump(tester, const Size(390, 844));
    await tester.drag(find.byType(ListView).first, const Offset(0, -420));
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/shifts_390_bottom_$_tag.png'),
    );
  });

  testWidgets('shifts 390 close sheet zero', (WidgetTester tester) async {
    _mockConnectivity();
    await _pump(tester, const Size(390, 844));
    await tester.tap(find.text('اقفل').first);
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}
    await tester.enterText(find.byType(TextFormField).first, '0');
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/shifts_390_close_zero_$_tag.png'),
    );
  });

  testWidgets('shifts 390 close sheet', (WidgetTester tester) async {
    _mockConnectivity();
    await _pump(tester, const Size(390, 844));
    await tester.tap(find.text('اقفل').first);
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/shifts_390_close_$_tag.png'),
    );
  });

  testWidgets('shifts 390', (WidgetTester tester) async {
    _mockConnectivity();
    await _shoot(tester, const Size(390, 844), '390');
  });

  testWidgets('shifts 360', (WidgetTester tester) async {
    _mockConnectivity();
    await _shoot(tester, const Size(360, 800), '360');
  });

  testWidgets('shifts web 1366', (WidgetTester tester) async {
    _mockConnectivity();
    await _shoot(tester, const Size(1366, 768), '1366');
  });
}
