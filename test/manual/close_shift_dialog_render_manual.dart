// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// بيرسم ديالوج «إغلاق الوردية» في تلات حالات: فاضي، ورقم بيعمل فرق موجب،
// ورقم بيعمل فرق سالب.
//
// **مصدر الأرقام:** وردية الديمو الحقيقية اللي طارق قفلها (افتتاحي 500.00،
// حركات 106.00 + 312.00 + 106.00 + 38.70 = 562.70، المتوقع 1,062.70)، والفرق
// السالب 39.75 من نفس الحادثة (التقرير طلع 539.75 والمعدود 500). مفيش رقم
// مكتوب بالإيد غير التلاتة دول، وكلهم من التقرير.
//
//   SHOT_TAG=after flutter test --no-pub --update-goldens \
//     test/manual/close_shift_dialog_render_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/cash/presentation/widgets/close_shift_dialog.dart';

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
  id: 'sh-1',
  companyId: 'company-1',
  cashierId: 'user-1',
  openedAt: DateTime(2026, 12, 16, 3, 24),
  openingBalance: 500,
  status: 'open',
);

CashTransaction _tx(String id, CashDirection dir, double amount, String source) =>
    CashTransaction(
      id: id,
      companyId: 'company-1',
      accountId: 'acc-1',
      accountName: 'الخزنة الرئيسية',
      accountType: CashAccountType.cash,
      direction: dir,
      amount: amount,
      sourceType: source,
      transactionDate: DateTime(2026, 12, 16, 10, 15),
      shiftId: 'sh-1',
    );

final List<CashTransaction> _txs = <CashTransaction>[
  _tx('t1', CashDirection.inFlow, 106, 'sale'),
  _tx('t2', CashDirection.inFlow, 312, 'sale'),
  _tx('t3', CashDirection.inFlow, 106, 'sale'),
  _tx('t4', CashDirection.inFlow, 38.70, 'sale'),
];

Widget _app() {
  return ProviderScope(
    overrides: <Override>[
      shiftTransactionsProvider('sh-1')
          .overrideWith((Ref ref) async => _txs),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF7F7F7),
          body: Builder(
            builder: (BuildContext context) => Center(
              child: ElevatedButton(
                onPressed: () => showCloseShiftDialog(context: context, shift: _shift),
                child: const Text('إغلاق الوردية'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _shoot(WidgetTester tester, String name) async {
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/close_shift_${_tag}_$name.png'),
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('close shift dialog — empty', (WidgetTester tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('إغلاق الوردية'));
    await tester.pumpAndSettle();
    await _shoot(tester, 'empty');
  });

  testWidgets('close shift dialog — positive difference', (WidgetTester tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('إغلاق الوردية'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '1100');
    await tester.pumpAndSettle();
    await _shoot(tester, 'plus');
  });

  testWidgets('close shift dialog — negative difference', (WidgetTester tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('إغلاق الوردية'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '1022.95');
    await tester.pumpAndSettle();
    await _shoot(tester, 'minus');
  });
}
