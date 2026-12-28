// lib/features/backup/domain/entities/backup_manifest.dart

import 'dart:convert';

import 'package:equatable/equatable.dart';

/// Header of a company backup file.
///
/// Everything here except [appVersion] and [payloadSha256] is a fact the server
/// reported at export time. The app adds those two because only it knows the
/// build and the exact bytes it wrote.
class BackupManifest extends Equatable {
  const BackupManifest({
    required this.formatVersion,
    required this.registryVersion,
    required this.mode,
    required this.companyId,
    required this.companyName,
    required this.createdAt,
    required this.appVersion,
    required this.rowCounts,
    required this.payloadSha256,
    this.skippedTables = const <String, String>{},
    this.gapTables = const <String, String>{},
    this.unregisteredTables = const <String>[],
    this.derivedColumns = const <String, List<String>>{},
    this.fingerprint = const <String, Map<String, num>>{},
  });

  /// Bumped whenever the on-disk layout changes in a way older readers cannot
  /// parse.
  static const int currentFormatVersion = 2;

  final int formatVersion;

  /// Version of the server-side coverage registry the export was built from.
  final int registryVersion;

  /// How the server produced the payload. `single-statement` is one snapshot.
  final String mode;

  final String companyId;
  final String companyName;
  final DateTime createdAt;
  final String appVersion;

  /// Row count per table, as counted in the same statement as the payload.
  final Map<String, int> rowCounts;

  /// SHA-256 of the canonical payload. Detects a truncated or edited file; it
  /// does not authenticate who wrote it.
  final String payloadSha256;

  /// Table to the reason it is not in the file by design: derived state that is
  /// rebuilt from its source, or data that is not company data at all. Every
  /// export has these, so they are not a problem with the file.
  final Map<String, String> skippedTables;

  /// Table to the reason it was left out and should have been there: the
  /// caller's role does not reach it, or the table is missing from this
  /// database. Non-empty means the file is missing data the user expects.
  final Map<String, String> gapTables;

  /// Company-scoped tables the registry does not know about. Non-empty means
  /// the file cannot be assumed complete.
  final List<String> unregisteredTables;

  /// Table to the columns that are stored but are not source of truth.
  final Map<String, List<String>> derivedColumns;

  /// Reconciliation anchors computed from the source tables at export time.
  final Map<String, Map<String, num>> fingerprint;

  int get totalRows => rowCounts.values.fold(0, (int a, int b) => a + b);

  /// True when the file is knowingly incomplete: something the user's role
  /// kept out, a table the registry has no row for, or a table missing from
  /// the database. Deliberate exclusions do not count.
  bool get isPartial =>
      gapTables.isNotEmpty || unregisteredTables.isNotEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'format_version': formatVersion,
        'registry_version': registryVersion,
        'mode': mode,
        'company_id': companyId,
        'company_name': companyName,
        'created_at': createdAt.toUtc().toIso8601String(),
        'app_version': appVersion,
        'row_counts': rowCounts,
        // قايمة الجداول: بتخلي الملف مكتفي بنفسه، والمعاينة تقدر تقراها من
        // الـmanifest بدل ما تخمّن.
        'tables': rowCounts.keys.toList(growable: false),
        'payload_sha256': payloadSha256,
        'skipped_tables': skippedTables,
        'gap_tables': gapTables,
        'unregistered_tables': unregisteredTables,
        'derived_columns': derivedColumns,
        'fingerprint': fingerprint,
      };

  /// Reads a manifest. Throws [FormatException] when a required field is
  /// missing or has the wrong type, so a damaged file never becomes a
  /// half-filled object.
  factory BackupManifest.fromJson(Map<String, dynamic> json) {
    final Object? counts = json['row_counts'];
    final Object? skipped = json['skipped_tables'];
    final Object? gaps = json['gap_tables'];
    final Object? unregistered = json['unregistered_tables'];
    final Object? derived = json['derived_columns'];
    final Object? fingerprint = json['fingerprint'];

    return BackupManifest(
      formatVersion: _int(json['format_version']),
      // الملف بيتكتب وفيه الرقم دايماً؛ بنقبله ناقص كمان عشان رأس ملف مش
      // ناقصش إلا حقل مش بيأثر على الاسترجاع ما يوقفش الاسترجاع كله.
      registryVersion: _optionalInt(json['registry_version'], 1),
      mode: json['mode'] as String,
      companyId: json['company_id'] as String,
      companyName: json['company_name'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      appVersion: (json['app_version'] as String?) ?? '',
      rowCounts: counts is Map
          ? counts.map<String, int>((Object? key, Object? value) =>
              MapEntry<String, int>(key.toString(), _int(value)))
          : <String, int>{},
      payloadSha256: json['payload_sha256'] as String,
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

  static int _int(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.parse(value);
    throw const FormatException('expected a number');
  }

  static int _optionalInt(Object? value, int fallback) =>
      value == null ? fallback : _int(value);

  /// Compared through the canonical JSON text so nested maps and lists compare
  /// by value instead of by identity.
  @override
  List<Object?> get props => <Object?>[jsonEncode(toJson())];
}
