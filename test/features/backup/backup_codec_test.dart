// test/features/backup/backup_codec_test.dart

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/backup/domain/entities/backup_export.dart';
import 'package:hesabi/features/backup/domain/entities/backup_manifest.dart';
import 'package:hesabi/features/backup/domain/entities/company_backup.dart';
import 'package:hesabi/features/backup/domain/services/backup_codec.dart';
import 'package:hesabi/features/backup/domain/services/backup_exception.dart';

Map<String, dynamic> _fixture() {
  final String raw =
      File('test/features/backup/fixtures/export_v1.json').readAsStringSync();
  return jsonDecode(raw) as Map<String, dynamic>;
}

CompanyBackup _sample() => BackupExport.fromRpc(_fixture())
    .toCompanyBackup(appVersion: 'test');

Uint8List _encodeSample() {
  final CompanyBackup backup = _sample();
  return BackupCodec.encode(manifest: backup.manifest, tables: backup.tables);
}

Matcher _fails(BackupFailureType type) => throwsA(
      isA<BackupException>()
          .having((BackupException e) => e.type, 'type', type),
    );

void main() {
  group('BackupCodec', () {
    test('round-trips every table and row', () {
      final CompanyBackup backup = BackupCodec.decode(_encodeSample());

      expect(backup.companyName, 'شركة محمد');
      expect(backup.tables.keys.toSet(), _sample().tables.keys.toSet());
      expect(backup.tables['products']!.length, 2);
      expect(
        backup.tables['products']!.map((Map<String, dynamic> r) => r['name']),
        containsAll(<String>['صنف أ', 'صنف ب']),
      );
      expect(backup.tables['customers']!.first['balance'], 60);
      expect(backup.manifest.rowCounts['products'], 2);
      expect(backup.manifest.totalRows, 10);
      expect(backup.manifest.formatVersion,
          BackupExport.fromRpc(_fixture()).formatVersion);
    });

    test('keeps the gap facts the server reported', () {
      final CompanyBackup backup = BackupCodec.decode(_encodeSample());

      expect(backup.manifest.isPartial, isTrue);
      expect(backup.manifest.skippedTables['inventory_balances'], isNotNull);
      expect(backup.manifest.unregisteredTables, <String>['stock_counts']);
      expect(backup.manifest.derivedColumns['customers'], <String>['balance']);
      expect(backup.manifest.fingerprint['sales']!['total'], 100);
    });

    test('checksum does not depend on table order', () {
      final Map<String, List<Map<String, dynamic>>> tables = _sample().tables;
      final Map<String, List<Map<String, dynamic>>> reversed =
          <String, List<Map<String, dynamic>>>{
        for (final String key in tables.keys.toList().reversed) key: tables[key]!,
      };

      expect(BackupCodec.checksumOf(reversed), BackupCodec.checksumOf(tables));
    });

    test('rejects an edited payload', () {
      final Uint8List original = _encodeSample();
      final Map<String, dynamic> decoded = jsonDecode(
        utf8.decode(GZipDecoder().decodeBytes(original)),
      ) as Map<String, dynamic>;
      (decoded['tables'] as Map<String, dynamic>)['products'] = <dynamic>[
        <String, dynamic>{'id': 'p1', 'name': 'متعدل', 'company_id': 'x'},
      ];
      final Uint8List tampered = Uint8List.fromList(
        GZipEncoder().encode(utf8.encode(jsonEncode(decoded)))!,
      );

      expect(() => BackupCodec.decode(tampered),
          _fails(BackupFailureType.checksumMismatch));
    });

    test('reads a file written in the current format', () {
      final Map<String, dynamic> decoded = jsonDecode(
        utf8.decode(GZipDecoder().decodeBytes(_encodeSample())),
      ) as Map<String, dynamic>;
      (decoded['manifest'] as Map<String, dynamic>)['format_version'] =
          BackupManifest.currentFormatVersion;
      final Uint8List current = Uint8List.fromList(
        GZipEncoder().encode(utf8.encode(jsonEncode(decoded)))!,
      );

      final CompanyBackup backup = BackupCodec.decode(current);

      expect(backup.manifest.formatVersion, BackupManifest.currentFormatVersion);
      expect(backup.tables.keys.toSet(), _sample().tables.keys.toSet());
    });

    test('rejects a header from a newer format', () {
      final Map<String, dynamic> decoded = jsonDecode(
        utf8.decode(GZipDecoder().decodeBytes(_encodeSample())),
      ) as Map<String, dynamic>;
      (decoded['manifest'] as Map<String, dynamic>)['format_version'] =
          BackupManifest.currentFormatVersion + 1;
      final Uint8List newer = Uint8List.fromList(
        GZipEncoder().encode(utf8.encode(jsonEncode(decoded)))!,
      );

      expect(() => BackupCodec.decode(newer),
          _fails(BackupFailureType.unsupportedVersion));
    });

    test('rejects empty and non-backup bytes', () {
      expect(() => BackupCodec.decode(Uint8List(0)),
          _fails(BackupFailureType.emptyPayload));
      expect(
        () => BackupCodec.decode(Uint8List.fromList(<int>[1, 2, 3, 4, 5])),
        _fails(BackupFailureType.unreadable),
      );
    });

    test('suggests a file name that names the company and the minute', () {
      final CompanyBackup backup = _sample();
      final String name = BackupCodec.suggestedFileName(backup.manifest);

      expect(name, startsWith('hesaby-11111111-'));
      expect(name, endsWith(BackupCodec.fileExtension));
      expect(
        BackupCodec.suggestedFileName(backup.manifest),
        name,
        reason: 'the same backup must always suggest the same name',
      );
    });
  });
}
