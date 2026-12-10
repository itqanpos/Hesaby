// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// Renders the manual-backup surfaces on a phone-sized frame so the owner can
// review them from a screenshot instead of a diff:
//
//   flutter test test/manual/backup_export_render_manual.dart
//
// PNGs land in test/manual/goldens/.
//
// The widgets are the real ones (SettingsPage, BackupPage, BackupExportPanel,
// AppTheme, Arabic localization). Only the two seams the app normally fills
// from Supabase are replaced: the export repository returns a captured real
// response from company_backup_export(), and the device file service writes to
// memory instead of the filesystem.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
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
import 'package:hesabi/features/backup/data/services/drive/drive_config.dart';
import 'package:hesabi/features/backup/domain/services/drive_link_service.dart';
import 'package:hesabi/features/backup/domain/entities/backup_export.dart';
import 'package:hesabi/features/backup/domain/entities/company_backup.dart';
import 'package:hesabi/features/backup/domain/repositories/backup_export_repository.dart';
import 'package:hesabi/features/backup/domain/services/backup_exception.dart';
import 'package:hesabi/features/backup/presentation/pages/backup_page.dart';
import 'package:hesabi/features/backup/presentation/providers/backup_providers.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/settings/presentation/pages/settings_page.dart';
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
  subscribedUntil: _subscribedUntil,
);

/// An active subscription, so the shell renders its normal state instead of
/// the "read only, renew" banner a lapsed company gets.
final DateTime _subscribedUntil = DateTime.utc(2027, 12, 31);

class _CompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
      );
}

/// The real RPC response, captured from company_backup_export().
class _FixtureRepository implements BackupExportRepository {
  _FixtureRepository({this.fixture = 'export_v1.json', this.error, this.hang = false});

  final String fixture;
  final BackupException? error;
  final bool hang;
  final Completer<void> _never = Completer<void>();

  @override
  Future<CompanyBackup> export({
    required String companyId,
    required String appVersion,
  }) async {
    if (hang) await _never.future;
    if (error != null) throw error!;
    final Map<String, dynamic> raw = jsonDecode(
      File('test/features/backup/fixtures/$fixture').readAsStringSync(),
    ) as Map<String, dynamic>;
    return BackupExport.fromRpc(raw).toCompanyBackup(appVersion: appVersion);
  }
}

class _MemoryFiles implements BackupFileService {
  final List<SavedBackupFile> saved = <SavedBackupFile>[];
  final Map<String, Uint8List> bytesByName = <String, Uint8List>{};
  final Map<String, BackupDriveRecord> driveRecordsBy =
      <String, BackupDriveRecord>{};

  @override
  Future<SavedBackupFile> save({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final SavedBackupFile file = SavedBackupFile(
      fileName: fileName,
      location: '/storage/emulated/0/Download/$fileName',
      byteSize: bytes.length,
      modifiedAt: DateTime(2026, 12, 10, 19, 21),
    );
    saved.add(file);
    bytesByName[fileName] = bytes;
    return file;
  }

  @override
  Future<List<SavedBackupFile>> listLocalFiles() async =>
      saved.reversed.toList();

  @override
  Future<Uint8List?> read(String fileName) async => bytesByName[fileName];

  @override
  Future<Map<String, BackupDriveRecord>> driveRecords() async =>
      Map<String, BackupDriveRecord>.from(driveRecordsBy);

  @override
  Future<void> saveDriveRecord(String fileName, BackupDriveRecord record) async {
    driveRecordsBy[fileName] = record;
  }
}

/// The Drive seam. No Google account is involved: the render harness needs the
/// visible states, and the upload behaviour itself is covered over real HTTP in
/// test/features/backup/drive_upload_test.dart.
class _FakeDrive implements DriveLinkService {
  _FakeDrive({
    this.status = DriveLinkStatus.notLinked,
    this.linkHangs = false,
    this.uploadHangs = false,
    this.uploadError,
  });

  final DriveLinkStatus status;
  final bool linkHangs;
  final bool uploadHangs;
  final DriveLinkException? uploadError;
  final Completer<void> _never = Completer<void>();
  int uploadCalls = 0;

  DriveLinkState get _state => DriveLinkState(
        status: status,
        folderName: status == DriveLinkStatus.linked ? kDriveFolderName : null,
      );

  @override
  Future<DriveLinkState> state() async => _state;

  @override
  Future<DriveLinkState> link() async {
    if (linkHangs) await _never.future;
    return _state;
  }

  @override
  Future<void> unlink() async {}

  @override
  Future<DriveUploadResult> upload({
    required Uint8List bytes,
    required String fileName,
    void Function(int sent, int total)? onProgress,
  }) async {
    uploadCalls++;
    onProgress?.call(bytes.length ~/ 2, bytes.length);
    if (uploadHangs) await _never.future;
    final DriveLinkException? failure = uploadError;
    if (failure != null) throw failure;
    onProgress?.call(bytes.length, bytes.length);
    return DriveUploadResult(
      fileId: 'fake-drive-file-1',
      fileName: fileName,
      webViewLink: 'https://drive.google.com/file/d/fake-drive-file-1/view',
    );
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
    '${Platform.environment['HOME']}/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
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

Widget _app({
  required Widget home,
  BackupExportRepository? repository,
  BackupFileService? files,
  DriveLinkService? drive,
}) {
  return RepaintBoundary(
    key: _shotKey,
    child: ProviderScope(
      overrides: <Override>[
        supabaseClientProvider.overrideWithValue(null),
        networkStatusStreamProvider.overrideWith(
          (Ref ref) => Stream<NetworkStatus>.value(NetworkStatus.online),
        ),
        companyContextProvider.overrideWith(_CompanyContext.new),
        if (repository != null)
          backupExportRepositoryProvider.overrideWithValue(repository),
        if (files != null) backupFileServiceProvider.overrideWithValue(files),
        if (drive != null) driveLinkServiceProvider.overrideWithValue(drive),
        backupAppVersionProvider.overrideWith((Ref ref) async => '1.0.0'),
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

/// Writes the frame at 3x so the text is readable when the picture is viewed
/// on a phone, which is how the owner reviews it.
Future<void> _shoot(WidgetTester tester, String name) async {
  final RenderRepaintBoundary boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_shotKey));
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
    final ByteData? bytes =
        await image.toByteData(format: ui.ImageByteFormat.png);
    final File out = File('test/manual/goldens/$name.png');
    out.parent.createSync(recursive: true);
    out.writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('settings tile', (WidgetTester tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(home: const SettingsPage()));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -392));
    await tester.pumpAndSettle();
    await _shoot(tester, '01_settings_backup_tile');
  });

  testWidgets('backup page, nothing on the device yet', (WidgetTester tester) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(home: const BackupPage(), repository: _FixtureRepository(), files: _MemoryFiles()),
    );
    await tester.pumpAndSettle();
    await _shoot(tester, '02_backup_empty');
  });

  testWidgets('export in progress', (WidgetTester tester) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(
        home: const BackupPage(),
        repository: _FixtureRepository(hang: true),
        files: _MemoryFiles(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pump(const Duration(milliseconds: 400));
    await _shoot(tester, '03_export_in_progress');
  });

  testWidgets('export finished, owner: file name and row count', (WidgetTester tester) async {
    _phone(tester);
    final _MemoryFiles files = _MemoryFiles();
    await tester.pumpWidget(
      _app(home: const BackupPage(), repository: _FixtureRepository(), files: files),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pumpAndSettle();
    await _shoot(tester, '04_export_done');
  });

  testWidgets('admin export: the banner naming what a role kept out',
      (WidgetTester tester) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(
        home: const BackupPage(),
        repository: _FixtureRepository(fixture: 'export_v1_admin_gap.json'),
        files: _MemoryFiles(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pumpAndSettle();
    // Let the confirmation snackbar go so the banner is unobstructed.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await _shoot(tester, '05_partial_gaps');
  });

  testWidgets('admin export: the included-groups card stops claiming a gap',
      (WidgetTester tester) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(
        home: const BackupPage(),
        repository: _FixtureRepository(fixture: 'export_v1_admin_gap.json'),
        files: _MemoryFiles(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -420));
    await tester.pumpAndSettle();
    await _shoot(tester, '07_partial_included_card');
  });

  testWidgets('the server refuses a cashier', (WidgetTester tester) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(
        home: const BackupPage(),
        repository: _FixtureRepository(
          error: const BackupException(
            BackupFailureType.notAuthorized,
            'النسخة دي لمالك الشركة أو الأدمن بس.',
          ),
        ),
        files: _MemoryFiles(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await _shoot(tester, '06_refused');
  });

  testWidgets('drive card, available to connect', (WidgetTester tester) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(
        home: const BackupPage(),
        repository: _FixtureRepository(),
        files: _MemoryFiles(),
        drive: _FakeDrive(),
      ),
    );
    await tester.pumpAndSettle();
    await _shoot(tester, '08_drive_available');
  });

  testWidgets('drive connect step, waiting for the approval in Google',
      (WidgetTester tester) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(
        home: const BackupPage(),
        repository: _FixtureRepository(),
        files: _MemoryFiles(),
        drive: _FakeDrive(linkHangs: true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('ربط Google Drive'));
    await tester.pump(const Duration(milliseconds: 400));
    await _shoot(tester, '09_drive_connect');
  });

  testWidgets('drive upload in progress after the local save',
      (WidgetTester tester) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(
        home: const BackupPage(),
        repository: _FixtureRepository(),
        files: _MemoryFiles(),
        drive: _FakeDrive(status: DriveLinkStatus.linked, uploadHangs: true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pump(const Duration(milliseconds: 600));
    await _shoot(tester, '10_drive_uploading');
  });

  testWidgets('drive upload finished, the file says where it is',
      (WidgetTester tester) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(
        home: const BackupPage(),
        repository: _FixtureRepository(),
        files: _MemoryFiles(),
        drive: _FakeDrive(status: DriveLinkStatus.linked),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -520));
    await tester.pumpAndSettle();
    await _shoot(tester, '11_drive_done');
  });

  testWidgets('drive upload failed, the local copy is still there',
      (WidgetTester tester) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(
        home: const BackupPage(),
        repository: _FixtureRepository(),
        files: _MemoryFiles(),
        drive: _FakeDrive(
          status: DriveLinkStatus.linked,
          uploadError: const DriveLinkException('الشبكة قطعت في نص الرفع.'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await _shoot(tester, '12_drive_failed');
  });
}
