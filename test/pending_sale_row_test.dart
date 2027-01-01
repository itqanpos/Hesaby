// test/pending_sale_row_test.dart
//
// البيعة الأوفلاين في قايمة المبيعات.
//
// قايمة «فواتير البيع» بتقرا من السيرفر وكاشه، فمن غير الصفوف دي البيعة اللي
// لسه في الطابور مالهاش أثر ظاهر لحد ما تتزامن. الاختبار بيثبّت إن الإجمالي
// اللي بيتعرض هو نفسه اللي `create_offline_sale` هيسجله: مجموع (كمية × سعر)
// − الخصم + الضريبة.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/network/pending_operation.dart';
import 'package:hesabi/features/sales/domain/pending_sale_row.dart';

PendingOperation _op({
  String clientUuid = 'uuid-1',
  PendingOperationType type = PendingOperationType.sale,
  String companyId = 'co-1',
  Map<String, Object?>? payload,
  PendingOperationStatus status = PendingOperationStatus.pending,
  DateTime? createdAt,
  String? lastError,
}) =>
    PendingOperation(
      clientUuid: clientUuid,
      type: type,
      companyId: companyId,
      payload: payload ??
          <String, Object?>{
            'branch_id': 'br-1',
            'customer_id': 'cust-1',
            'sale_date': '2027-01-01T10:30:00.000Z',
            'items': <Map<String, Object?>>[
              <String, Object?>{
                'product_id': 'p1',
                'unit_id': 'u1',
                'quantity': 2,
                'unit_price': 50.0,
              },
              <String, Object?>{
                'product_id': 'p2',
                'unit_id': 'u1',
                'quantity': 1,
                'unit_price': 20.0,
              },
            ],
            'discount': 5.0,
            'tax_amount': 0.0,
            'paid_amount': 115.0,
            'payment_method': 'cash',
          },
      createdAt: createdAt ?? DateTime(2027, 1, 1, 12),
      status: status,
      lastError: lastError,
    );

void main() {
  group('عملية طابور → صف عرض', () {
    test('الإجمالي بنفس معادلة السيرفر (مجموع − خصم + ضريبة)', () {
      final PendingSaleRow row = pendingSaleRowFrom(_op())!;

      // 2×50 + 1×20 = 120 − 5 خصم = 115
      expect(row.total, 115);
      expect(row.itemCount, 2);
      expect(row.clientUuid, 'uuid-1');
      expect(row.customerId, 'cust-1');
    });

    test('مدفوع كامل = paid', () {
      expect(pendingSaleRowFrom(_op())!.paymentStatus, 'paid');
    });

    test('مدفوع جزء = partial', () {
      final PendingOperation op = _op(
        payload: <String, Object?>{
          'sale_date': '2027-01-01T10:30:00.000Z',
          'items': <Map<String, Object?>>[
            <String, Object?>{'quantity': 1, 'unit_price': 100.0},
          ],
          'discount': 0,
          'tax_amount': 0,
          'paid_amount': 40.0,
        },
      );

      expect(pendingSaleRowFrom(op)!.paymentStatus, 'partial');
    });

    test('آجل = unpaid', () {
      final PendingOperation op = _op(
        payload: <String, Object?>{
          'sale_date': '2027-01-01T10:30:00.000Z',
          'items': <Map<String, Object?>>[
            <String, Object?>{'quantity': 1, 'unit_price': 100.0},
          ],
          'discount': 0,
          'tax_amount': 14,
          'paid_amount': 0,
        },
      );

      final PendingSaleRow row = pendingSaleRowFrom(op)!;
      expect(row.paymentStatus, 'unpaid');
      expect(row.total, 114, reason: 'الضريبة بتتضاف على الإجمالي');
    });

    test('عميل فاضي بيتحوّل لـnull مش سلسلة فاضية', () {
      final PendingOperation op = _op(
        payload: <String, Object?>{
          'sale_date': '2027-01-01T10:30:00.000Z',
          'customer_id': '  ',
          'items': <Map<String, Object?>>[],
          'paid_amount': 0,
        },
      );

      expect(pendingSaleRowFrom(op)!.customerId, isNull);
    });

    test('تاريخ غير مفهوم بيرجع لتاريخ الإدخال في الطابور', () {
      final DateTime createdAt = DateTime(2027, 1, 1, 9, 15);
      final PendingOperation op = _op(
        createdAt: createdAt,
        payload: <String, Object?>{
          'sale_date': 'مش تاريخ',
          'items': <Map<String, Object?>>[],
          'paid_amount': 0,
        },
      );

      expect(pendingSaleRowFrom(op)!.saleDate, createdAt);
    });

    test('العملية الفاشلة بتوصل بحالتها للصف', () {
      final PendingSaleRow row = pendingSaleRowFrom(
        _op(status: PendingOperationStatus.failed, lastError: 'insufficient stock'),
      )!;

      expect(row.failed, isTrue);
      expect(row.lastError, 'insufficient stock');
    });

    test('عملية مش بيعة مالهاش صف', () {
      expect(
        pendingSaleRowFrom(_op(type: PendingOperationType.expense)),
        isNull,
      );
    });
  });

  group('قايمة صفوف الشركة', () {
    test('بتاخد بيع الشركة بس وترتب الأحدث الأول', () {
      final List<PendingOperation> ops = <PendingOperation>[
        _op(
          clientUuid: 'old',
          createdAt: DateTime(2027, 1, 1, 9),
          payload: <String, Object?>{
            'sale_date': '2027-01-01T09:00:00.000Z',
            'items': <Map<String, Object?>>[],
            'paid_amount': 0,
          },
        ),
        _op(
          clientUuid: 'new',
          createdAt: DateTime(2027, 1, 1, 18),
          payload: <String, Object?>{
            'sale_date': '2027-01-01T18:00:00.000Z',
            'items': <Map<String, Object?>>[],
            'paid_amount': 0,
          },
        ),
        _op(clientUuid: 'other-company', companyId: 'co-2'),
        _op(
          clientUuid: 'expense',
          type: PendingOperationType.expense,
        ),
      ];

      final List<PendingSaleRow> rows =
          pendingSaleRows(ops, companyId: 'co-1');

      expect(rows.map((PendingSaleRow r) => r.clientUuid),
          <String>['new', 'old']);
    });

    test('طابور فاضي = قايمة فاضية', () {
      expect(pendingSaleRows(<PendingOperation>[], companyId: 'co-1'), isEmpty);
    });
  });
}
