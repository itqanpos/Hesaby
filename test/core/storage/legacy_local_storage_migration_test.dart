// test/core/storage/legacy_local_storage_migration_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/storage/legacy_local_storage_migration.dart';
import 'package:hesabi/core/storage/local_blob_store.dart';

/// مخزن قديم في الذاكرة بنفس واجهة SharedPreferences.
class _FakeLegacyStore implements LegacyStringStore {
  _FakeLegacyStore([Map<String, String>? initial])
      : _values = <String, String>{...?initial};

  final Map<String, String> _values;

  int removeCalls = 0;

  @override
  String? read(String key) => _values[key];

  @override
  Set<String> keys() => _values.keys.toSet();

  @override
  Future<void> remove(String key) async {
    removeCalls++;
    _values.remove(key);
  }

  Map<String, String> get remaining => Map<String, String>.unmodifiable(_values);
}

void main() {
  test('بينسخ الطابور والكاشات ويمسحهم من القديم', () async {
    final _FakeLegacyStore legacy = _FakeLegacyStore(<String, String>{
      'hesabi.offline.queue.v1': '{"version":1,"operations":[]}',
      'hesabi.cache.products.c1': '[{"id":"p1"}]',
      'hesabi.sales.cache.v1.c1': '{"version":1,"sales":[]}',
      'hesabi.ui.branch': 'unrelated',
    });
    final InMemoryLocalBlobStore target = InMemoryLocalBlobStore();

    final LegacyMigrationReport report = await LegacyLocalStorageMigration(
      legacy: legacy,
      target: target,
    ).run();

    expect(report.didAnything, isTrue);
    expect(report.hasFailures, isFalse);
    expect(report.migratedKeys.length, 3);
    expect(await target.read('hesabi.offline.queue.v1'),
        '{"version":1,"operations":[]}');
    expect(await target.read('hesabi.cache.products.c1'), '[{"id":"p1"}]');
    expect(await target.read('hesabi.sales.cache.v1.c1'),
        '{"version":1,"sales":[]}');
    expect(
      await target.read(LegacyLocalStorageMigration.defaultMarkerKey),
      '1',
    );

    // المفاتيح اللي مالناش علاقة بالتخزين ده بتفضل في مكانها.
    expect(legacy.remaining.keys, <String>['hesabi.ui.branch']);
  });

  test('النداء التاني مابيعملش حاجة', () async {
    final _FakeLegacyStore legacy = _FakeLegacyStore(<String, String>{
      'hesabi.offline.queue.v1': '{"version":1,"operations":[]}',
    });
    final InMemoryLocalBlobStore target = InMemoryLocalBlobStore();
    final LegacyLocalStorageMigration migration =
        LegacyLocalStorageMigration(legacy: legacy, target: target);

    await migration.run();
    final LegacyMigrationReport second = await migration.run();

    expect(second.skippedBecauseDone, isTrue);
    expect(second.didAnything, isFalse);
  });

  test('لو الكتابة فشلت القديم بيفضل والعلامة ماتتكتبش', () async {
    final _FakeLegacyStore legacy = _FakeLegacyStore(<String, String>{
      'hesabi.offline.queue.v1': '{"version":1,"operations":[1,2,3]}',
    });
    // سقف صغير عشان الكتابة ترمي LocalStorageFullException.
    final InMemoryLocalBlobStore target = InMemoryLocalBlobStore(limitBytes: 5);

    final LegacyMigrationReport report = await LegacyLocalStorageMigration(
      legacy: legacy,
      target: target,
    ).run();

    expect(report.hasFailures, isTrue);
    expect(report.migratedKeys, isEmpty);
    expect(legacy.remaining['hesabi.offline.queue.v1'],
        '{"version":1,"operations":[1,2,3]}');
    expect(
      await target.read(LegacyLocalStorageMigration.defaultMarkerKey),
      isNull,
    );
  });

  test('مفتاح موجود في الجديد بيتشال من القديم من غير ما يتكتب تاني', () async {
    final _FakeLegacyStore legacy = _FakeLegacyStore(<String, String>{
      'hesabi.offline.queue.v1': 'old',
    });
    final InMemoryLocalBlobStore target = InMemoryLocalBlobStore();
    await target.write('hesabi.offline.queue.v1', 'new');

    final LegacyMigrationReport report = await LegacyLocalStorageMigration(
      legacy: legacy,
      target: target,
    ).run();

    expect(report.migratedKeys, isEmpty);
    expect(report.alreadyPresentKeys, <String>['hesabi.offline.queue.v1']);
    expect(await target.read('hesabi.offline.queue.v1'), 'new');
    expect(legacy.remaining, isEmpty);
  });

  test('مفيش حاجة قديمة: العلامة بتتكتب والخلاص', () async {
    final _FakeLegacyStore legacy = _FakeLegacyStore();
    final InMemoryLocalBlobStore target = InMemoryLocalBlobStore();

    final LegacyMigrationReport report = await LegacyLocalStorageMigration(
      legacy: legacy,
      target: target,
    ).run();

    expect(report.didAnything, isFalse);
    expect(report.hasFailures, isFalse);
    expect(
      await target.read(LegacyLocalStorageMigration.defaultMarkerKey),
      '1',
    );
  });
}
