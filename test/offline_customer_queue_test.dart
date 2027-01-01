// test/offline_customer_queue_test.dart
//
// عميل جديد اتسجل أوفلاين.
//
// الطابور بيحفظ نوع العملية بالاسم، فإضافة نوع جديد لازم تعدّي على الحفظ
// والقراءة من جديد (لو الاسم اتغيّر أو النوع اتقرا غلط، العملية تفضل في
// الطابور للأبد ومش هتتبعت). الاختبار بيثبّت ده كمان.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/network/pending_operation.dart';

void main() {
  group('نوع «عميل جديد» في الطابور', () {
    test('بيتحفظ ويتقرا بنفس النوع والحقول', () {
      final PendingOperation op = PendingOperation(
        clientUuid: 'cust-uuid-1',
        type: PendingOperationType.customer,
        companyId: 'co-1',
        payload: <String, Object?>{
          'name': 'عميل جديد',
          'code': 'C-9',
          'phone': '01000000000',
          'email': null,
          'address': null,
          'notes': null,
          'credit_limit': 5000.0,
        },
        createdAt: DateTime(2027, 1, 1, 21, 5),
      );

      final PendingOperation back =
          PendingOperation.fromJson(op.toJson());

      expect(back.type, PendingOperationType.customer);
      expect(back.clientUuid, 'cust-uuid-1');
      expect(back.payload['name'], 'عميل جديد');
      expect(back.payload['credit_limit'], 5000.0);
      expect(back.isPending, isTrue);
    });

    test('الأنواع القديمة زي ما هي (الطابور اللي على الأجهزة مايتكسرش)', () {
      for (final PendingOperationType type in <PendingOperationType>[
        PendingOperationType.sale,
        PendingOperationType.customerPayment,
        PendingOperationType.supplierPayment,
        PendingOperationType.expense,
        PendingOperationType.saleReturn,
      ]) {
        final PendingOperation op = PendingOperation(
          clientUuid: 'u-${type.name}',
          type: type,
          companyId: 'co-1',
          payload: <String, Object?>{},
          createdAt: DateTime(2027, 1, 1),
        );

        expect(PendingOperation.fromJson(op.toJson()).type, type);
      }
    });
  });
}
