import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/core/utils/formatters.dart';
import 'package:hesabi/features/accounting/data/datasources/accounting_remote_datasource.dart';
import 'package:hesabi/features/accounting/data/repositories/accounting_repository_impl.dart';
import 'package:hesabi/features/accounting/presentation/pages/journal_page.dart';
import 'package:hesabi/features/accounting/presentation/providers/accounting_providers.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/reports/domain/entities/report_period.dart';
import 'package:hesabi/features/reports/presentation/widgets/report_page_scaffold.dart';

class _JournalFixture extends AccountingRemoteDataSource {
  const _JournalFixture() : super(null);

  @override
  Future<List<Map<String, dynamic>>> fetchEntries({
    required String companyId,
    required DateTime from,
    required DateTime to,
    required int limit,
  }) async =>
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'unequal',
          'entry_no': 2,
          'entry_date': '2026-12-15',
          'memo': 'بيانات اختبار فقط',
          'source_type': 'manual',
        },
        <String, dynamic>{
          'id': 'equal',
          'entry_no': 1,
          'entry_date': '2026-12-15',
          'memo': 'قيد متوازن للاختبار',
          'source_type': 'manual',
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchLines({
    required String companyId,
    required List<String> entryIds,
  }) async =>
      <Map<String, dynamic>>[
        <String, dynamic>{'entry_id': 'unequal', 'debit': 125, 'credit': 0},
        <String, dynamic>{'entry_id': 'unequal', 'debit': 0, 'credit': 50},
        <String, dynamic>{'entry_id': 'unequal', 'debit': 0, 'credit': 25},
        <String, dynamic>{'entry_id': 'equal', 'debit': 40, 'credit': 0},
        <String, dynamic>{'entry_id': 'equal', 'debit': 0, 'credit': 40},
      ];
}

class _FixtureAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

void main() {
  testWidgets('desktop journal uses actual credit lines, not copied debits', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1400, 860);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const String renderPath = String.fromEnvironment('JOURNAL_RENDER_PATH');
    if (renderPath.isNotEmpty) {
      await tester.runAsync(() async {
        final FontLoader cairo = FontLoader('Cairo');
        for (final String file in <String>[
          'Cairo-Regular.ttf',
          'Cairo-Bold.ttf'
        ]) {
          cairo.addFont(
            File('assets/fonts/$file').readAsBytes().then(ByteData.sublistView),
          );
        }
        await cairo.load();
      });
    }
    final GlobalKey renderKey = GlobalKey();
    const AccountingRepositoryImpl repo =
        AccountingRepositoryImpl(_JournalFixture());
    await tester.pumpWidget(
      RepaintBoundary(
        key: renderKey,
        child: ProviderScope(
          overrides: <Override>[
            authProvider.overrideWith(_FixtureAuth.new),
            networkStatusStreamProvider.overrideWith(
              (ref) => const Stream<NetworkStatus>.empty(),
            ),
            journalProvider.overrideWith((ref, ReportPeriod period) {
              return repo.getEntries(
                companyId: 'fixture',
                from: DateTime(2026, 12),
                to: DateTime(2026, 12, 15),
              );
            }),
          ],
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const <Locale>[Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: ThemeData(fontFamily: renderPath.isEmpty ? null : 'Cairo'),
            debugShowCheckedModeBanner: false,
            home: const JournalPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    if (renderPath.isNotEmpty) {
      await tester.runAsync(() async {
        final RenderRepaintBoundary boundary = renderKey.currentContext!
            .findRenderObject()! as RenderRepaintBoundary;
        final ui.Image image = await boundary.toImage();
        final ByteData? bytes =
            await image.toByteData(format: ui.ImageByteFormat.png);
        await File(renderPath).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    final ReportPageScaffold scaffold = tester.widget<ReportPageScaffold>(
      find.byType(ReportPageScaffold),
    );
    final rows = scaffold.desktopDocument!.sections.last.table!.rows;
    expect(rows[0][4], AppFormatters.money(125));
    expect(rows[0][5], AppFormatters.money(75));
    expect(rows[1][4], AppFormatters.money(40));
    expect(rows[1][5], AppFormatters.money(40));
    expect(find.text(AppFormatters.money(75)), findsOneWidget);
    expect(find.text(AppFormatters.money(165)), findsOneWidget);
  });
}
