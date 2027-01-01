// lib/core/storage/legacy_local_storage_migration.dart
//
// ترحيل الطابور والكاشات من localStorage لـIndexedDB على الويب.
//
// القاعدة اللي بنمشي عليها (شوف docs/local-data-migrations.md): ممنوع نمسح
// قبل ما نتأكد إن النسخة الجديدة اتكتبت واتقرت. أي فشل بيخلّي القديم زي ما
// هو، والترحيل بيتكرر في الفتحة الجاية.

import 'local_blob_store.dart';

/// المخزن القديم (SharedPreferences / localStorage) بواجهة صغيرة.
abstract interface class LegacyStringStore {
  String? read(String key);

  Set<String> keys();

  Future<void> remove(String key);
}

/// نتيجة محاولة ترحيل واحدة.
class LegacyMigrationReport {
  const LegacyMigrationReport({
    required this.migratedKeys,
    required this.alreadyPresentKeys,
    required this.failedKeys,
    required this.bytesCopied,
    required this.skippedBecauseDone,
  });

  const LegacyMigrationReport.skipped()
      : migratedKeys = const <String>[],
        alreadyPresentKeys = const <String>[],
        failedKeys = const <String>[],
        bytesCopied = 0,
        skippedBecauseDone = true;

  final List<String> migratedKeys;
  final List<String> alreadyPresentKeys;
  final List<String> failedKeys;
  final int bytesCopied;
  final bool skippedBecauseDone;

  bool get didAnything => migratedKeys.isNotEmpty;

  bool get hasFailures => failedKeys.isNotEmpty;

  @override
  String toString() => 'LegacyMigrationReport(migrated: ${migratedKeys.length}, '
      'alreadyPresent: ${alreadyPresentKeys.length}, '
      'failed: ${failedKeys.length}, bytes: $bytesCopied, '
      'skipped: $skippedBecauseDone)';
}

/// بينسخ مفاتيح الطابور والكاشات من المخزن القديم للمخزن الجديد مرة واحدة.
class LegacyLocalStorageMigration {
  const LegacyLocalStorageMigration({
    required this.legacy,
    required this.target,
    this.markerKey = defaultMarkerKey,
    this.markerValue = '1',
  });

  /// علامة إن الترحيل خلص. وجودها معناه مفيش داعي نمسح المخزن القديم تاني.
  static const String defaultMarkerKey = 'hesabi.storage.idb_migrated.v1';

  /// مفاتيح بنسخها بنفس الاسم.
  static const List<String> exactKeys = <String>[
    'hesabi.offline.queue.v1',
  ];

  /// بادئات: أي مفتاح بيبدأ بواحد منهم بيتنقل زي ما هو.
  static const List<String> prefixes = <String>[
    'hesabi.cache.',
    'hesabi.sales.cache.',
  ];

  final LegacyStringStore legacy;
  final LocalBlobStore target;
  final String markerKey;
  final String markerValue;

  /// بيشتغل مرة واحدة؛ النداء التاني بيرجع تقرير "متخطي".
  Future<LegacyMigrationReport> run() async {
    final String? marker = await target.read(markerKey);
    if (marker == markerValue) {
      return const LegacyMigrationReport.skipped();
    }

    final List<String> migrated = <String>[];
    final List<String> alreadyPresent = <String>[];
    final List<String> failed = <String>[];
    int bytes = 0;

    for (final String key in _candidates()) {
      final String? legacyValue = legacy.read(key);
      if (legacyValue == null) continue;

      final String? existing = await target.read(key);
      if (existing != null) {
        // اتنسخ في محاولة سابقة واتقفل قبل المسح. نمسح القديم وخلاص.
        await legacy.remove(key);
        alreadyPresent.add(key);
        continue;
      }

      try {
        await target.write(key, legacyValue);
      } on Object {
        failed.add(key);
        continue;
      }

      // مش بنمسح غير بعد ما نتأكد إن اللي اتكتب هو اللي اتقرا.
      final String? written = await target.read(key);
      if (written != legacyValue) {
        failed.add(key);
        continue;
      }

      await legacy.remove(key);
      migrated.add(key);
      bytes += legacyValue.length;
    }

    if (failed.isEmpty) {
      try {
        await target.write(markerKey, markerValue);
      } on Object {
        // العلامة نفسها مش مهمة: الترحيل idempotent، وهيتكرر ويعدّي.
      }
    }

    return LegacyMigrationReport(
      migratedKeys: migrated,
      alreadyPresentKeys: alreadyPresent,
      failedKeys: failed,
      bytesCopied: bytes,
      skippedBecauseDone: false,
    );
  }

  List<String> _candidates() {
    final Set<String> candidates = <String>{...exactKeys};
    for (final String key in legacy.keys()) {
      for (final String prefix in prefixes) {
        if (key.startsWith(prefix)) {
          candidates.add(key);
          break;
        }
      }
    }
    final List<String> sorted = candidates.toList(growable: false)..sort();
    return sorted;
  }
}
