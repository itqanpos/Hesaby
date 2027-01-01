// test/core/storage/local_blob_store_test.dart

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/storage/local_blob_store.dart';
import 'package:hesabi/core/storage/storage_pressure.dart';

void main() {
  group('InMemoryLocalBlobStore', () {
    test('حفظ وقراءة ومسح', () async {
      final InMemoryLocalBlobStore store = InMemoryLocalBlobStore();
      await store.open();

      expect(await store.read('missing'), isNull);

      await store.write('a', '{"x":1}');
      expect(await store.read('a'), '{"x":1}');

      await store.write('a', '{"x":2}');
      expect(await store.read('a'), '{"x":2}');

      await store.delete('a');
      expect(await store.read('a'), isNull);

      // مسح مفتاح مش موجود مش بيرمي.
      await store.delete('a');

      await store.close();
    });

    test('المفاتيح مرتبة', () async {
      final InMemoryLocalBlobStore store = InMemoryLocalBlobStore();
      await store.write('b', '1');
      await store.write('a', '1');
      expect(await store.keys(), <String>['a', 'b']);
      await store.close();
    });

    test('الحجم بيتحدث مع الكتابة والاستبدال والمسح', () async {
      final InMemoryLocalBlobStore store = InMemoryLocalBlobStore();
      await store.write('a', 'abc');
      expect(store.usedBytes, 3);

      // استبدال بنفس الطول مابيغيّرش الحجم.
      await store.write('a', 'xyz');
      expect(store.usedBytes, 3);

      await store.write('a', 'abcdef');
      expect(store.usedBytes, 6);

      await store.delete('a');
      expect(store.usedBytes, 0);

      await store.close();
    });

    test('سقف الحجم بيرمي وبيسيب القديم زي ما هو', () async {
      final InMemoryLocalBlobStore store = InMemoryLocalBlobStore(limitBytes: 10);
      await store.write('a', '123456');

      await expectLater(
        store.write('b', '123456'),
        throwsA(isA<LocalStorageFullException>()),
      );

      expect(await store.read('b'), isNull);
      expect(await store.read('a'), '123456');
      expect(store.usedBytes, 6);

      await store.close();
    });

    test('استبدال مفتاح موجود بحجم أكبر بيحسب الفرق', () async {
      final InMemoryLocalBlobStore store = InMemoryLocalBlobStore(limitBytes: 10);
      await store.write('a', '12345');
      await store.write('a', '123456789');
      expect(store.usedBytes, 9);
      expect(store.pressure.level, StoragePressureLevel.warning);

      await expectLater(
        store.write('a', '12345678901'),
        throwsA(isA<LocalStorageFullException>()),
      );
      expect(await store.read('a'), '123456789');

      await store.close();
    });

    test('حالة المساحة بتوصل للمستمعين', () async {
      final InMemoryLocalBlobStore store =
          InMemoryLocalBlobStore(limitBytes: 100);
      final List<StoragePressureLevel> levels = <StoragePressureLevel>[];
      final StreamSubscription<StoragePressure> subscription =
          store.watchPressure().listen(
                (StoragePressure pressure) => levels.add(pressure.level),
              );

      await store.write('a', 'x' * 80);
      await store.write('b', 'x' * 20);
      await Future<void>.delayed(Duration.zero);

      expect(levels, <StoragePressureLevel>[
        StoragePressureLevel.ok,
        StoragePressureLevel.warning,
        StoragePressureLevel.full,
      ]);

      await subscription.cancel();
      await store.close();
    });
  });
}
