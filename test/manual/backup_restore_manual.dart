// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/backup_restore_manual.dart
//
// بيرندر شاشة «استرجاع نسخة» على 390×844 بحالتين:
//   1) قايمة النسخ اللي على الجهاز قبل الاختيار.
//   2) بعد اختيار نسخة: معاينة السيرفر (صفوف في الملف / في القاعدة، أرصدة
//      هتتبني، تحذير القيود) وزرار «استرجاع».

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/backup/data/services/backup_file_service_base.dart';
import 'package:hesabi/features/backup/domain/entities/backup_manifest.dart';
import 'package:hesabi/features/backup/domain/repositories/backup_restore_repository.dart';
import 'package:hesabi/features/backup/domain/services/backup_codec.dart';
import 'package:hesabi/features/backup/presentation/pages/restore_page.dart';
import 'package:hesabi/features/backup/presentation/providers/backup_providers.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';

const String _companyId = 'c-1';
const String _companyName = 'شركة الأمانة';

class _FakeFiles implements BackupFileService {
  _FakeFiles(this.bytes);

  final Uint8List bytes;
  static const String name = 'hesaby-backup-2026-12-14.hesaby';

  @override
  Future<List<SavedBackupFile>> listLocalFiles() async => <SavedBackupFile>[
        SavedBackupFile(
          fileName: name,
          location: 'backups',
          byteSize: bytes.length,
          modifiedAt: DateTime(2026, 12, 14, 21, 5),
        ),
      ];

  @override
  Future<Uint8List?> read(String fileName) async => bytes;

  @override
  Future<SavedBackupFile> save({
    required String fileName,
    required Uint8List bytes,
  }) async =>
      throw UnimplementedError();

  @override
  Future<Map<String, BackupDriveRecord>> driveRecords() async =>
      const <String, BackupDriveRecord>{};

  @override
  Future<void> saveDriveRecord(
      String fileName, BackupDriveRecord record) async {}
}

class _FakeRestore implements BackupRestoreRepository {
  @override
  Future<RestorePreview> preview({
    required String companyId,
    required Map<String, dynamic> manifest,
  }) async =>
      const RestorePreview(
        tables: <RestoreTableCount>[
          RestoreTableCount(table: 'products', inFile: 240, inDb: 236),
          RestoreTableCount(table: 'customers', inFile: 88, inDb: 90),
          RestoreTableCount(table: 'sales', inFile: 1450, inDb: 1462),
          RestoreTableCount(table: 'sale_items', inFile: 3980, inDb: 4011),
          RestoreTableCount(table: 'stock_movements', inFile: 5210, inDb: 5240),
        ],
        rebuilds: <String>['inventory_balances'],
        warnings: <String>[
          'الشركة عندها 1240 قيد محاسبي، والقيود مش جوّه النسخة: هتفضل زي ما هي ومش هتترجع.',
          'أرصدة المخزون هتتبني من حركات المخزون اللي في النسخة، مش هتتدخل زي ما هي.',
        ],
        rowsInFile: 10968,
        rowsInDb: 11039,
        missingTables: <String>[],
        extraTables: <String>[],
        blocked: false,
        exportedAt: '2026-12-14T19:05:00Z',
      );

  @override
  Future<RestoreResult> restore({
    required String companyId,
    required Map<String, dynamic> payload,
    void Function(RestoreProgress progress)? onProgress,
  }) async =>
      const RestoreResult(rowsInserted: 10968);
}

class _CompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[
          Company(
            id: _companyId,
            name: _companyName,
            currency: 'EGP',
            timezone: 'Africa/Cairo',
            isActive: true,
            isLifetime: true,
            subscriptionStatus: 'active',
            subscribedUntil: DateTime(2027, 6, 1),
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 1),
          ),
        ],
        currentCompany: Company(
          id: _companyId,
          name: _companyName,
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          isLifetime: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
}

Future<void> _loadFonts() async {
  final FontLoader loader = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final ByteData data = await rootBundle.load(path);
    loader.addFont(Future<ByteData>.value(data));
  }
  await loader.load();

  final Uint8List iconBytes = File(
    '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ).readAsBytesSync();
  final FontLoader icons = FontLoader('MaterialIcons');
  icons.addFont(Future<ByteData>.value(ByteData.view(iconBytes.buffer)));
  await icons.load();
}

Uint8List _backupBytes() {
  final Map<String, List<Map<String, dynamic>>> tables =
      <String, List<Map<String, dynamic>>>{
    'products': <Map<String, dynamic>>[
      <String, dynamic>{'id': 'p1', 'name': 'أرز'},
      <String, dynamic>{'id': 'p2', 'name': 'سكر'},
    ],
    'sales': <Map<String, dynamic>>[
      <String, dynamic>{'id': 's1', 'total': 100},
    ],
  };
  return BackupCodec.encode(
    manifest: BackupManifest(
      formatVersion: BackupManifest.currentFormatVersion,
      registryVersion: 1,
      mode: 'single-statement',
      companyId: _companyId,
      companyName: _companyName,
      createdAt: DateTime(2026, 12, 14, 19, 5),
      appVersion: '464',
      rowCounts: <String, int>{'products': 2, 'sales': 1},
      payloadSha256: BackupCodec.checksumOf(tables),
    ),
    tables: tables,
  );
}

void main() {
  testWidgets('render restore screen', (WidgetTester tester) async {
    await _loadFonts();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
      (MethodCall call) async => null,
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (MethodCall call) async => 'wifi',
    );
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final Uint8List bytes = _backupBytes();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          backupFileServiceProvider.overrideWithValue(_FakeFiles(bytes)),
          backupRestoreRepositoryProvider.overrideWithValue(_FakeRestore()),
          companyContextProvider.overrideWith(_CompanyContext.new),
        ],
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'Cairo'),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar', 'EG'),
          supportedLocales: const <Locale>[Locale('ar', 'EG')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: RestorePage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/restore-files-390x844.png'),
    );

    await tester.tap(find.text(_FakeFiles.name));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/restore-preview-390x844.png'),
    );
  });
}
