// lib/features/backup/data/repositories/supabase_backup_restore_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../domain/repositories/backup_restore_repository.dart';
import '../../domain/services/backup_exception.dart';

/// Calls `company_backup_restore_preview` and `company_backup_restore`.
///
/// The app only ever passes its own company id; both functions re-check the
/// caller is the owner on the server side, and the restore itself runs in one
/// transaction so a failure leaves the company untouched.
class SupabaseBackupRestoreRepository implements BackupRestoreRepository {
  const SupabaseBackupRestoreRepository(this._client);

  final supabase.SupabaseClient? _client;

  supabase.SupabaseClient get _requireClient {
    final supabase.SupabaseClient? client = _client;
    if (client == null) {
      throw const BackupException(
        BackupFailureType.serverUnavailable,
        'مش قادر أوصل للسيرفر: إعدادات النسخة دي ناقصة.',
      );
    }
    return client;
  }

  @override
  Future<RestorePreview> preview({
    required String companyId,
    required Map<String, dynamic> manifest,
  }) async {
    final dynamic result;
    try {
      result = await _requireClient.rpc(
        'company_backup_restore_preview',
        params: <String, dynamic>{
          'p_company_id': companyId,
          // الـmanifest بس: الملف كامل بيتبعت مرة واحدة وقت الاسترجاع.
          'p_payload': <String, dynamic>{'manifest': manifest},
        },
      );
    } on supabase.PostgrestException catch (error) {
      throw _mapError(error);
    }
    return _parse(result);
  }

  @override
  Future<RestoreResult> restore({
    required String companyId,
    required Map<String, dynamic> payload,
  }) async {
    final dynamic result;
    try {
      result = await _requireClient.rpc(
        'company_backup_restore',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_payload': payload,
        },
      );
    } on supabase.PostgrestException catch (error) {
      throw _mapError(error);
    }
    return _parseResult(result);
  }

  RestoreResult _parseResult(dynamic result) {
    if (result is! Map) return const RestoreResult(rowsInserted: 0);
    int total = 0;
    final Object? inserted = result['inserted'];
    if (inserted is Map) {
      for (final Object? value in inserted.values) {
        if (value is num) total += value.toInt();
      }
    }
    final Object? extra = result['extra_tables_in_file'];
    return RestoreResult(
      rowsInserted: total,
      extraTablesInFile: extra is List
          ? extra.map((Object? e) => '$e').toList(growable: false)
          : const <String>[],
    );
  }

  RestorePreview _parse(dynamic result) {
    if (result is! Map) {
      throw const BackupException(
        BackupFailureType.corrupt,
        'رد السيرفر مش مفهوم. جرّب تاني.',
      );
    }
    final Map<String, dynamic> map = result.cast<String, dynamic>();

    final List<RestoreTableCount> tables = <RestoreTableCount>[];
    final Object? rows = map['tables'];
    if (rows is List) {
      for (final Object? row in rows) {
        if (row is! Map) continue;
        tables.add(RestoreTableCount(
          table: '${row['table']}',
          inFile: (row['in_file'] as num?)?.toInt() ?? 0,
          inDb: (row['in_db'] as num?)?.toInt() ?? 0,
          role: '${row['role'] ?? 'source'}',
        ));
      }
    }

    List<String> strings(Object? value) => value is List
        ? value.map((Object? e) => '$e').toList(growable: false)
        : const <String>[];

    return RestorePreview(
      tables: tables,
      rebuilds: strings(map['rebuilds']),
      warnings: strings(map['warnings']),
      rowsInFile: (map['rows_in_file'] as num?)?.toInt() ??
          tables.fold<int>(0, (int sum, RestoreTableCount t) => sum + t.inFile),
      rowsInDb: (map['rows_in_db'] as num?)?.toInt() ??
          tables.fold<int>(0, (int sum, RestoreTableCount t) => sum + t.inDb),
      missingTables: strings(map['missing_tables']),
      extraTables: strings(map['extra_tables']),
      blocked: map['blocked'] == true,
      exportedAt: map['exported_at'] as String?,
    );
  }

  BackupException _mapError(supabase.PostgrestException error) {
    final String text = error.message;
    // الدالتين بيرفعوا استثناء برسالة عربية واضحة، فبنعرضها زي ما هي.
    if (error.code == '42501') {
      return BackupException(BackupFailureType.notAuthorized, text);
    }
    if (text.contains('PGRST202') || text.contains('Could not find')) {
      return const BackupException(
        BackupFailureType.serverUnavailable,
        'الاسترجاع مش مفعّل على قاعدة البيانات بعد. لازم تتشغّل migration التغطية الكاملة.',
      );
    }
    if (error.code == '22023') {
      return BackupException(BackupFailureType.corrupt, text);
    }
    return BackupException(BackupFailureType.serverUnavailable, text);
  }
}
