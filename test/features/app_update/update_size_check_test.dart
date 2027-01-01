// test/features/app_update/update_size_check_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/app_update/data/update_size_check.dart';

void main() {
  group('downloadSizeError', () {
    test('ملف أكبر من الحجم المسجّل مقبول (اتعاد توقيعه بعد التسجيل)', () {
      expect(
        downloadSizeError(
          received: 77540543,
          serverTotal: 77540543,
          expectedBytes: 77489766,
        ),
        isNull,
      );
    });

    test('ملف أكبر من المتوقع من غير طول من الخادم — مقبول برضه', () {
      expect(
        downloadSizeError(received: 77540543, expectedBytes: 77489766),
        isNull,
      );
    });

    test('ملف أقل من طول الخادم — مرفوض وبيقول الرقمين', () {
      final String? error = downloadSizeError(
        received: 70000000,
        serverTotal: 77540543,
      );
      expect(error, isNotNull);
      expect(error, contains('70000000'));
      expect(error, contains('77540543'));
    });

    test('ملف أقل من الحجم المسجّل لما الخادم مابعتش طول — مرفوض', () {
      expect(
        downloadSizeError(received: 100, expectedBytes: 200),
        isNotNull,
      );
    });

    test('مفيش أي طول معروف — بنقبل', () {
      expect(downloadSizeError(received: 1234), isNull);
    });

    test('ملف فاضي — مرفوض', () {
      expect(downloadSizeError(received: 0, serverTotal: 0), isNotNull);
    });

    test('الحجم بالظبط زي طول الخادم — مقبول', () {
      expect(downloadSizeError(received: 500, serverTotal: 500), isNull);
    });
  });
}
