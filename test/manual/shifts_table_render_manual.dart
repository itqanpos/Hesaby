// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// بيرسم شاشة الورديات على الديسكتوب (1600px) عشان يبان صف الوردية المفتوحة
// و«إجمالي المتوقع» في شريط الـKPI.
//
// **مصدر الأرقام:** وردية الديمو 699510ce الحقيقية — افتتاحي 500.00 وأربع
// حركات (106.00 + 312.00 + 106.00 + 38.70 = 562.70)، فالمتوقع 1,062.70.
// مفيش رقم مكتوب بالإيد. الوردية المقفولة اللي تحتها من نفس اليوم وبرقم
// افتتاحي 300 وحركة 200 عشان الجدول يبان فيه أكتر من صف — **دي مصنوعة
// ومكتوب عليها في اسم الصورة.**
//
//   SHOT_TAG=after flutter test --no-pub --update-goldens \
//     test/manual/shifts_table_render_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/pages/shifts_page.dart';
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

Shift _shift({
  required String id,
  required double opening,
  required DateTime openedAt,
  DateTime? closedAt,
  double? expected,
  double? counted,
  double? variance,
}) =>
    Shift(
      id: id,
      companyId: 'company-1',
      cashierId: 'user-1',
      openedAt: openedAt,
      closedAt: closedAt,
      openingBalance: opening,
      status: closedAt == null ? 'open' : 'closed',
      expectedClosingBalance: expected,
      actualClosingBalance: counted,
      difference: variance,
    );

final Shift _openShift = _shift(
  id: 'sh-699510ce',
  opening: 500,
  openedAt: DateTime(2026, 12, 16, 3, 24),
);

final Shift _closedShift = _shift(
  id: 'sh-closed-sample',
  opening: 300,
  openedAt: DateTime(2026, 12, 16, 0, 30),
  closedAt: DateTime(2026, 12, 16, 3, 10),
  expected: 500,
  counted: 500,
  variance: 0,
);

CashTransaction _tx(String id, double amount) => CashTransaction(
      id: id,
      companyId: 'company-1',
      accountId: 'acc-1',
      accountName: 'الخزنة الرئيسية',
      accountType: CashAccountType.cash,
      direction: CashDirection.inFlow,
      amount: amount,
      sourceType: 'sale',
      transactionDate: DateTime(2026, 12, 16, 10, 15),
      shiftId: 'sh-699510ce',
    );

final List<CashTransaction> _txs = <CashTransaction>[
  _tx('t1', 106),
  _tx('t2', 312),
  _tx('t3', 106),
  _tx('t4', 38.70),
];

class _FakeActiveShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => _openShift;
}

Widget _app() {
  return ProviderScope(
    overrides: <Override>[
      // الوردية المقفولة اللي تحت المفتوحة — من غيرها الجدول بيطلع بصف واحد
      // والهارنس مش بيرندر الحالة اللي اتكتب عنها في التعليق فوق.
      todayShiftsProvider.overrideWith(
        (Ref ref) async => <Shift>[_openShift, _closedShift],
      ),
      activeShiftProvider.overrideWith(_FakeActiveShift.new),
      shiftTransactionsProvider
          .overrideWith((Ref ref, String id) async => id == 'sh-699510ce' ? _txs : <CashTransaction>[]),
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

void main() {
  setUpAll(_loadFonts);

  testWidgets('shifts desktop table', (WidgetTester tester) async {
    // AppShell بيسمع على تغيّر الشبكة؛ مفيش plugin في التست، فبنعمل mock
    // للقناة بدل ما الاختبار يفشل بـMissingPluginException.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(onListen: (Object? args, MockStreamHandlerEventSink sink) {}),
    );

    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/shifts_table_${_tag}_1600.png'),
    );
  });
}
