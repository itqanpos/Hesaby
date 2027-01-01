// test/core/storage/storage_pressure_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/storage/storage_pressure.dart';

void main() {
  group('StoragePressure.levelFor', () {
    test('بلا سقف يعني ok مهما كان الحجم', () {
      expect(
        StoragePressure.levelFor(usedBytes: 999999999, limitBytes: 0),
        StoragePressureLevel.ok,
      );
    });

    test('تحت نسبة التنبيه يبقى ok', () {
      const int limit = StorageLimits.offlineLimitBytes;
      expect(
        StoragePressure.levelFor(usedBytes: limit ~/ 2, limitBytes: limit),
        StoragePressureLevel.ok,
      );
    });

    test('عند نسبة التنبيه بالظبط يبقى warning', () {
      const int limit = StorageLimits.offlineLimitBytes;
      final int used = (limit * StorageLimits.warningRatio).ceil();
      expect(
        StoragePressure.levelFor(usedBytes: used, limitBytes: limit),
        StoragePressureLevel.warning,
      );
    });

    test('عند السقف أو فوقه يبقى full', () {
      const int limit = StorageLimits.offlineLimitBytes;
      expect(
        StoragePressure.levelFor(usedBytes: limit, limitBytes: limit),
        StoragePressureLevel.full,
      );
      expect(
        StoragePressure.levelFor(usedBytes: limit + 1, limitBytes: limit),
        StoragePressureLevel.full,
      );
    });
  });

  test('النسب والمساحة الفاضية', () {
    const StoragePressure pressure = StoragePressure(
      usedBytes: 25,
      limitBytes: 100,
      level: StoragePressureLevel.ok,
    );
    expect(pressure.ratio, 0.25);
    expect(pressure.freeBytes, 75);
    expect(pressure.isUnlimited, isFalse);
  });

  test('المساحة الفاضية مابتنزلش تحت الصفر', () {
    const StoragePressure pressure = StoragePressure(
      usedBytes: 120,
      limitBytes: 100,
      level: StoragePressureLevel.full,
    );
    expect(pressure.freeBytes, 0);
  });

  test('unlimited مش بيقسم على صفر', () {
    expect(StoragePressure.unlimited.ratio, 0);
    expect(StoragePressure.unlimited.freeBytes, 0);
    expect(StoragePressure.unlimited.isUnlimited, isTrue);
  });

  test('المقارنة بالحالة', () {
    const StoragePressure a = StoragePressure(
      usedBytes: 10,
      limitBytes: 100,
      level: StoragePressureLevel.ok,
    );
    const StoragePressure b = StoragePressure(
      usedBytes: 10,
      limitBytes: 100,
      level: StoragePressureLevel.ok,
    );
    const StoragePressure c = StoragePressure(
      usedBytes: 11,
      limitBytes: 100,
      level: StoragePressureLevel.ok,
    );
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a == c, isFalse);
  });
}
