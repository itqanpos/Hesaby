// lib/features/backup/data/repositories/supabase_backup_restore_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../domain/repositories/backup_restore_repository.dart';
import '../../domain/services/backup_exception.dart';

/// Calls `company_backup_restore_preview` and the asynchronous restore
/// (`stage_begin` → `stage_upload` × N → `restore_start` → `restore_status`).
///
/// The restore does not run inside the app's request: the app uploads the file
/// into staging rows in small pieces (the company is not touched at all while
/// this happens), then a server-side job applies everything in one transaction
/// (pg_cron every minute, `company_backup_restore_apply_tick`). The app only
/// watches `company_backup_restore_status`.
///
/// That split exists because the server cuts any request after 8-10 seconds. A
/// restore driven by the browser could be cut halfway and leave the company
/// without its data; here the destructive part is one transaction that either
/// lands completely or rolls back, so a failure leaves the company as it was.
class SupabaseBackupRestoreRepository implements BackupRestoreRepository {
  const SupabaseBackupRestoreRepository(this._client);

  final supabase.SupabaseClient? _client;

  /// Rows per upload call. Uploading is a plain insert into staging, so a
  /// thousand rows is a second or two even on a slow connection.
  static const int _uploadChunk = 1000;

  /// How often the app asks for the restore's progress.
  static const Duration _pollEvery = Duration(seconds: 3);

  /// How long the app waits for the server-side apply before giving up on
  /// watching. The apply keeps running on the server either way.
  static const Duration _applyTimeout = Duration(minutes: 15);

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
          // الـmanifest بس: الملف كامل بيترفع أجزاء وقت الاسترجاع.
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
    void Function(RestoreProgress)? onProgress,
  }) async {
    final Map<String, dynamic> manifest =
        (payload['manifest'] as Map?)?.cast<String, dynamic>() ??
            <String, dynamic>{};
    final Map<String, dynamic> tables =
        (payload['tables'] as Map?)?.cast<String, dynamic>() ??
            <String, dynamic>{};

    // 1) فتح job. الشركة ما بتتلمسش خالص في المرحلة دي.
    final Map<String, dynamic> begin = await _call(
      'company_backup_stage_begin',
      <String, dynamic>{
        'p_company_id': companyId,
        'p_manifest': manifest,
      },
    );

    final String jobId = '${begin['job_id']}';
    if (jobId.isEmpty || jobId == 'null') {
      throw const BackupException(
        BackupFailureType.serverUnavailable,
        'السيرفر ما رجّعش رقم عملية الاسترجاع. جرّب تاني.',
      );
    }

    // صف الشركة (هوية) الأول، وبعده ترتيب السيرفر للجداول.
    final List<String> order = <String>[
      if (tables.containsKey('companies')) 'companies',
      for (final Object? name in (begin['tables'] as List? ?? const <Object?>[]))
        if ('$name' != 'companies') '$name',
    ];

    int totalRows = 0;
    for (final String table in order) {
      final Object? value = tables[table];
      if (value is List) totalRows += value.length;
    }

    try {
      // 2) الرفع أجزاء: أي فشل هنا والشركة سليمة تمامًا.
      int uploaded = 0;
      for (final String table in order) {
        final Object? value = tables[table];
        final List<dynamic> rows = value is List ? value : const <dynamic>[];
        for (int offset = 0; offset < rows.length; offset += _uploadChunk) {
          final int end = offset + _uploadChunk > rows.length
              ? rows.length
              : offset + _uploadChunk;
          await _call('company_backup_stage_upload', <String, dynamic>{
            'p_job_id': jobId,
            'p_table': table,
            'p_rows': rows.sublist(offset, end),
            'p_offset': offset,
          });
          uploaded += end - offset;
          onProgress?.call(RestoreProgress(
            phase: RestorePhase.uploading,
            done: uploaded,
            total: totalRows,
          ));
        }
      }

      // 3) قفل الرفع: السيرفر بيتأكد إن كل جدول اترفع بعدده في الملف.
      await _call('company_backup_restore_start', <String, dynamic>{
        'p_job_id': jobId,
      });
      onProgress?.call(RestoreProgress(
        phase: RestorePhase.applying,
        done: totalRows,
        total: totalRows,
      ));

      // 4) متابعة التنفيذ: بيحصل على السيرفر في معاملة واحدة.
      final DateTime deadline = DateTime.now().add(_applyTimeout);
      while (true) {
        await Future<void>.delayed(_pollEvery);
        final Map<String, dynamic> status = await _call(
          'company_backup_restore_status',
          <String, dynamic>{'p_job_id': jobId},
        );
        final String phase = '${status['phase']}';

        if (phase == 'done') {
          onProgress?.call(RestoreProgress(
            phase: RestorePhase.done,
            done: totalRows,
            total: totalRows,
          ));
          return RestoreResult(rowsInserted: _sumInserted(status['applied']));
        }
        if (phase == 'failed' || phase == 'canceled') {
          final String detail = '${status['error'] ?? ''}'.trim();
          throw BackupException(
            BackupFailureType.serverUnavailable,
            detail.isEmpty
                ? 'الاسترجاع ما كملش والشركة زي ما كانت. جرّب تاني.'
                : 'الاسترجاع ما كملش والشركة زي ما كانت: $detail',
          );
        }
        if (DateTime.now().isAfter(deadline)) {
          throw const BackupException(
            BackupFailureType.serverUnavailable,
            'الاسترجاع لسه بيتنفذ على السيرفر. الشركة مقفولة لحد ما يخلص — افتح الشاشة تاني بعد شوية.',
          );
        }
      }
    } on Object {
      // قبل التنفيذ: بنلغي الـjob عشان الشركة ما تفضلش مربوطة باسترجاع مفتوح.
      await _cancelQuietly(jobId);
      rethrow;
    }
  }

  Future<void> _cancelQuietly(String jobId) async {
    try {
      await _requireClient.rpc(
        'company_backup_restore_cancel',
        params: <String, dynamic>{'p_job_id': jobId},
      );
    } on Object {
      // الإلغاء محاولة: لو فشل، الـjob بيتنضّف بعد 24 ساعة.
    }
  }

  Future<Map<String, dynamic>> _call(
    String function,
    Map<String, dynamic> params,
  ) async {
    final dynamic result;
    try {
      result = await _requireClient.rpc(function, params: params);
    } on supabase.PostgrestException catch (error) {
      throw _mapError(error);
    }
    if (result is Map) return result.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  int _sumInserted(Object? inserted) {
    if (inserted is! Map) return 0;
    int total = 0;
    for (final Object? value in inserted.values) {
      if (value is num) total += value.toInt();
    }
    return total;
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

    // 57014 = السيرفر قطع النداء لأنه خد وقت أطول من المسموح.
    if (error.code == '57014' || text.contains('statement timeout')) {
      return const BackupException(
        BackupFailureType.serverUnavailable,
        'العملية خدت وقت أطول من المسموح. جرّب تاني.',
      );
    }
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
