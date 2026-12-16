// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// يرسم بانل تفاصيل القيد بعد ما اتضاف هيدر «مدين / دائن» فوق الأرقام.
//
// البيانات: قيد #97 (فاتورة بيع INV-2026-0062). الأرقام الأربعة (23 / 23 /
// 28 / 28) وإجمالي 51.00 **منقولة من وصف الـCTO للقيد**، مش قراءة مباشرة من
// القاعدة. ربط كل مبلغ بحسابه مرتّب للعرض لحد ما نوصل لصفوف القيد الحقيقية.
// الهيدر نفسه بياخد التسمية من `journal_column_labels.dart` — نفس مصدر جدول
// اليومية، فالاتنين مايختلفوش.
//
//   flutter test --update-goldens test/manual/entry_detail_sheet_manual.dart
//
// الـPNG بينزل في test/manual/goldens/.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/core/network/supabase_client_provider.dart';
import 'package:hesabi/features/accounting/domain/entities/journal_entry.dart';
import 'package:hesabi/features/accounting/presentation/providers/accounting_providers.dart';
import 'package:hesabi/features/accounting/presentation/widgets/entry_detail_sheet.dart';
import 'package:hesabi/core/money/money.dart';

final JournalEntryRow _entry = JournalEntryRow(
  id: 'e-97',
  entryNo: 97,
  entryDate: DateTime(2026, 12, 16),
  sourceType: 'sale',
  status: 'posted',
  memo: 'فاتورة بيع INV-2026-0062',
  debitTotal: Money.fromDouble(51),
);

final List<JournalEntryLine> _lines = <JournalEntryLine>[
  JournalEntryLine(
    entryId: 'e-97',
    accountCode: '5101',
    accountName: 'تكلفة المبيعات',
    debit: Money.fromDouble(23),
  ),
  JournalEntryLine(
    entryId: 'e-97',
    accountCode: '1201',
    accountName: 'العملاء',
    debit: Money.fromDouble(28),
  ),
  JournalEntryLine(
    entryId: 'e-97',
    accountCode: '1301',
    accountName: 'المخزون',
    credit: Money.fromDouble(23),
  ),
  JournalEntryLine(
    entryId: 'e-97',
    accountCode: '4101',
    accountName: 'إيرادات المبيعات',
    credit: Money.fromDouble(28),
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
        entryLinesProvider.overrideWith(
          (Ref ref, String id) async => _lines,
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        // لازم ar في supportedLocales + delegates: من غيرهم MaterialApp
        // بيرجع LTR، والمودال بيتعرض في overlay بياخد اتجاه التطبيق — فالصف
        // بيتقلب والهيدر يقع فوق العمود الغلط. ده كان هيخلي الريندر يكذب.
        locale: const Locale('ar', 'EG'),
        supportedLocales: const <Locale>[Locale('ar', 'EG')],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (BuildContext context) => Center(
                child: TextButton(
                  onPressed: () => showEntryDetailSheet(context, _entry),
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

  testWidgets('تفاصيل القيد — هيدر مدين ودائن', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/entry_detail_sheet_390x844.png'),
    );
  });

  testWidgets('تفاصيل القيد — 1366×768 (زي شاشة طارق)', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/entry-detail-1366x768.png'),
    );
  });
}
