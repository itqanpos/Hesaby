// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// Renders the real import screens so the owner can approve them from a
// picture instead of a diff:
//
//   flutter test test/manual/product_import_render_manual.dart
//
// PNGs land in /downloads/.
//
// The widgets are the real ones (BackupPage, ProductImportPage, AppShell,
// AppTheme, Arabic localization). Only the seams the app normally fills from
// Supabase are replaced: the file picker returns a CSV built here, the company
// data comes from fixed lists, and the executor is never called because the
// flow stops at the confirm screen.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/core/network/supabase_client_provider.dart';
import 'package:hesabi/features/backup/data/services/backup_file_service_base.dart';
import 'package:hesabi/features/backup/domain/entities/backup_export.dart';
import 'package:hesabi/features/backup/domain/entities/company_backup.dart';
import 'package:hesabi/features/backup/domain/repositories/backup_export_repository.dart';
import 'package:hesabi/features/backup/domain/services/drive_link_service.dart';
import 'package:hesabi/features/backup/presentation/pages/backup_page.dart';
import 'package:hesabi/features/backup/presentation/providers/backup_providers.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/product_import/data/product_import_executor.dart';
import 'package:hesabi/features/product_import/data/services/table_file_reader.dart';
import 'package:hesabi/features/product_import/domain/entities/import_plan.dart';
import 'package:hesabi/features/product_import/presentation/pages/product_import_page.dart';
import 'package:hesabi/features/product_import/presentation/providers/product_import_providers.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/warehouse_transfer/domain/entities/warehouse_option.dart';
import 'package:hesabi/l10n/app_localizations.dart';

final Company _company = Company(
  id: '11111111-1111-1111-1111-111111111111',
  name: 'شركة محمد',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
  subscriptionStatus: 'active',
  subscribedUntil: DateTime.utc(2027, 12, 31),
);

final Branch _branch = Branch(
  id: 'b1',
  companyId: _company.id,
  name: 'المحل الرئيسي',
  isActive: true,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

class _CompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
        branches: <Branch>[_branch],
        currentBranch: _branch,
      );
}

Product _product(String id, String name, String? barcode) {
  return Product(
    id: id,
    companyId: _company.id,
    defaultUnitId: 'u1',
    name: name,
    costPrice: 20,
    sellingPrice: 25,
    isActive: true,
    barcode: barcode,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

Unit _unit(String id, String name) {
  return Unit(
    id: id,
    companyId: _company.id,
    name: name,
    isActive: true,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

/// ملف محل زي اللي بيتعمل في Excel: أسماء عربية بمسافات، أسعار بعشريات،
/// باركود مكرر، سعر فاضي، سعر مش رقم، اسم مكرر، ووحدة لسه مش موجودة.
const String _shopCsv = 'الاسم,الوحدة,سعر البيع,التكلفة,الباركود,الكمية\n'
    'شاي العروسة,قطعة,25.50,20,6221031,48\n'
    'سكر,كيلو,18,15,,20\n'
    'زيت عافية 1 لتر,زجاجة,65,58,6221045,12\n'
    'نسكافيه,علبة,45,38,6221052,\n'
    'مكرونة,كيس,12.50,9,6221066,60\n'
    'بهارات مشكلة,قطعة,30,25,6221031,5\n'
    'شيبسي,كيس,,6,,40\n'
    'صلصة,زجاجة,أربعة وعشرين,20,,24\n'
    'سكر,كيلو,19,15,,10\n'
    'دقيق,كيس,22,18,,30\n';

class _FakePicker implements ImportFilePicker {
  @override
  Future<ImportFile?> pick() async => ImportFile(
        name: 'أصناف المحل.csv',
        bytes: Uint8List.fromList(utf8.encode(_shopCsv)),
      );
}

class _FakeExecutor implements ProductImportExecutor {
  @override
  Future<ImportExecutionResult> execute({
    required String companyId,
    required String branchId,
    required String? warehouseId,
    required ImportPlan plan,
    required List<Unit> existingUnits,
    required String fileName,
    void Function(int done, int total)? onProgress,
  }) async {
    throw UnimplementedError('الهارنس بيقف عند شاشة التأكيد');
  }
}

/// النسخة الاحتياطية على الجهاز: مفيش ملفات، مفيش Drive، مفيش سيرفر.
class _EmptyBackup implements BackupExportRepository {
  @override
  Future<CompanyBackup> export({
    required String companyId,
    required String appVersion,
  }) async {
    throw UnimplementedError();
  }
}

class _NoFiles implements BackupFileService {
  @override
  Future<SavedBackupFile> save({
    required String fileName,
    required Uint8List bytes,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<List<SavedBackupFile>> listLocalFiles() async =>
      const <SavedBackupFile>[];

  @override
  Future<Uint8List?> read(String fileName) async => null;

  @override
  Future<Map<String, BackupDriveRecord>> driveRecords() async =>
      const <String, BackupDriveRecord>{};

  @override
  Future<void> saveDriveRecord(
    String fileName,
    BackupDriveRecord record,
  ) async {}
}

class _NoDrive implements DriveLinkService {
  @override
  Future<DriveLinkState> state() async =>
      const DriveLinkState(status: DriveLinkStatus.notConfigured);

  @override
  Future<DriveLinkState> link() async =>
      const DriveLinkState(status: DriveLinkStatus.notConfigured);

  @override
  Future<void> unlink() async {}

  @override
  Future<DriveUploadResult> upload({
    required Uint8List bytes,
    required String fileName,
    void Function(int sent, int total)? onProgress,
  }) async {
    throw UnimplementedError();
  }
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
      file.readAsBytes().then((Uint8List bytes) => ByteData.sublistView(bytes)),
    );
  }
  await cairo.load();

  final List<String> iconCandidates = <String>[
    'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
    '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ];
  final File icons = iconCandidates
      .map(File.new)
      .firstWhere((File f) => f.existsSync(), orElse: () => File(''));
  if (icons.path.isNotEmpty) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List bytes) => ByteData.sublistView(bytes)),
    );
    await materialIcons.load();
  }
}

const ValueKey<String> _shotKey = ValueKey<String>('shot');

Widget _app(Widget home) {
  return RepaintBoundary(
    key: _shotKey,
    child: ProviderScope(
      overrides: <Override>[
        supabaseClientProvider.overrideWithValue(null),
        networkStatusStreamProvider.overrideWith(
          (Ref ref) => Stream<NetworkStatus>.value(NetworkStatus.online),
        ),
        companyContextProvider.overrideWith(_CompanyContext.new),
        backupExportRepositoryProvider.overrideWithValue(_EmptyBackup()),
        backupFileServiceProvider.overrideWithValue(_NoFiles()),
        driveLinkServiceProvider.overrideWithValue(_NoDrive()),
        backupAppVersionProvider.overrideWith((Ref ref) async => '1.0.0'),
        importFilePickerProvider.overrideWithValue(_FakePicker()),
        productImportExecutorProvider.overrideWithValue(_FakeExecutor()),
        importExistingProductsProvider.overrideWith(
          (Ref ref, String companyId) async => <Product>[
            _product('p1', 'شاي العروسة', '6221031'),
            _product('p2', 'مكرونة', '6221066'),
            _product('p3', 'جبنة رومي', '6222001'),
          ],
        ),
        importUnitsProvider.overrideWith(
          (Ref ref, String companyId) async => <Unit>[
            _unit('u1', 'قطعة'),
            _unit('u2', 'كيلو'),
            _unit('u3', 'علبة'),
            _unit('u4', 'كيس'),
          ],
        ),
        importWarehousesProvider.overrideWith(
          (Ref ref, String companyId) async => const <WarehouseOption>[
            WarehouseOption(
              id: 'w1',
              name: 'المخزن الرئيسي',
              kind: 'main',
              branchId: 'b1',
            ),
          ],
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<Object>>[
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: home,
      ),
    ),
  );
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

void _desktop(WidgetTester tester) {
  tester.view.physicalSize = const Size(1366, 768);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _shoot(WidgetTester tester, String name, double pixelRatio) async {
  final RenderRepaintBoundary boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_shotKey));
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
    final ByteData? bytes =
        await image.toByteData(format: ui.ImageByteFormat.png);
    final File out = File('/downloads/$name.png');
    out.parent.createSync(recursive: true);
    out.writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

/// بيرجّع القائمة لأولها، عشان الصورة تبدأ من فوق زي ما المستخدم بيشوفها.
Future<void> _scrollToTop(WidgetTester tester) async {
  final ScrollableState state =
      tester.state<ScrollableState>(find.byType(Scrollable).first);
  state.position.jumpTo(0);
  await tester.pumpAndSettle();
}

/// بيدوس «التالي» في الخطوة الحالية.
Future<void> _next(WidgetTester tester) async {
  final Finder next = find.text('التالي');
  expect(next, findsOneWidget);
  await tester.scrollUntilVisible(
    next,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(next);
  await tester.pumpAndSettle();
  await _scrollToTop(tester);
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('backup page with the import section — phone', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(const BackupPage()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('استيراد أصناف من ملف'),
      260,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await _shoot(tester, 'product-import-1-backup-phone', 3);
  });

  testWidgets('import flow — phone', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(const ProductImportPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('اختيار ملف'));
    await tester.pumpAndSettle();
    expect(find.text('ربط الأعمدة'), findsOneWidget);
    await _shoot(tester, 'product-import-2-mapping-phone', 3);

    await _next(tester);
    expect(find.text('معاينة الاستيراد'), findsOneWidget);
    await _shoot(tester, 'product-import-3-preview-phone', 3);

    await _next(tester);
    expect(find.text('تأكيد الاستيراد'), findsOneWidget);
    await _shoot(tester, 'product-import-4-confirm-phone', 3);
  });

  testWidgets('backup page with the import section — desktop', (tester) async {
    _desktop(tester);
    await tester.pumpWidget(_app(const BackupPage()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('استيراد أصناف من ملف'),
      260,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await _shoot(tester, 'product-import-5-backup-desktop', 1);
  });

  testWidgets('import flow — desktop', (tester) async {
    _desktop(tester);
    await tester.pumpWidget(_app(const ProductImportPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('اختيار ملف'));
    await tester.pumpAndSettle();
    await _shoot(tester, 'product-import-6-mapping-desktop', 1);

    await _next(tester);
    await _shoot(tester, 'product-import-7-preview-desktop', 1);

    await _next(tester);
    await _shoot(tester, 'product-import-8-confirm-desktop', 1);
  });
}
