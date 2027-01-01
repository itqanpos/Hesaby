// test/core/storage/indexed_db_blob_store_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_client_memory.dart';

import 'package:hesabi/core/storage/indexed_db_blob_store.dart';
import 'package:hesabi/core/storage/local_blob_store.dart';
import 'package:hesabi/core/storage/storage_pressure.dart';

void main() {
  final IdbFactory factory = idbFactoryMemory;
  int databaseCounter = 0;

  String nextDatabaseName() {
    databaseCounter++;
    return 'hesabi_test_$databaseCounter';
  }

  test('حفظ وقراءة نص عربي', () async {
    final IndexedDbLocalBlobStore store =
        IndexedDbLocalBlobStore(factory, databaseName: nextDatabaseName());
    await store.open();

    expect(await store.read('hesabi.offline.queue.v1'), isNull);

    const String payload = '{"version":1,"operations":[{"notes":"فاتورة بيع"}]}';
    await store.write('hesabi.offline.queue.v1', payload);
    expect(await store.read('hesabi.offline.queue.v1'), payload);

    await store.close();
  });

  test('الاستبدال بيحدّث الحجم، والمسح بيرجّعه صفر', () async {
    final IndexedDbLocalBlobStore store =
        IndexedDbLocalBlobStore(factory, databaseName: nextDatabaseName());
    await store.open();

    await store.write('a', 'abc');
    expect(store.usedBytes, 3);

    await store.write('a', 'abcdef');
    expect(store.usedBytes, 6);

    await store.delete('a');
    expect(store.usedBytes, 0);
    expect(await store.read('a'), isNull);

    await store.close();
  });

  test('المفاتيح بترجع اللي اتكتب بس', () async {
    final IndexedDbLocalBlobStore store =
        IndexedDbLocalBlobStore(factory, databaseName: nextDatabaseName());
    await store.open();

    await store.write('hesabi.cache.products.c1', '[]');
    await store.write('hesabi.sales.cache.v1.c1', '[]');

    final List<String> keys = await store.keys();
    expect(keys.toSet(), <String>{
      'hesabi.cache.products.c1',
      'hesabi.sales.cache.v1.c1',
    });

    await store.close();
  });

  test('السقف بيرمي والقديم بيفضل زي ما هو', () async {
    final IndexedDbLocalBlobStore store = IndexedDbLocalBlobStore(
      factory,
      databaseName: nextDatabaseName(),
      limitBytes: 10,
    );
    await store.open();

    await store.write('a', '123456');
    await expectLater(
      store.write('b', '123456'),
      throwsA(isA<LocalStorageFullException>()),
    );

    expect(await store.read('b'), isNull);
    expect(await store.read('a'), '123456');
    expect(store.usedBytes, 6);
    expect(store.pressure.level, StoragePressureLevel.ok);

    await store.close();
  });

  test('حالة المساحة بتتبعت للمستمعين', () async {
    final IndexedDbLocalBlobStore store = IndexedDbLocalBlobStore(
      factory,
      databaseName: nextDatabaseName(),
      limitBytes: 100,
    );
    await store.open();

    final Future<List<StoragePressureLevel>> collected = store
        .watchPressure()
        .take(3)
        .map((StoragePressure p) => p.level)
        .toList();

    await store.write('a', 'x' * 80);
    await store.write('b', 'x' * 20);

    expect(
      await collected,
      <StoragePressureLevel>[
        StoragePressureLevel.ok,
        StoragePressureLevel.warning,
        StoragePressureLevel.full,
      ],
    );

    await store.close();
  });

  test('الحجم بيفضل صح بعد إعادة الفتح', () async {
    final String name = nextDatabaseName();
    final IndexedDbLocalBlobStore first =
        IndexedDbLocalBlobStore(factory, databaseName: name);
    await first.open();
    await first.write('a', 'abcdef');
    await first.close();

    final IndexedDbLocalBlobStore second =
        IndexedDbLocalBlobStore(factory, databaseName: name);
    await second.open();

    expect(await second.read('a'), 'abcdef');
    expect(second.usedBytes, 6);

    await second.close();
  });

  test('البيانات بتفضل بعد إعادة الفتح حتى لو الحجم اتوه', () async {
    final String name = nextDatabaseName();
    final IndexedDbLocalBlobStore first =
        IndexedDbLocalBlobStore(factory, databaseName: name);
    await first.open();
    await first.write('hesabi.cache.products.c9', '{"v":1}');
    await first.close();

    final IndexedDbLocalBlobStore second =
        IndexedDbLocalBlobStore(factory, databaseName: name);
    await second.open();
    expect(await second.read('hesabi.cache.products.c9'), '{"v":1}');
    await second.close();
  });
}
