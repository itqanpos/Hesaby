// رندر شاشة «استرجاع نسخة» على الويندوز — للفحص البصري فقط.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/backup/data/services/backup_file_service_base.dart';
import 'package:hesabi/features/backup/presentation/pages/restore_page.dart';
import 'package:hesabi/features/backup/presentation/providers/backup_providers.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';

class _PreviewAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _FakeCompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        currentCompany: Company(
          id: 'co1',
          name: 'شركة اختبار — Instinct',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          subscriptionStatus: 'active',
          subscribedUntil: DateTime(2027, 6, 1),
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
}

class _FakeFileService implements BackupFileService {
  @override
  Future<SavedBackupFile> save({
    required String fileName,
    required Uint8List bytes,
  }) async =>
      SavedBackupFile(fileName: fileName, location: '/downloads', byteSize: 0);

  @override
  Future<List<SavedBackupFile>> listLocalFiles() async => <SavedBackupFile>[
        SavedBackupFile(
          fileName: 'hesaby-co1-2026-12-17.hesaby',
          location: '/downloads',
          byteSize: 184320,
          modifiedAt: DateTime(2026, 12, 17, 22, 40),
        ),
        SavedBackupFile(
          fileName: 'hesaby-co1-2026-12-15.hesaby',
          location: '/downloads',
          byteSize: 176128,
          modifiedAt: DateTime(2026, 12, 15, 9, 5),
        ),
        SavedBackupFile(
          fileName: 'hesaby-co1-2026-12-10.hesaby',
          location: '/downloads',
          byteSize: 168960,
          modifiedAt: DateTime(2026, 12, 10, 18, 30),
        ),
      ];

  @override
  Future<Uint8List?> read(String fileName) async => null;

  @override
  Future<Map<String, BackupDriveRecord>> driveRecords() async =>
      const <String, BackupDriveRecord>{};

  @override
  Future<void> saveDriveRecord(String fileName, BackupDriveRecord record) async {}
}

void main() {
  testWidgets('preview restore desktop', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 768);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await (FontLoader('Cairo')
            ..addFont(File('assets/fonts/Cairo-Regular.ttf')
                .readAsBytes()
                .then(ByteData.sublistView))
            ..addFont(File('assets/fonts/Cairo-Bold.ttf')
                .readAsBytes()
                .then(ByteData.sublistView)))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf')
                .readAsBytes()
                .then(ByteData.sublistView)))
          .load();
    });

    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: <Override>[
          authProvider.overrideWith(_PreviewAuth.new),
          networkStatusStreamProvider
              .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
          companyContextProvider.overrideWith(_FakeCompanyContext.new),
          backupFileServiceProvider.overrideWithValue(_FakeFileService()),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          debugShowCheckedModeBanner: false,
          // الثيم الحقيقي بتاع التطبيق، مش ثيم مبني بالإيد: المعاينة لازم
          // تشوف نفس الألوان والمقاسات اللي المستخدم بيشوفها.
          theme: AppTheme.light().copyWith(
            textTheme: AppTheme.light().textTheme.apply(fontFamily: 'Cairo'),
          ),
          home: const RestorePage(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage();
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/downloads/restore-desktop-real.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    debugDefaultTargetPlatformOverride = null;
  });
}
