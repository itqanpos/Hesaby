// test/offline_stock_guard_test.dart
//
// ممنوع البيع أكتر من الموجود، أوفلاين كمان.
//
// قرار محمد (١ يناير): المتاح = رصيد الجهاز ناقص الكميات اللي في فواتير لسه
// في الطابور. الاختبار بيثبّت الحساب ده، والفرق بين «الرصيد مش معروف» و«صفر»،
// والجملة اللي الكاشير بيشوفها.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/network/pending_operation.dart';
import 'package:hesabi/features/pos/domain/offline_stock_guard.dart';

PendingOperation _sale({
  required String clientUuid,
  required List<Map<String, Object?>> items,
  String companyId = 'co-1',
  PendingOperationType type = PendingOperationType.sale,
}) =>
    PendingOperation(
      clientUuid: clientUuid,
      type: type,
      companyId: companyId,
      payload: <String, Object?>{'items': items},
      createdAt: DateTime(2027, 1, 1),
    );

void main() {
  group('المحجوز في الطابور', () {
    test('بيجمع الكميات الأساسية لنفس الصنف عبر فواتير مختلفة', () {
      final Map<String, double> reserved = reservedByProduct(
        <PendingOperation>[
          _sale(clientUuid: 'a', items: <Map<String, Object?>>[
            <String, Object?>{
              'product_id': 'p1',
              'quantity': 2,
              'base_quantity': 24,
            },
          ]),
          _sale(clientUuid: 'b', items: <Map<String, Object?>>[
            <String, Object?>{
              'product_id': 'p1',
              'quantity': 1,
              'base_quantity': 12,
            },
            <String, Object?>{
              'product_id': 'p2',
              'quantity': 3,
              'base_quantity': 3,
            },
          ]),
        ],
        companyId: 'co-1',
      );

      expect(reserved['p1'], 36);
      expect(reserved['p2'], 3);
    });

    test('حمولة قديمة من غير base_quantity بترجع للكمية نفسها', () {
      final Map<String, double> reserved = reservedByProduct(
        <PendingOperation>[
          _sale(clientUuid: 'old', items: <Map<String, Object?>>[
            <String, Object?>{'product_id': 'p1', 'quantity': 4},
          ]),
        ],
        companyId: 'co-1',
      );

      expect(reserved['p1'], 4);
    });

    test('شركة تانية أو عملية مش بيع مالهاش حجز', () {
      final Map<String, double> reserved = reservedByProduct(
        <PendingOperation>[
          _sale(
            clientUuid: 'other',
            companyId: 'co-2',
            items: <Map<String, Object?>>[
              <String, Object?>{'product_id': 'p1', 'quantity': 5},
            ],
          ),
          _sale(
            clientUuid: 'expense',
            type: PendingOperationType.expense,
            items: <Map<String, Object?>>[
              <String, Object?>{'product_id': 'p1', 'quantity': 5},
            ],
          ),
        ],
        companyId: 'co-1',
      );

      expect(reserved, isEmpty);
    });

    test('كمية صفر أو سالبة مابتتحجزش', () {
      final Map<String, double> reserved = reservedByProduct(
        <PendingOperation>[
          _sale(clientUuid: 'z', items: <Map<String, Object?>>[
            <String, Object?>{'product_id': 'p1', 'quantity': 0},
            <String, Object?>{'product_id': 'p2', 'quantity': -2},
          ]),
        ],
        companyId: 'co-1',
      );

      expect(reserved, isEmpty);
    });
  });

  group('المتاح', () {
    test('الرصيد ناقص المحجوز', () {
      expect(availableForSale(onHand: 10, reserved: 3), 7);
    });

    test('المحجوز أكتر من الرصيد = صفر، مش سالب', () {
      expect(availableForSale(onHand: 2, reserved: 5), 0);
    });

    test('رصيد مش معروف ≠ صفر', () {
      expect(availableForSale(onHand: null, reserved: 3), isNull);
    });
  });

  group('جملة الكاشير', () {
    test('بتقول المتاح وسبب النقص', () {
      final String label = availableWithQueueLabel(
        available: 24,
        reserved: 12,
        conversionFactor: 12,
        unitName: 'كرتونة',
      );

      expect(label, contains('المتاح'));
      expect(label, contains('كرتونة'));
      expect(label, contains('فاتورة معلّقة'));
      expect(label, contains('12'));
    });

    test('من غير حجز مفيش ذكر للطابور', () {
      final String label = availableWithQueueLabel(
        available: 5,
        reserved: 0,
        conversionFactor: 1,
        unitName: 'قطعة',
      );

      expect(label, 'المتاح 5');
    });
  });
}
