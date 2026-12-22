// test/features/backup/backup_export_panel_test.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/backup/data/services/backup_file_service_base.dart';
import 'package:hesabi/features/backup/domain/entities/backup_export.dart';
import 'package:hesabi/features/backup/domain/entities/company_backup.dart';
import 'package:hesabi/features/backup/domain/repositories/backup_export_repository.dart';
import 'package:hesabi/features/backup/domain/services/backup_exception.dart';
import 'package:hesabi/features/backup/domain/services/drive_link_service.dart';
import 'package:hesabi/features/backup/data/services/drive/drive_config.dart';
import 'package:hesabi/features/backup/presentation/providers/backup_providers.dart';
import 'package:hesabi/features/backup/presentation/widgets/backup_export_panel.dart';
import 'package:hesabi/shared/widgets/app_button.dart';

Map<String, dynamic> _fixtureOf(String name) {
  final String raw =
      File('test/features/backup/fixtures/$name').readAsStringSync();
  return jsonDecode(raw) as Map<String, dynamic>;
}

CompanyBackup _backup({String fixture = 'export_v1.json'}) =>
    BackupExport.fromRpc(_fixtureOf(fixture)).toCompanyBackup(appVersion: 'test');

/// Records what the page asked to write instead of touching a disk.
class _FakeFileService implements BackupFileService {
  _FakeFileService({this.failOnSave = false});

  final bool failOnSave;
  final List<SavedBackupFile> saved = <SavedBackupFile>[];
  final Map<String, BackupDriveRecord> records = <String, BackupDriveRecord>{};

  @override
  Future<Uint8List?> read(String fileName) async => null;

  @override
  Future<Map<String, BackupDriveRecord>> driveRecords() async =>
      Map<String, BackupDriveRecord>.from(records);

  @override
  Future<void> saveDriveRecord(String fileName, BackupDriveRecord record) async {
    records[fileName] = record;
  }

  @override
  Future<SavedBackupFile> save({
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (failOnSave) {
      throw StateError('disk is full');
    }
    final SavedBackupFile file = SavedBackupFile(
      fileName: fileName,
      location: '/tmp/backups',
      byteSize: bytes.length,
      modifiedAt: DateTime.utc(2026, 12, 10, 17, 16),
    );
    saved.add(file);
    return file;
  }

  @override
  Future<List<SavedBackupFile>> listLocalFiles() async =>
      saved.reversed.toList();
}

class _FakeExportRepository implements BackupExportRepository {
  _FakeExportRepository({this.error, this.fixture = 'export_v1.json'});

  final BackupException? error;
  final String fixture;
  int calls = 0;

  @override
  Future<CompanyBackup> export({
    required String companyId,
    required String appVersion,
  }) async {
    calls++;
    if (error != null) throw error!;
    return _backup(fixture: fixture);
  }
}

class _FakeDrive implements DriveLinkService {
  _FakeDrive({
    this.status = DriveLinkStatus.notConfigured,
    this.message,
    this.uploadError,
    this.hangLink = false,
  });

  DriveLinkStatus status;
  String? message;
  final DriveLinkException? uploadError;
  final bool hangLink;
  int uploads = 0;
  int links = 0;
  final List<int> progress = <int>[];

  @override
  Future<DriveLinkState> state() async =>
      DriveLinkState(status: status, message: message);

  @override
  Future<DriveLinkState> link() async {
    links++;
    if (hangLink) await Completer<void>().future;
    status = DriveLinkStatus.linked;
    return DriveLinkState(status: status, folderName: kDriveFolderName);
  }

  @override
  Future<void> unlink() async {
    status = DriveLinkStatus.notLinked;
  }

  @override
  Future<DriveUploadResult> upload({
    required Uint8List bytes,
    required String fileName,
    void Function(int sent, int total)? onProgress,
  }) async {
    uploads++;
    onProgress?.call(bytes.length ~/ 2, bytes.length);
    onProgress?.call(bytes.length, bytes.length);
    progress.add(bytes.length);
    if (uploadError != null) throw uploadError!;
    return DriveUploadResult(
      fileId: 'drive-file-1',
      fileName: fileName,
      webViewLink: 'https://drive.google.com/file/d/drive-file-1/view',
    );
  }
}

Future<void> _pump(
  WidgetTester tester, {
  required BackupExportRepository repository,
  required BackupFileService files,
  DriveLinkService? drive,
  bool driveThrows = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        backupExportRepositoryProvider.overrideWithValue(repository),
        backupFileServiceProvider.overrideWithValue(files),
        if (driveThrows)
          driveLinkServiceProvider.overrideWith(
            (Ref ref) => throw StateError('no build configuration'),
          )
        else
          driveLinkServiceProvider.overrideWithValue(drive ?? _FakeDrive()),
        backupAppVersionProvider.overrideWith((Ref ref) async => 'test'),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: BackupExportPanel(
            companyId: '11111111-1111-1111-1111-111111111111',
            companyName: 'شركة محمد',
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('writes the file on the device and reports the row count',
      (WidgetTester tester) async {
    final _FakeFileService files = _FakeFileService();
    final _FakeExportRepository repository = _FakeExportRepository();

    await _pump(tester, repository: repository, files: files);

    expect(find.text('مفيش نسخة على الجهاز لحد الآن.'), findsOneWidget);

    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pumpAndSettle();

    expect(repository.calls, 1);
    expect(files.saved, hasLength(1));
    expect(files.saved.single.fileName, startsWith('hesaby-11111111-'));
    expect(files.saved.single.byteSize, greaterThan(0));
    expect(find.textContaining('اتعملت النسخة'), findsOneWidget);

    // البانر بيختفي لوحده بعد 3 ثواني: بنقدّم الساعة عشان ما يفضلش مؤقت معلّق
    // بعد ما الشجرة تتقفل (ده اللي كان بيوقّع التيستات).
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('names the tables a role kept out, from the real admin export',
      (WidgetTester tester) async {
    await _pump(
      tester,
      repository: _FakeExportRepository(fixture: 'export_v1_admin_gap.json'),
      files: _FakeFileService(),
    );

    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pumpAndSettle();

    // The gap banner names what this admin could not export, in Arabic, and
    // says why. An owner export has no such banner (see the test below).
    expect(find.textContaining('ناقصها حاجات'), findsOneWidget);
    expect(find.textContaining('الموظفون'), findsWidgets);
    expect(find.textContaining('الرواتب'), findsWidgets);
    expect(find.textContaining('مالك الشركة بس'), findsOneWidget);
    expect(find.textContaining('stock_counts'), findsOneWidget);

    // البانر بيختفي لوحده بعد 3 ثواني: بنقدّم الساعة عشان ما يفضلش مؤقت معلّق
    // بعد ما الشجرة تتقفل (ده اللي كان بيوقّع التيستات).
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('an owner export names only the table the registry does not know',
      (WidgetTester tester) async {
    await _pump(
      tester,
      repository: _FakeExportRepository(),
      files: _FakeFileService(),
    );

    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pumpAndSettle();

    expect(find.textContaining('stock_counts'), findsOneWidget);
    expect(find.textContaining('مالك الشركة بس'), findsNothing);

    // البانر بيختفي لوحده بعد 3 ثواني: بنقدّم الساعة عشان ما يفضلش مؤقت معلّق
    // بعد ما الشجرة تتقفل (ده اللي كان بيوقّع التيستات).
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('shows a refusal from the server instead of a file',
      (WidgetTester tester) async {
    final _FakeFileService files = _FakeFileService();

    await _pump(
      tester,
      repository: _FakeExportRepository(
        error: const BackupException(
          BackupFailureType.notAuthorized,
          'النسخة دي لمالك الشركة أو الأدمن بس.',
        ),
      ),
      files: files,
    );

    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pumpAndSettle();

    // الرسالة بتظهر في مكانين بقصد: بانر جوه الصفحة، وبانر الرسايل فوق عشان
    // المستخدم اللي داس الزرار تحت ما يفوّتش الخطأ. بنختبر الاتنين صريح.
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.textContaining('مالك الشركة أو الأدمن'),
      ),
      findsOneWidget,
    );
    expect(find.byType(MaterialBanner), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(MaterialBanner),
        matching: find.textContaining('مالك الشركة أو الأدمن'),
      ),
      findsOneWidget,
    );
    expect(files.saved, isEmpty);

    // البانر بيختفي لوحده بعد 3 ثواني: بنقدّم الساعة عشان ما يفضلش مؤقت معلّق
    // بعد ما الشجرة تتقفل (ده اللي كان بيوقّع التيستات).
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a write failure is reported and no file is claimed',
      (WidgetTester tester) async {
    await _pump(
      tester,
      repository: _FakeExportRepository(),
      files: _FakeFileService(failOnSave: true),
    );

    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pumpAndSettle();

    // البانر جوه الصفحة بنص الخطأ بالظبط.
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.textContaining('النسخة ما اتعملتش'),
      ),
      findsOneWidget,
    );
    // وبانر الرسايل فوق موجود بنفس النص، مش نص مختلف.
    expect(find.byType(MaterialBanner), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(MaterialBanner),
        matching: find.textContaining('النسخة ما اتعملتش'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('اتعملت النسخة'), findsNothing);

    // البانر بيختفي لوحده بعد 3 ثواني: بنقدّم الساعة عشان ما يفضلش مؤقت معلّق
    // بعد ما الشجرة تتقفل (ده اللي كان بيوقّع التيستات).
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Drive is shown as not available, not as a working button',
      (WidgetTester tester) async {
    await _pump(
      tester,
      repository: _FakeExportRepository(),
      files: _FakeFileService(),
      drive: _FakeDrive(
        status: DriveLinkStatus.notConfigured,
        message: 'مفيش معرّف تطبيق من Google في النسخة دي.',
      ),
    );

    expect(find.text('مش متاح دلوقتي'), findsOneWidget);
    expect(find.textContaining('مفيش معرّف تطبيق'), findsOneWidget);
    expect(find.text('ربط Google Drive'), findsNothing);
  });

  testWidgets('the connect step shows the waiting state while Google asks',
      (WidgetTester tester) async {
    final _FakeDrive drive = _FakeDrive(
      status: DriveLinkStatus.notLinked,
      hangLink: true,
    );

    await _pump(
      tester,
      repository: _FakeExportRepository(),
      files: _FakeFileService(),
      drive: drive,
    );

    await tester.tap(find.text('ربط Google Drive'));
    await tester.pump();

    expect(drive.links, 1);
    expect(find.textContaining('المتصفح فتح'), findsOneWidget);
  });

  testWidgets('a connected Drive uploads the new backup and records it',
      (WidgetTester tester) async {
    final _FakeDrive drive = _FakeDrive(status: DriveLinkStatus.linked);
    final _FakeFileService files = _FakeFileService();

    await _pump(
      tester,
      repository: _FakeExportRepository(),
      files: files,
      drive: drive,
    );

    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pumpAndSettle();

    expect(drive.uploads, 1);
    expect(files.saved, hasLength(1));
    expect(files.records.keys, <String>[files.saved.single.fileName]);
    expect(find.textContaining('على جهازك و Google Drive'), findsOneWidget);

    // البانر بيختفي لوحده بعد 3 ثواني: بنقدّم الساعة عشان ما يفضلش مؤقت معلّق
    // بعد ما الشجرة تتقفل (ده اللي كان بيوقّع التيستات).
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a failed upload keeps the local file and offers a retry',
      (WidgetTester tester) async {
    final _FakeDrive drive = _FakeDrive(
      status: DriveLinkStatus.linked,
      uploadError: const DriveLinkException('Drive رفض الرفع (403).'),
    );
    final _FakeFileService files = _FakeFileService();

    await _pump(
      tester,
      repository: _FakeExportRepository(),
      files: files,
      drive: drive,
    );

    await tester.tap(find.text('إنشاء نسخة الآن'));
    await tester.pumpAndSettle();

    // The file is written and kept; only the upload failed.
    expect(files.saved, hasLength(1));
    expect(files.records, isEmpty);
    expect(find.textContaining('النسخة اتحفظت على جهازك'), findsOneWidget);
    expect(find.text('جرّب الرفع على Drive تاني'), findsOneWidget);

    // البانر بيختفي لوحده بعد 3 ثواني: بنقدّم الساعة عشان ما يفضلش مؤقت معلّق
    // بعد ما الشجرة تتقفل (ده اللي كان بيوقّع التيستات).
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a Drive configuration that cannot even be built leaves the page usable',
      (WidgetTester tester) async {
    final _FakeFileService files = _FakeFileService();
    final _FakeExportRepository repository = _FakeExportRepository();

    // This is what a release build did when the build-time configuration was
    // read the wrong way: the provider threw, and the page fell back to saying
    // Drive is not available.
    await _pump(
      tester,
      repository: repository,
      files: files,
      driveThrows: true,
    );

    expect(find.text('إنشاء نسخة الآن'), findsOneWidget);
    expect(
      find.text('النسخ على Google Drive مش متنفذ في النسخة دي.'),
      findsOneWidget,
    );
  });

  testWidgets('no restore control exists on this page',
      (WidgetTester tester) async {
    await _pump(
      tester,
      repository: _FakeExportRepository(),
      files: _FakeFileService(),
    );

    expect(
      find.byWidgetPredicate(
        (Widget widget) =>
            widget is AppButton && widget.label.contains('استرجاع'),
      ),
      findsNothing,
    );
  });
}
