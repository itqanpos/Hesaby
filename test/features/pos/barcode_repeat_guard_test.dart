// test/features/pos/barcode_repeat_guard_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/domain/services/barcode_repeat_guard.dart';

void main() {
  test('نفس الباركود بيتعدى مرة واحدة جوه النافذة', () {
    final BarcodeRepeatGuard guard = BarcodeRepeatGuard();
    final DateTime t0 = DateTime(2026, 12, 31, 13, 0, 0);

    expect(guard.shouldAccept('6221031001234', now: t0), isTrue);
    expect(
      guard.shouldAccept(
        '6221031001234',
        now: t0.add(const Duration(milliseconds: 200)),
      ),
      isFalse,
    );
    expect(
      guard.shouldAccept(
        '6221031001234',
        now: t0.add(const Duration(milliseconds: 900)),
      ),
      isFalse,
    );
  });

  test('بعد ما النافذة تخلص نفس الباركود بيتقبل تاني', () {
    final BarcodeRepeatGuard guard = BarcodeRepeatGuard();
    final DateTime t0 = DateTime(2026, 12, 31, 13, 0, 0);

    expect(guard.shouldAccept('111', now: t0), isTrue);
    expect(
      guard.shouldAccept('111', now: t0.add(const Duration(seconds: 2))),
      isTrue,
    );
  });

  test('باركود مختلف بيتقبل على طول', () {
    final BarcodeRepeatGuard guard = BarcodeRepeatGuard();
    final DateTime t0 = DateTime(2026, 12, 31, 13, 0, 0);

    expect(guard.shouldAccept('111', now: t0), isTrue);
    expect(
      guard.shouldAccept(
        '222',
        now: t0.add(const Duration(milliseconds: 100)),
      ),
      isTrue,
    );
  });

  test('القيمة الفاضية أو المسافات بتترفض', () {
    final BarcodeRepeatGuard guard = BarcodeRepeatGuard();
    expect(guard.shouldAccept(''), isFalse);
    expect(guard.shouldAccept('   '), isFalse);
  });

  test('المسافات حوالين الباركود بتتشال قبل المقارنة', () {
    final BarcodeRepeatGuard guard = BarcodeRepeatGuard();
    final DateTime t0 = DateTime(2026, 12, 31, 13, 0, 0);

    expect(guard.shouldAccept(' 555 ', now: t0), isTrue);
    expect(
      guard.shouldAccept(
        '555',
        now: t0.add(const Duration(milliseconds: 300)),
      ),
      isFalse,
    );
  });

  test('reset بينسى آخر قيمة', () {
    final BarcodeRepeatGuard guard = BarcodeRepeatGuard();
    final DateTime t0 = DateTime(2026, 12, 31, 13, 0, 0);

    expect(guard.shouldAccept('777', now: t0), isTrue);
    guard.reset();
    expect(
      guard.shouldAccept(
        '777',
        now: t0.add(const Duration(milliseconds: 100)),
      ),
      isTrue,
    );
  });
}
