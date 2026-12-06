// test/features/sales/sale_return_model_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/data/models/sale_return_model.dart';
import 'package:hesabi/features/sales/domain/entities/sale_return.dart';

/// A malformed row used to crash the returns screen; the model now either
/// parses the value or throws a FormatException the repository maps.
void main() {
  Map<String, dynamic> row() {
    return <String, dynamic>{
      'id': 'return-1',
      'company_id': 'company-1',
      'branch_id': 'branch-1',
      'sale_id': 'sale-1',
      'customer_id': 'customer-1',
      'return_number': 'RET-0001',
      'return_date': '2026-02-03',
      'status': ReturnStatus.confirmed,
      'subtotal': 100.5,
      'discount': 0.5,
      'tax_amount': 14.0,
      'total': 114.0,
      'refund_method': RefundMethod.cash,
      'notes': '  ',
      'created_by': 'user-1',
      'confirmed_at': '2026-02-03T10:30:00Z',
      'cancelled_at': null,
      'created_at': '2026-02-03T09:00:00Z',
      'updated_at': '2026-02-03T10:30:00Z',
    };
  }

  test('parses a complete row', () {
    final SaleReturnModel model = SaleReturnModel.fromMap(row());

    expect(model.id, 'return-1');
    expect(model.status, ReturnStatus.confirmed);
    expect(model.refundMethod, RefundMethod.cash);
    expect(model.subtotal, 100.5);
    expect(model.total, 114.0);
    expect(model.returnDate, DateTime.utc(2026, 2, 3));
    expect(model.confirmedAt, DateTime.utc(2026, 2, 3, 10, 30));
    expect(model.cancelledAt, isNull);
    // A blank note is the same as no note.
    expect(model.notes, isNull);
  });

  test('numeric columns that come back as strings are parsed', () {
    final Map<String, dynamic> map = row()
      ..['subtotal'] = '100.5'
      ..['discount'] = '0.5'
      ..['tax_amount'] = '14.00'
      ..['total'] = '114.0';

    final SaleReturnModel model = SaleReturnModel.fromMap(map);

    expect(model.subtotal, 100.5);
    expect(model.discount, 0.5);
    expect(model.taxAmount, 14.0);
    expect(model.total, 114.0);
  });

  test('integer numerics are widened to double', () {
    final Map<String, dynamic> map = row()
      ..['subtotal'] = 100
      ..['total'] = 114;

    final SaleReturnModel model = SaleReturnModel.fromMap(map);

    expect(model.subtotal, 100.0);
    expect(model.total, 114.0);
  });

  test('a standalone return has no sale', () {
    final Map<String, dynamic> map = row()..['sale_id'] = null;

    final SaleReturnModel model = SaleReturnModel.fromMap(map);

    expect(model.saleId, isNull);
    expect(model.toEntity().hasSale, isFalse);
  });

  test('the return date drops the time part', () {
    final Map<String, dynamic> map = row()
      ..['return_date'] = '2026-02-03T23:45:00Z';

    final SaleReturnModel model = SaleReturnModel.fromMap(map);

    expect(model.returnDate, DateTime.utc(2026, 2, 3));
  });

  test('a missing required column throws instead of defaulting to zero', () {
    final Map<String, dynamic> map = row()..remove('total');

    expect(
      () => SaleReturnModel.fromMap(map),
      throwsA(isA<FormatException>()),
    );
  });

  test('an unparseable numeric throws instead of defaulting to zero', () {
    final Map<String, dynamic> map = row()..['total'] = 'not a number';

    expect(
      () => SaleReturnModel.fromMap(map),
      throwsA(isA<FormatException>()),
    );
  });

  test('a missing id throws', () {
    final Map<String, dynamic> map = row()..['id'] = '';

    expect(
      () => SaleReturnModel.fromMap(map),
      throwsA(isA<FormatException>()),
    );
  });

  test('a credit note against a customer affects his balance', () {
    final Map<String, dynamic> map = row()
      ..['refund_method'] = RefundMethod.creditNote;

    final SaleReturn entity = SaleReturnModel.fromMap(map).toEntity();

    expect(entity.isCreditNote, isTrue);
    expect(entity.affectsCustomerBalance, isTrue);
  });

  test('a cash refund does not touch the customer balance', () {
    final SaleReturn entity = SaleReturnModel.fromMap(row()).toEntity();

    expect(entity.isCashRefund, isTrue);
    expect(entity.affectsCustomerBalance, isFalse);
  });
}
