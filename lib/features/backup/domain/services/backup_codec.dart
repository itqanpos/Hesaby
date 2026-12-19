// lib/features/backup/domain/services/backup_codec.dart

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:crypto/crypto.dart';

import '../entities/backup_manifest.dart';
import '../entities/company_backup.dart';
import 'backup_exception.dart';

/// Reads and writes the `.hesaby` backup file.
///
/// Layout on disk: gzip(JSON) where JSON is
/// `{"manifest": {...}, "tables": {"<table>": [ {...}, ... ]}}`.
/// The manifest carries a SHA-256 of the canonical `tables` JSON, so a file
/// that was truncated or damaged is refused instead of half-read.
class BackupCodec {
  const BackupCodec._();

  static const String fileExtension = '.hesaby';

  /// [decode] على isolate منفصل: فك ملف 20+ ميجا على الـmain isolate بيجمّد
  /// الشاشة، وعلى الموبايل ممكن يقتل التطبيق.
  static Future<CompanyBackup> decodeOffThread(Uint8List bytes) =>
      compute(_decodeEntry, bytes);

  /// [encode] على isolate منفصل، لنفس السبب.
  static Future<Uint8List> encodeOffThread({
    required BackupManifest manifest,
    required Map<String, List<Map<String, dynamic>>> tables,
  }) =>
      compute(_encodeEntry, _EncodeArgs(manifest, tables));

  /// Deterministic payload text: tables sorted by name, rows kept in file
  /// order. Encoding the same backup twice gives the same checksum.
  static String canonicalTables(Map<String, List<Map<String, dynamic>>> tables) {
    final List<String> names = tables.keys.toList()..sort();
    final Map<String, List<Map<String, dynamic>>> ordered =
        <String, List<Map<String, dynamic>>>{
      for (final String name in names) name: tables[name]!,
    };
    return jsonEncode(ordered);
  }

  static String checksumOf(Map<String, List<Map<String, dynamic>>> tables) =>
      sha256.convert(utf8.encode(canonicalTables(tables))).toString();

  /// Encodes a backup into the bytes written to disk.
  static Uint8List encode({
    required BackupManifest manifest,
    required Map<String, List<Map<String, dynamic>>> tables,
  }) {
    final String json = jsonEncode(<String, dynamic>{
      'manifest': manifest.toJson(),
      'tables': jsonDecode(canonicalTables(tables)),
    });

    return Uint8List.fromList(GZipEncoder().encode(utf8.encode(json))!);
  }

  /// Parses file bytes back into a backup, verifying the checksum.
  ///
  /// Throws [BackupException] with a specific [BackupFailureType] instead of
  /// returning a partially valid object.
  static CompanyBackup decode(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const BackupException(
        BackupFailureType.emptyPayload,
        'The backup file is empty.',
      );
    }

    final List<int> raw;
    try {
      raw = GZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const BackupException(
        BackupFailureType.unreadable,
        'The file is not a readable Hesaby backup.',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(raw));
    } catch (_) {
      throw const BackupException(
        BackupFailureType.corrupt,
        'The backup file content is not valid JSON.',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw const BackupException(
        BackupFailureType.corrupt,
        'The backup file has no header.',
      );
    }

    final Object? manifestJson = decoded['manifest'];
    final Object? tablesJson = decoded['tables'];
    if (manifestJson is! Map<String, dynamic> ||
        tablesJson is! Map<String, dynamic>) {
      throw const BackupException(
        BackupFailureType.corrupt,
        'The backup file is missing its manifest or its data.',
      );
    }

    final BackupManifest manifest;
    try {
      manifest = BackupManifest.fromJson(manifestJson);
    } catch (_) {
      throw const BackupException(
        BackupFailureType.corrupt,
        'The backup header could not be read.',
      );
    }

    if (manifest.formatVersion > BackupManifest.currentFormatVersion) {
      throw BackupException(
        BackupFailureType.unsupportedVersion,
        'This backup was written by a newer version of the app '
        '(format ${manifest.formatVersion}).',
      );
    }

    final Map<String, List<Map<String, dynamic>>> tables =
        <String, List<Map<String, dynamic>>>{};
    for (final MapEntry<String, dynamic> entry in tablesJson.entries) {
      final Object? rows = entry.value;
      if (rows is! List) {
        throw BackupException(
          BackupFailureType.corrupt,
          'Table "${entry.key}" in the backup is not a list of rows.',
        );
      }
      tables[entry.key] = rows
          .whereType<Map<String, dynamic>>()
          .map((Map<String, dynamic> row) => Map<String, dynamic>.from(row))
          .toList(growable: false);
    }

    if (checksumOf(tables) != manifest.payloadSha256) {
      throw const BackupException(
        BackupFailureType.checksumMismatch,
        'The backup file is damaged and its contents cannot be trusted.',
      );
    }

    return CompanyBackup(manifest: manifest, tables: tables);
  }

  /// Suggests a file name that names the company and the minute.
  static String suggestedFileName(BackupManifest manifest) {
    final DateTime local = manifest.createdAt.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    final String stamp = '${local.year}${two(local.month)}${two(local.day)}'
        '-${two(local.hour)}${two(local.minute)}';
    final String company =
        manifest.companyId.replaceAll('-', '').padRight(8, '0');
    return 'hesaby-${company.substring(0, 8)}-$stamp$fileExtension';
  }
}

class _EncodeArgs {
  const _EncodeArgs(this.manifest, this.tables);

  final BackupManifest manifest;
  final Map<String, List<Map<String, dynamic>>> tables;
}

CompanyBackup _decodeEntry(Uint8List bytes) => BackupCodec.decode(bytes);

Uint8List _encodeEntry(_EncodeArgs args) => BackupCodec.encode(
      manifest: args.manifest,
      tables: args.tables,
    );
