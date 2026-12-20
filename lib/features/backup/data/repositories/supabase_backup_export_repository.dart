// lib/features/backup/data/repositories/supabase_backup_export_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../domain/entities/backup_export.dart';
import '../../domain/entities/backup_manifest.dart';
import '../../domain/entities/company_backup.dart';
import '../../domain/repositories/backup_export_repository.dart';
import '../../domain/services/backup_exception.dart';

/// Builds a company backup on the server.
///
/// الشركة الصغيرة بتتصدّر في نداء واحد (snapshot واحد). الشركة الكبيرة
/// بتتصدّر على دفعات: القاعدة عندها مهلة على البيان الواحد، ونداء واحد لشركة
/// كبيرة بيتقطع من السيرفر مش من التطبيق. الخطة بتتاخد الأول، وكل دفعة تحت
/// المهلة، وبعد الجمع أعداد كل جدول بتتقارن بالخطة قبل ما الملف يتكتب.
class SupabaseBackupExportRepository implements BackupExportRepository {
  const SupabaseBackupExportRepository(this._client);

  final supabase.SupabaseClient? _client;

  /// أقصى عدد صفوف في النداء الواحد. كل نداء لازم يخلص في ثواني: مهلة
  /// PostgREST بتقطع النداء الطويل مهما كانت مهلة القاعدة.
  static const int _pageSize = 5000;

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

    final Map<String, dynamic> plan =
        await _rpcMap(client, 'company_backup_plan', <String, dynamic>{
      'p_company_id': companyId,
    });
    final int total = (plan['total_rows'] as num?)?.toInt() ?? 0;

    if (total <= _pageSize) {
      final Map<String, dynamic> full = await _rpcMap(
        client,
        'company_backup_export',
        <String, dynamic>{'p_company_id': companyId},
      );
      return _toBackup(full, appVersion);
    }

    return _exportInChunks(client, companyId, plan, appVersion);
  }

  Future<CompanyBackup> _exportInChunks(
    supabase.SupabaseClient client,
    String companyId,
    Map<String, dynamic> plan,
    String appVersion,
  ) async {
    final List<Map<String, dynamic>> tables = <Map<String, dynamic>>[];
    final Object? rows = plan['tables'];
    if (rows is List) {
      for (final Object? row in rows) {
        if (row is Map) tables.add(Map<String, dynamic>.from(row));
      }
    }
    if (tables.isEmpty) {
      throw const BackupException(
        BackupFailureType.serverUnavailable,
        'مفيش جداول في خطة النسخة.',
      );
    }

    final Map<String, dynamic> mergedTables = <String, dynamic>{};
    final Map<String, dynamic> mergedCounts = <String, dynamic>{};
    Map<String, dynamic> fingerprint = <String, dynamic>{};

    for (final Map<String, dynamic> t in tables) {
      final String name = '${t['table']}';
      final int expected = (t['rows'] as num?)?.toInt() ?? 0;
      final List<dynamic> acc = <dynamic>[];

      if (expected == 0) {
        // الجداول الفاضية لازم تفضل في الملف كقايمة فاضية، وإلا الاسترجاع
        // بيعتبرها ناقصة.
        mergedTables[name] = acc;
        mergedCounts[name] = 0;
        continue;
      }

      int offset = 0;
      while (offset < expected) {
        final Map<String, dynamic> chunk = await _rpcMap(
          client,
          'company_backup_export',
          <String, dynamic>{
            'p_company_id': companyId,
            'p_tables': <String>[name],
            'p_offset': offset,
            'p_limit': _pageSize,
          },
        );
        final Object? chunkTables = chunk['tables'];
        final Object? page = chunkTables is Map ? chunkTables[name] : null;
        final int got = page is List ? page.length : 0;
        if (page is List) acc.addAll(page);
        if (fingerprint.isEmpty) {
          final Object? fp = chunk['fingerprint'];
          if (fp is Map) fingerprint = Map<String, dynamic>.from(fp);
        }
        if (got == 0) break; // حماية من حلقة لا نهائية لو الجدول بيتغيّر
        offset += got;
      }

      mergedTables[name] = acc;
      mergedCounts[name] = acc.length;
    }

    // أعداد الصفحات لازم تطابق الخطة: اختلافها معناه البيانات اتغيرت أثناء
    // النسخ، والملف مش صورة واحدة.
    final List<String> drifted = <String>[];
    for (final Map<String, dynamic> t in tables) {
      final String name = '${t['table']}';
      final int expected = (t['rows'] as num?)?.toInt() ?? 0;
      final int actual = (mergedCounts[name] as num?)?.toInt() ?? 0;
      if (expected != actual) drifted.add(name);
    }
    if (drifted.isNotEmpty) {
      throw BackupException(
        BackupFailureType.serverUnavailable,
        'البيانات اتغيرت أثناء أخذ النسخة (${drifted.take(5).join('، ')}). '
        'جرّب تاني بعد ما تقفل الشغل على التطبيق.',
      );
    }

    return _toBackup(<String, dynamic>{
      'manifest': <String, dynamic>{
        'format_version': BackupManifest.currentFormatVersion,
        'coverage_version': 1,
        'coverage_source': 'catalog',
        'registry_version': 1,
        'mode': 'paged',
        'company_id': companyId,
        'company_name': plan['company_name'],
        'exported_at': DateTime.now().toUtc().toIso8601String(),
        'tables': tables.map((Map<String, dynamic> t) => t['table']).toList(),
        'row_counts': mergedCounts,
        'fingerprint': fingerprint,
        'skipped_tables': plan['skipped_tables'] ?? <String, dynamic>{},
        'gap_tables': plan['gap_tables'] ?? <String, dynamic>{},
        'unregistered_tables': <String>[],
        'derived_columns': <String, dynamic>{},
      },
      'tables': mergedTables,
    }, appVersion);
  }

  Future<Map<String, dynamic>> _rpcMap(
    supabase.SupabaseClient client,
    String fn,
    Map<String, dynamic> params,
  ) async {
    final dynamic result;
    try {
      result = await client.rpc(fn, params: params);
    } on supabase.PostgrestException catch (error) {
      if (error.code == '42501') {
        throw const BackupException(
          BackupFailureType.notAuthorized,
          'النسخة دي لمالك الشركة بس.',
        );
      }
      if (error.code == '57014') {
        throw const BackupException(
          BackupFailureType.serverUnavailable,
          'السيرفر قطع العملية لأنها خدت وقت أطول من المسموح. '
          'النسخة محتاجة تتقسم على دفعات أصغر.',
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
    return Map<String, dynamic>.from(result);
  }

  CompanyBackup _toBackup(Map<String, dynamic> response, String appVersion) {
    try {
      return BackupExport.fromRpc(response).toCompanyBackup(
        appVersion: appVersion,
      );
    } on FormatException catch (error) {
      throw BackupException(
        BackupFailureType.serverUnavailable,
        'السيرفر رجّع رد مش متوقع: ${error.message}',
      );
    }
  }
}
