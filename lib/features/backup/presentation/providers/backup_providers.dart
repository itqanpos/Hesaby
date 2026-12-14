// lib/features/backup/presentation/providers/backup_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/version/app_version_text.dart';
import '../../data/repositories/supabase_backup_export_repository.dart';
import '../../data/repositories/supabase_backup_restore_repository.dart';
import '../../data/services/backup_file_service.dart';
import '../../data/services/drive/drive_api.dart';
import '../../data/services/drive/drive_auth_platform.dart';
import '../../data/services/drive/drive_config.dart';
import '../../data/services/drive/drive_link_service_impl.dart';
import '../../data/services/drive/drive_token_store.dart';
import '../../domain/repositories/backup_export_repository.dart';
import '../../domain/repositories/backup_restore_repository.dart';
import '../../domain/services/drive_link_service.dart';

/// Builds a backup for the signed-in company.
final Provider<BackupExportRepository> backupExportRepositoryProvider =
    Provider<BackupExportRepository>((Ref ref) {
  final supabase.SupabaseClient? client = ref.watch(supabaseClientProvider);
  return SupabaseBackupExportRepository(client);
});

/// استرجاع نسخة على نفس الشركة: معاينة قراءة بس، وبعدها استرجاع في معاملة
/// واحدة على السيرفر.
final Provider<BackupRestoreRepository> backupRestoreRepositoryProvider =
    Provider<BackupRestoreRepository>((Ref ref) {
  final supabase.SupabaseClient? client = ref.watch(supabaseClientProvider);
  return SupabaseBackupRestoreRepository(client);
});

/// Device file access. Overridden in tests with an in-memory implementation.
final Provider<BackupFileService> backupFileServiceProvider =
    Provider<BackupFileService>((Ref ref) => createBackupFileService());

/// Google OAuth client for this build, from `--dart-define`.
final Provider<DriveConfig> driveConfigProvider =
    Provider<DriveConfig>((Ref ref) => DriveConfig.fromEnvironment());

/// Refresh tokens live in the OS keychain, never in preferences or a file.
final Provider<DriveTokenStore> driveTokenStoreProvider =
    Provider<DriveTokenStore>((Ref ref) => const SecureDriveTokenStore());

/// One HTTP client for the Drive calls, closed with the provider scope.
final Provider<http.Client> driveHttpClientProvider =
    Provider<http.Client>((Ref ref) {
  final http.Client client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// The user's own Drive. Upload only, `drive.file` scope.
final Provider<DriveLinkService> driveLinkServiceProvider =
    Provider<DriveLinkService>((Ref ref) {
  final DriveConfig config = ref.watch(driveConfigProvider);
  final http.Client client = ref.watch(driveHttpClientProvider);
  return GoogleDriveLinkService(
    config: config,
    auth: createDriveAuth(
      config: config,
      store: ref.watch(driveTokenStoreProvider),
      client: client,
    ),
    api: DriveApi(client: client),
  );
});

/// The build the file was written by, so a backup can be traced back to an app
/// version. Same source as the version line in settings.
final FutureProvider<String> backupAppVersionProvider =
    FutureProvider<String>((Ref ref) async {
  try {
    final String version = await readAppVersion();
    return version.isEmpty ? 'unknown' : version;
  } catch (_) {
    return 'unknown';
  }
});
