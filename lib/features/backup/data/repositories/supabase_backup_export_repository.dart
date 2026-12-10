// lib/features/backup/data/repositories/supabase_backup_export_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../domain/entities/backup_export.dart';
import '../../domain/entities/company_backup.dart';
import '../../domain/repositories/backup_export_repository.dart';
import '../../domain/services/backup_exception.dart';

/// Calls `company_backup_export(uuid)`, which builds the whole company payload
/// in one statement on the server.
///
/// The app only ever passes its own company id; the function re-checks the
/// caller's role on the server side.
class SupabaseBackupExportRepository implements BackupExportRepository {
  const SupabaseBackupExportRepository(this._client);

  final supabase.SupabaseClient? _client;

  @override
  Future<CompanyBackup> export({
    required String companyId,
    required String appVersion,
  }) async {
    final supabase.SupabaseClient? client = _client;
    if (client == null) {
      throw const BackupException(
        BackupFailureType.serverUnavailable,
        'مش قادر أوصل للسيرفر: إعدادات النسخة دي ناقصة.',
      );
    }

    final dynamic result;
    try {
      result = await client.rpc(
        'company_backup_export',
        params: <String, dynamic>{'p_company_id': companyId},
      );
    } on supabase.PostgrestException catch (error) {
      // 42501 is what the function raises for a caller who is not owner or
      // admin. Everything else is reported as a server problem.
      if (error.code == '42501') {
        throw const BackupException(
          BackupFailureType.notAuthorized,
          'النسخة دي لمالك الشركة أو الأدمن بس.',
        );
      }
      throw BackupException(
        BackupFailureType.serverUnavailable,
        'النسخة ما اتعملتش: ${error.message}',
      );
    } catch (error) {
      throw BackupException(
        BackupFailureType.serverUnavailable,
        'النسخة ما اتعملتش: $error',
      );
    }

    if (result is! Map) {
      throw const BackupException(
        BackupFailureType.serverUnavailable,
        'السيرفر رجّع رد مش متوقع.',
      );
    }

    try {
      return BackupExport.fromRpc(Map<String, dynamic>.from(result))
          .toCompanyBackup(appVersion: appVersion);
    } on FormatException catch (error) {
      throw BackupException(
        BackupFailureType.serverUnavailable,
        'السيرفر رجّع رد مش متوقع: ${error.message}',
      );
    }
  }
}
