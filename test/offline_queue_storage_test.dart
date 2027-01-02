// test/offline_queue_storage_test.dart
//
// «مش عايز الفواتير أو أي عملية تضيع» — محمد.
//
// الطابور كان بيبلع فشل الحفظ: `setString` بترجّع false (مساحة ممتلئة على
// أندرويد) والكود كان بيسجّل الخطأ ويكمّل، فالعملية تتحسب متسجلة وهي في الرام
// بس. النتيجة: ريسيت بيتطبع، السلة بتتفضّى، والبيعة تضيع مع أول قفل للتطبيق.
//
// الاختبارات دي بتثبّت: الفشل بيوصل للشاري، والذاكرة بترجع زي ما كانت، وآخر
// نسخة سليمة بتنجّي الطابور لو الملف اتلف.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hesabi/core/network/operation_queue.dart';
import 'package:hesabi/core/network/pending_operation.dart';

const String _storageKey = 'hesabi.offline.queue.v1';
const String _backupKey = 'hesabi.offline.queue.v1.backup';

PendingOperation _op(String uuid) => PendingOperation(
      clientUuid: uuid,
      type: PendingOperationType.sale,
      companyId: 'co-1',
      payload: <String, Object?>{'branch_id': 'b-1'},
      createdAt: DateTime(2027, 1, 2, 9),
    );

Future<SharedPreferences> _prefs([Map<String, Object>? seed]) async {
  SharedPreferences.setMockInitialValues(seed ?? <String, Object>{});
  return SharedPreferences.getInstance();
}

void main() {
  group('فشل التخزين', () {
    test('enqueue بيرمي والتخزين رفض، والعملية مش في الذاكرة', () async {
      final SharedPreferences prefs = await _prefs();
      final OperationQueue queue = OperationQueue(
        prefs,
        persist: (String key, String value) async => false,
      );
      await queue.load();

      await expectLater(
        queue.enqueue(_op('sale-1')),
        throwsA(isA<OperationQueueStorageException>()),
      );

      // مش في الذاكرة: الشاشة مش هتطبع ريسيت ولا تفضّي السلة على بيعة مش
      // متسجلة.
      expect(queue.all(), isEmpty);
      expect(queue.countForCompany('co-1'), 0);
      // ومش على الجهاز كمان.
      expect(prefs.getString(_storageKey), isNull);
    });

    test('لو التخزين رمى استثناء بدل ما يرجّع false، نفس المعالجة', () async {
      final SharedPreferences prefs = await _prefs();
      final OperationQueue queue = OperationQueue(
        prefs,
        persist: (String key, String value) async =>
            throw StateError('disk full'),
      );
      await queue.load();

      await expectLater(
        queue.enqueue(_op('sale-1')),
        throwsA(isA<OperationQueueStorageException>()),
      );
      expect(queue.all(), isEmpty);
    });

    test('بعد فشل، محاولة تانية ناجحة بتسجّل العملية عادي', () async {
      final SharedPreferences prefs = await _prefs();
      bool fail = true;
      final OperationQueue queue = OperationQueue(
        prefs,
        persist: (String key, String value) async {
          if (fail) return false;
          return prefs.setString(key, value);
        },
      );
      await queue.load();

      await expectLater(
        queue.enqueue(_op('sale-1')),
        throwsA(isA<OperationQueueStorageException>()),
      );

      fail = false;
      await queue.enqueue(_op('sale-1'));

      expect(queue.countForCompany('co-1'), 1);
      expect(prefs.getString(_storageKey), isNotNull);
    });

    test('عملية كانت في الطابور: الفشل بيرجّعها زي ما كانت', () async {
      final SharedPreferences prefs = await _prefs();
      final OperationQueue queue = OperationQueue(prefs);
      await queue.load();
      await queue.enqueue(_op('sale-1'));

      // نفس المفتاح بتعديل، والتخزين يرفض.
      final OperationQueue failing = OperationQueue(
        prefs,
        persist: (String key, String value) async => false,
      );
      await failing.load();
      await expectLater(
        failing.enqueue(_op('sale-1').copyWith(attemptCount: 3)),
        throwsA(isA<OperationQueueStorageException>()),
      );

      expect(failing.byUuid('sale-1')?.attemptCount, 0);
    });
  });

  group('النسخة الاحتياطية', () {
    test('ملف تالف بترجع من النسخة السليمة بدل ما الطابور يتمسح', () async {
      final SharedPreferences prefs = await _prefs();
      final OperationQueue queue = OperationQueue(prefs);
      await queue.load();
      await queue.enqueue(_op('sale-1'));
      // الكتابة التانية بتخلي نسخة فيها sale-1 في الـbackup.
      await queue.enqueue(_op('sale-2'));

      expect(prefs.getString(_backupKey), isNotNull);

      // الملف الأساسي اتلف (كتابة اتقطعت، أو قرص فيه مشكلة).
      await prefs.setString(_storageKey, '{not json');

      final OperationQueue restored = OperationQueue(prefs);
      await restored.load();

      expect(restored.byUuid('sale-1'), isNotNull);
      // الملف الأساسي اترجّع سليم تاني.
      expect(prefs.getString(_storageKey), isNot('{not json'));
    });

    test('نسخة بمخطط قديم بترجع للاحتياطي كمان', () async {
      final SharedPreferences prefs = await _prefs();
      final OperationQueue queue = OperationQueue(prefs);
      await queue.load();
      await queue.enqueue(_op('sale-1'));
      await queue.enqueue(_op('sale-2'));

      await prefs.setString(
        _storageKey,
        '{"version": 99, "operations": []}',
      );

      final OperationQueue restored = OperationQueue(prefs);
      await restored.load();

      expect(restored.byUuid('sale-1'), isNotNull);
    });

    test('من غير نسخة احتياطية وسخة: الطابور بيتفضّى زي الأول', () async {
      final SharedPreferences prefs = await _prefs(<String, Object>{
        _storageKey: '{not json',
      });

      final OperationQueue queue = OperationQueue(prefs);
      await queue.load();

      expect(queue.all(), isEmpty);
      expect(prefs.getString(_storageKey), isNull);
    });
  });
}
