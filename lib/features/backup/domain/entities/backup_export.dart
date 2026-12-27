// lib/features/backup/domain/entities/backup_export.dart

import '../services/backup_codec.dart';
import 'backup_manifest.dart';
import 'company_backup.dart';

/// What the export RPC returned, before the app turns it into a file.
///
/// The server builds the payload and the counts in one statement, so the two
/// always describe the same point in time. This class only parses and carries
/// those facts; it never invents a count or a total.
class BackupExport {
  const BackupExport({
    required this.formatVersion,
    required this.registryVersion,
    required this.mode,
    required this.companyId,
    required this.companyName,
    required this.exportedAt,
    required this.rowCounts,
    required this.tables,
    this.skippedTables = const <String, String>{},
    this.gapTables = const <String, String>{},
    this.unregisteredTables = const <String>[],
    this.derivedColumns = const <String, List<String>>{},
    this.fingerprint = const <String, Map<String, num>>{},
  });

  final int formatVersion;
  final int registryVersion;
  final String mode;
  final String companyId;
  final String companyName;
  final DateTime exportedAt;
  final Map<String, int> rowCounts;
  final Map<String, List<Map<String, dynamic>>> tables;
  final Map<String, String> skippedTables;
  final Map<String, String> gapTables;
  final List<String> unregisteredTables;
  final Map<String, List<String>> derivedColumns;
  final Map<String, Map<String, num>> fingerprint;

  int get totalRows => rowCounts.values.fold(0, (int a, int b) => a + b);

  bool get isPartial =>
      gapTables.isNotEmpty || unregisteredTables.isNotEmpty;

  /// Parses the RPC response. Throws [FormatException] when the response is not
  /// the shape this build understands.
  factory BackupExport.fromRpc(Map<String, dynamic> response) {
    final Object? manifestJson = response['manifest'];
    final Object? tablesJson = response['tables'];
    if (manifestJson is! Map || tablesJson is! Map) {
      throw const FormatException('export response has no manifest or payload');
    }

    final Map<String, dynamic> manifest =
        Map<String, dynamic>.from(manifestJson);

    final Map<String, List<Map<String, dynamic>>> tables =
        <String, List<Map<String, dynamic>>>{};
    for (final MapEntry<Object?, Object?> entry in tablesJson.entries) {
      final Object? rows = entry.value;
      if (rows is! List) {
        throw FormatException('table ${entry.key} is not a list of rows');
      }
      tables[entry.key.toString()] = rows
          .whereType<Map<dynamic, dynamic>>()
          .map((Map<dynamic, dynamic> row) =>
              Map<String, dynamic>.from(row))
          .toList(growable: false);
    }

    final Object? counts = manifest['row_counts'];
    final Object? skipped = manifest['skipped_tables'];
    final Object? gaps = manifest['gap_tables'];
    final Object? unregistered = manifest['unregistered_tables'];
    final Object? derived = manifest['derived_columns'];
    final Object? fingerprint = manifest['fingerprint'];

    return BackupExport(
      formatVersion: _int(manifest['format_version']),
      // من 2026-12-20 التغطية بقت من الكتالوج، والدالة بطّلت تبعت
      // registry_version. التطبيق فضل بيطلبه، فكل تصدير بنداء واحد كان
      // بيرمي «expected a number» والملف ما بيتكتبش خالص. الرقم ده مش
      // بيأثر على الاسترجاع، فبقى اختياري و1 هي القيمة اللي كانت في كل نسخة.
      registryVersion: _optionalInt(manifest['registry_version'], 1),
      mode: (manifest['mode'] as String?) ?? 'unknown',
      companyId: manifest['company_id'] as String,
      companyName: manifest['company_name'] as String,
      exportedAt: DateTime.parse(manifest['exported_at'] as String),
      rowCounts: counts is Map
          ? counts.map<String, int>((Object? key, Object? value) =>
              MapEntry<String, int>(key.toString(), _int(value)))
          : <String, int>{},
      tables: tables,
      skippedTables: skipped is Map
          ? skipped.map<String, String>((Object? key, Object? value) =>
              MapEntry<String, String>(key.toString(), value.toString()))
          : <String, String>{},
      gapTables: gaps is Map
          ? gaps.map<String, String>((Object? key, Object? value) =>
              MapEntry<String, String>(key.toString(), value.toString()))
          : <String, String>{},
      unregisteredTables: unregistered is List
          ? unregistered.map((Object? value) => value.toString()).toList()
          : <String>[],
      derivedColumns: derived is Map
          ? derived.map<String, List<String>>((Object? key, Object? value) =>
              MapEntry<String, List<String>>(
                key.toString(),
                value is List
                    ? value.map((Object? v) => v.toString()).toList()
                    : <String>[],
              ))
          : <String, List<String>>{},
      fingerprint: fingerprint is Map
          ? fingerprint.map<String, Map<String, num>>(
              (Object? key, Object? value) => MapEntry<String, Map<String, num>>(
                key.toString(),
                value is Map
                    ? value.map<String, num>((Object? k, Object? v) =>
                        MapEntry<String, num>(k.toString(), (v as num?) ?? 0))
                    : <String, num>{},
              ))
          : <String, Map<String, num>>{},
    );
  }

  /// Builds the file header: the server facts plus the build and the checksum
  /// of the payload as the app is about to write it.
  CompanyBackup toCompanyBackup({required String appVersion}) {
    return CompanyBackup(
      manifest: BackupManifest(
        formatVersion: formatVersion,
        registryVersion: registryVersion,
        mode: mode,
        companyId: companyId,
        companyName: companyName,
        createdAt: exportedAt,
        appVersion: appVersion,
        rowCounts: rowCounts,
        payloadSha256: BackupCodec.checksumOf(tables),
        skippedTables: skippedTables,
        gapTables: gapTables,
        unregisteredTables: unregisteredTables,
        derivedColumns: derivedColumns,
        fingerprint: fingerprint,
      ),
      tables: tables,
    );
  }

  static int _int(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.parse(value);
    throw const FormatException('expected a number');
  }

  /// A field the server may leave out: missing means the value older exports
  /// carried, a present but wrong type is still a broken response.
  static int _optionalInt(Object? value, int fallback) =>
      value == null ? fallback : _int(value);
}
