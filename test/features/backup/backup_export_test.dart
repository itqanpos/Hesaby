// test/features/backup/backup_export_test.dart

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/backup/domain/entities/backup_export.dart';
import 'package:hesabi/features/backup/domain/entities/backup_manifest.dart';
import 'package:hesabi/features/backup/domain/entities/company_backup.dart';
import 'package:hesabi/features/backup/domain/services/backup_codec.dart';

/// A real response from `company_backup_export`, captured against a synthetic
/// company. It is the contract between the SQL function and this app: if the
/// function changes shape, this test fails before the app does.
Map<String, dynamic> _fixture() {
  final String raw =
      File('test/features/backup/fixtures/export_v1.json').readAsStringSync();
  return jsonDecode(raw) as Map<String, dynamic>;
}

void main() {
  group('BackupExport', () {
    test('reads the server manifest and payload', () {
      final BackupExport export = BackupExport.fromRpc(_fixture());

      expect(export.formatVersion, 1);
      expect(export.registryVersion, 1);
      expect(export.mode, 'single-statement');
      expect(export.companyId, '11111111-1111-1111-1111-111111111111');
      expect(export.companyName, 'شركة محمد');
      expect(export.tables['products']!.length, 2);
      expect(
        export.tables['products']!.map((Map<String, dynamic> r) => r['name']),
        containsAll(<String>['صنف أ', 'صنف ب']),
      );
      expect(export.rowCounts['products'], 2);
      expect(export.totalRows, 10);
    });

    test('reports a partial export instead of hiding it', () {
      final BackupExport export = BackupExport.fromRpc(_fixture());

      expect(export.isPartial, isTrue);
      expect(export.skippedTables['inventory_balances'], isNotNull);
      expect(export.unregisteredTables, <String>['stock_counts']);
      // An owner export leaves nothing out by role: the skips are all by
      // design, so only the unregistered table makes the file partial.
      expect(export.gapTables, isEmpty);
    });

    test('a response with nothing missing is not partial', () {
      final Map<String, dynamic> raw = _fixture();
      final Map<String, dynamic> manifest =
          Map<String, dynamic>.from(raw['manifest'] as Map);
      manifest['unregistered_tables'] = <String>[];
      final BackupExport export = BackupExport.fromRpc(
        <String, dynamic>{'manifest': manifest, 'tables': raw['tables']},
      );

      expect(export.isPartial, isFalse);
    });

    test('a role-gated table is a gap, a derived table is not', () {
      final BackupExport admin = BackupExport.fromRpc(
        jsonDecode(
          File('test/features/backup/fixtures/export_v1_admin_gap.json')
              .readAsStringSync(),
        ) as Map<String, dynamic>,
      );

      expect(admin.gapTables['salaries'], 'owner only');
      expect(admin.skippedTables['inventory_balances'], isNotNull);
      expect(admin.isPartial, isTrue);
    });

    test('carries the derived columns and the reconciliation anchors', () {
      final BackupExport export = BackupExport.fromRpc(_fixture());

      expect(export.derivedColumns['customers'], <String>['balance']);
      expect(export.fingerprint['sales']!['total'], 100);
      expect(export.fingerprint['stock_movements']!['quantity'], 10);
      expect(export.fingerprint['customers']!['balance'], 60);
    });

    test('builds a manifest whose checksum matches the payload it carries', () {
      final CompanyBackup backup =
          BackupExport.fromRpc(_fixture()).toCompanyBackup(appVersion: 'test');

      expect(backup.manifest.appVersion, 'test');
      expect(
        backup.manifest.payloadSha256,
        BackupCodec.checksumOf(backup.tables),
      );
      // The gap facts survive the trip into the file header.
      expect(backup.manifest.isPartial, isTrue);
      expect(backup.manifest.unregisteredTables, <String>['stock_counts']);
    });

    test('refuses a response that is not a backup', () {
      expect(
        () => BackupExport.fromRpc(<String, dynamic>{'tables': <String, dynamic>{}}),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => BackupExport.fromRpc(<String, dynamic>{
          'manifest': <String, dynamic>{},
          'tables': <String, dynamic>{'products': 'not a list'},
        }),
        throwsA(isA<FormatException>()),
      );
    });

    test('empty tables stay empty rather than becoming null', () {
      final BackupExport export = BackupExport.fromRpc(_fixture());

      expect(export.tables['sale_items'], isEmpty);
      expect(export.rowCounts['sale_items'], 0);
    });

    test('the manifest keeps the format version it was written with', () {
      final BackupExport export = BackupExport.fromRpc(_fixture());
      final BackupManifest manifest =
          export.toCompanyBackup(appVersion: 'x').manifest;

      expect(manifest.formatVersion, export.formatVersion);
      expect(manifest.createdAt.toUtc(),
          DateTime.utc(2026, 12, 10, 17, 21, 13, 104, 187));
    });
  });
}
