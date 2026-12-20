// lib/features/backup/data/repositories/supabase_backup_restore_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../domain/repositories/backup_restore_repository.dart';
import '../../domain/services/backup_exception.dart';

/// Calls `company_backup_restore_preview` and the staged restore
/// (`begin` → `delete_chunk` × N → `chunk` × N → `finish`).
///
/// The app only ever passes its own company id; every function re-checks the
/// caller is the restore's owner on the server side.
///
/// The restore is staged because one call cannot hold a big company: the
/// server cuts any request that runs too long (57014). `begin` stops the
/// triggers, opens a job and works out which columns have to be deferred for
/// the whole file; each `delete_chunk` clears a group of tables; each `chunk`
/// inserts one group of tables, or one slice of rows from a big table, in its
/// own transaction; `finish` restores the deferred columns, recomputes customer
/// balances, puts the triggers back and checks the row counts against the file.
/// A chunk that is sent twice does nothing the second time, so a retry after a
/// dropped connection is safe.
class SupabaseBackupRestoreRepository implements BackupRestoreRepository {
  const SupabaseBackupRestoreRepository(this._client);

  final supabase.SupabaseClient? _client;

  /// Rows per chunk. The server cuts a request at 8 seconds, so 1000 rows per
  /// call keeps every request far from the limit even on a slow day.
  static const int _rowsPerChunk = 1000;

  /// Tables per chunk, so a company with many tiny tables still splits.
  static const int _tablesPerChunk = 8;

  /// Tables per delete call. Deleting is fast; the limit keeps one call small.
  static const int _tablesPerDelete = 6;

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
          // الـmanifest بس: الملف كامل بيتبعت على مراحل وقت الاسترجاع.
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
    Map<String, dynamic>? safetyPayload,
  }) async {
    try {
      return await _restoreOnce(companyId, payload);
    } on BackupException catch (first) {
      // خطأ في الملف نفسه أو في الصلاحية: الشركة ما اتمسحتش (التحقق بيحصل
      // قبل أي مسح)، فإعادة المحاولة مش هتفرق.
      if (first.type != BackupFailureType.serverUnavailable) rethrow;
      return _retryThenSafety(companyId, payload, safetyPayload);
    } on Object {
      return _retryThenSafety(companyId, payload, safetyPayload);
    }
  }

  /// محاولة تانية كاملة، ولو فشلت كمان بنرجّع الشركة لنسخة الأمان اللي
  /// التطبيق خدها قبل ما يبدأ — بدل ما تسيب الشركة ناقصة بيانات.
  Future<RestoreResult> _retryThenSafety(
    String companyId,
    Map<String, dynamic> payload,
    Map<String, dynamic>? safetyPayload,
  ) async {
    try {
      return await _restoreOnce(companyId, payload);
    } on Object {
      if (safetyPayload == null) {
        throw const BackupException(
          BackupFailureType.serverUnavailable,
          'الاسترجاع اتقطع في النص والشركة ناقصة بيانات. اضغط استرجاع تاني بنفس الملف.',
        );
      }

      bool restored = false;
      try {
        // نفس التسلسل، بملف الأمان مش ملف المستخدم.
        await _restoreOnce(companyId, safetyPayload);
        restored = true;
      } on Object {
        restored = false;
      }

      throw BackupException(
        BackupFailureType.serverUnavailable,
        restored
            ? 'الاسترجاع ما كملش، ورجّعنا الشركة لحالتها قبل المحاولة. جرّب تاني بعد شوية.'
            : 'الشركة ناقصة بيانات ونسخة الأمان ما اترجعتش. متبعتش أي شغل من التطبيق وكلّمني.',
      );
    }
  }

  Future<RestoreResult> _restoreOnce(
    String companyId,
    Map<String, dynamic> payload,
  ) async {
    final Map<String, dynamic> manifest =
        (payload['manifest'] as Map?)?.cast<String, dynamic>() ??
            <String, dynamic>{};
    final Map<String, dynamic> tables =
        (payload['tables'] as Map?)?.cast<String, dynamic>() ??
            <String, dynamic>{};

    // 1) البداية: تحقق من الملف، توقيف التريجرات، فتح job، وحساب التأجيل.
    final Map<String, dynamic> begin = await _call(
      'company_backup_restore_begin',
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

    // ترتيب السيرفر: الإدخال (الأب قبل الابن)، والمسح بالعكس.
    final List<String> order = <String>[
      for (final Object? name in (begin['tables'] as List? ?? const <Object?>[]))
        '$name',
    ];
    final List<String> deleteOrder = <String>[
      for (final Object? name
          in (begin['delete_order'] as List? ?? const <Object?>[]))
        '$name',
    ];

    int rowsInserted = 0;
    try {
      // 2) المسح على نداءات: الأبناء قبل الآباء.
      List<List<String>> pendingDeletes = <List<String>>[];
      for (final List<String> batch
          in _groups(deleteOrder, _tablesPerDelete)) {
        final Map<String, dynamic> res =
            await _deleteChunk(jobId, companyId, batch);
        final List<String> pending = _strings(res['pending']);
        if (pending.isNotEmpty) pendingDeletes.add(pending);
      }
      for (int round = 0; round < 5 && pendingDeletes.isNotEmpty; round++) {
        final List<List<String>> again = List<List<String>>.of(pendingDeletes);
        pendingDeletes = <List<String>>[];
        for (final List<String> batch in again) {
          final Map<String, dynamic> res =
              await _deleteChunk(jobId, companyId, batch);
          final List<String> pending = _strings(res['pending']);
          if (pending.isNotEmpty) pendingDeletes.add(pending);
        }
      }
      if (pendingDeletes.isNotEmpty) {
        final String names = pendingDeletes.map((List<String> t) => t.join('، ')).join('، ');
        throw BackupException(
          BackupFailureType.serverUnavailable,
          'ما قدرناش نمسح: $names. جرّب تاني.',
        );
      }

      // 3) الإدخال على نداءات.
      List<_ChunkCall> retry = <_ChunkCall>[];
      for (final _ChunkCall call in _calls(order, tables)) {
        final Map<String, dynamic> chunk =
            await _chunk(jobId, companyId, call, tables);
        rowsInserted += _sumInserted(chunk['inserted']);
        final List<String> pending = _strings(chunk['pending']);
        if (pending.isNotEmpty) retry.add(_ChunkCall(tables: pending));
      }

      // جداول استنت نداء تاني (أبوها كان في نفس النداء أو لسه ما دخلش).
      for (int round = 0; round < 5 && retry.isNotEmpty; round++) {
        final List<_ChunkCall> again = List<_ChunkCall>.of(retry);
        retry = <_ChunkCall>[];
        for (final _ChunkCall call in again) {
          final Map<String, dynamic> chunk =
              await _chunk(jobId, companyId, call, tables);
          rowsInserted += _sumInserted(chunk['inserted']);
          final List<String> pending = _strings(chunk['pending']);
          if (pending.isNotEmpty) retry.add(_ChunkCall(tables: pending));
        }
      }
      if (retry.isNotEmpty) {
        final String names =
            retry.map((_ChunkCall c) => c.tables.join('، ')).join('، ');
        throw BackupException(
          BackupFailureType.serverUnavailable,
          'الاسترجاع ما كملش: $names. جرّب تاني.',
        );
      }

      // 4) الإنهاء: الأعمدة المؤجلة، أرصدة العملاء، التريجرات، ومطابقة الأعداد.
      final Map<String, dynamic> finish = await _call(
        'company_backup_restore_finish',
        <String, dynamic>{
          'p_job_id': jobId,
          'p_company_id': companyId,
        },
      );

      if (finish['counts_ok'] == false) {
        throw BackupException(
          BackupFailureType.serverUnavailable,
          'الاسترجاع خلص بس الأعداد مش مطابقة للملف: '
          '${_mismatchText(finish['mismatches'])}. جرّب ترجّع النسخة تاني.',
        );
      }
    } on Object {
      // أي فشل في النص: نقفل الـjob عشان تريجرات الشركة ترجع.
      await _cancelQuietly(jobId);
      rethrow;
    }

    return RestoreResult(rowsInserted: rowsInserted);
  }

  Future<Map<String, dynamic>> _deleteChunk(
    String jobId,
    String companyId,
    List<String> tables,
  ) {
    return _call('company_backup_restore_delete_chunk', <String, dynamic>{
      'p_job_id': jobId,
      'p_company_id': companyId,
      'p_tables': tables,
    });
  }

  Future<Map<String, dynamic>> _chunk(
    String jobId,
    String companyId,
    _ChunkCall call,
    Map<String, dynamic> payloadTables,
  ) {
    // كل نداء بيبعت صفوفه بس. الجدول الكبير بيتقسم شرائح، والشريحة هي اللي
    // بتتبعت — مش الجدول كله في كل نداء: الـ20 ميجا كانت بتتفك في السيرفر
    // قبل ما الدالة تبدأ، فتضيع 6-10 ثواني في كل نداء.
    final Map<String, dynamic> body = <String, dynamic>{};
    int rows = 0;
    for (final String table in call.tables) {
      final Object? value = payloadTables[table];
      final List<dynamic> all = value is List ? value : const <dynamic>[];
      if (call.limit == null) {
        body[table] = all;
        rows += all.length;
        continue;
      }
      final int start = call.offset ?? 0;
      final int end = start + call.limit! > all.length
          ? all.length
          : start + call.limit!;
      final List<dynamic> slice =
          start >= all.length ? const <dynamic>[] : all.sublist(start, end);
      body[table] = slice;
      rows += slice.length;
    }
    return _call('company_backup_restore_chunk', <String, dynamic>{
      'p_job_id': jobId,
      'p_company_id': companyId,
      // الشريحة بتتبعت كاملة من أولها، فـoffset صفر وlimit طول الشريحة.
      'p_limit': call.limit == null ? null : rows,
      'p_offset': call.limit == null ? null : 0,
      'p_tables': body,
    });
  }

  /// يقسم الشغل على نداءات: كل نداء تحت [_rowsPerChunk] صف و
  /// [_tablesPerChunk] جدول، والترتيب زي ما السيرفر رجّعه. الجدول الأكبر من
  /// [_rowsPerChunk] بيتقسم شرائح صفوف لوحده (p_limit / p_offset).
  List<_ChunkCall> _calls(
    List<String> order,
    Map<String, dynamic> tables,
  ) {
    final List<String> queue = <String>[
      if (tables.containsKey('companies')) 'companies',
      ...order.where((String t) => t != 'companies'),
    ];

    final List<_ChunkCall> calls = <_ChunkCall>[];
    List<String> small = <String>[];
    int smallRows = 0;

    void flush() {
      if (small.isEmpty) return;
      calls.add(_ChunkCall(tables: List<String>.of(small)));
      small = <String>[];
      smallRows = 0;
    }

    for (final String table in queue) {
      final Object? value = tables[table];
      final int n = value is List ? value.length : 0;
      if (n > _rowsPerChunk) {
        flush();
        for (int offset = 0; offset < n; offset += _rowsPerChunk) {
          calls.add(_ChunkCall(
            tables: <String>[table],
            offset: offset,
            limit: _rowsPerChunk,
          ));
        }
        continue;
      }
      if (small.isNotEmpty &&
          (smallRows + n > _rowsPerChunk || small.length >= _tablesPerChunk)) {
        flush();
      }
      small.add(table);
      smallRows += n;
    }
    flush();
    return calls;
  }

  List<List<String>> _groups(List<String> tables, int size) {
    final List<List<String>> groups = <List<String>>[];
    for (int i = 0; i < tables.length; i += size) {
      groups.add(tables.sublist(
        i,
        i + size > tables.length ? tables.length : i + size,
      ));
    }
    return groups;
  }

  Future<void> _cancelQuietly(String jobId) async {
    try {
      await _requireClient.rpc(
        'company_backup_restore_cancel',
        params: <String, dynamic>{'p_job_id': jobId},
      );
    } on Object {
      // الإلغاء محاولة: لو فشل، التريجرات بترجع في الاسترجاع الجاي.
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

  List<String> _strings(Object? value) => value is List
      ? value.map((Object? e) => '$e').toList(growable: false)
      : const <String>[];

  String _mismatchText(Object? mismatches) {
    if (mismatches is! Map || mismatches.isEmpty) return 'مفيش تفاصيل';
    return mismatches.entries
        .map((MapEntry<Object?, Object?> e) {
          final Object? v = e.value;
          if (v is Map) return '${e.key} (الملف ${v['file']}، القاعدة ${v['db']})';
          return '${e.key}';
        })
        .join('، ');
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

/// One call to `company_backup_restore_chunk`: a group of tables, or a slice of
/// one big table (`offset` / `limit`).
class _ChunkCall {
  const _ChunkCall({required this.tables, this.offset, this.limit});

  final List<String> tables;
  final int? offset;
  final int? limit;
}
