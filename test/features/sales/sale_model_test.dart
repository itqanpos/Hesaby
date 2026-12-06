// test/features/sales/sale_model_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/data/models/sale_models.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';

/// The sale row is the record the shop's money lives in, so its parser is
/// pinned here: numeric columns that arrive as strings, the amount still due,
/// and a loud failure instead of a silent zero.
void main() {
  Map<String, dynamic> row() {
    return <String, dynamic>{
      'id': 'sale-1',
      'company_id': 'company-1',
      'branch_id': 'branch-1',
      'customer_id': 'customer-1',
      'invoice_number': 'INV-0007',
      'sale_date': '2026-02-03T09:15:00Z',
      'status': SaleStatus.confirmed,
      'subtotal': 100.5,
      'discount': 0.5,
      'tax_amount': 14.0,
      'total': 114.0,
      'paid_amount': 100.0,
      'payment_status': PaymentStatus.partial,
      'notes': null,
      'created_by': 'user-1',
      'confirmed_at': '2026-02-03T09:15:00Z',
      'cancelled_at': null,
      'created_at': '2026-02-03T09:15:00Z',
      'updated_at': '2026-02-03T09:20:00Z',
    };
  }

  test('parses a complete sale row', () {
    final SaleModel model = SaleModel.fromMap(row());

    expect(model.id, 'sale-1');
    expect(model.invoiceNumber, 'INV-0007');
    expect(model.total, 114.0);
    expect(model.paidAmount, 100.0);
    expect(model.paymentStatus, PaymentStatus.partial);
    expect(model.saleDate, DateTime.utc(2026, 2, 3, 9, 15));
    expect(model.cancelledAt, isNull);
  });

  test('money columns that come back as strings are parsed', () {
    final Map<String, dynamic> map = row()
      ..['subtotal'] = '100.5'
      ..['discount'] = '0.5'
      ..['tax_amount'] = '14.00'
      ..['total'] = '114.0'
      ..['paid_amount'] = '100.0';

    final SaleModel model = SaleModel.fromMap(map);

    expect(model.subtotal, 100.5);
    expect(model.discount, 0.5);
    expect(model.taxAmount, 14.0);
    expect(model.total, 114.0);
    expect(model.paidAmount, 100.0);
  });

  test('integer money columns are widened to double', () {
    final Map<String, dynamic> map = row()
      ..['total'] = 114
      ..['paid_amount'] = 100;

    final SaleModel model = SaleModel.fromMap(map);

    expect(model.total, 114.0);
    expect(model.paidAmount, 100.0);
  });

  test('the amount due is exact and never negative', () {
    final SaleModel partial = SaleModel.fromMap(row());
    expect(partial.toEntity().amountDue, 14.0);

    final SaleModel overpaid =
        SaleModel.fromMap(row()..['paid_amount'] = 120.0);
    expect(overpaid.toEntity().amountDue, 0.0);
  });

  test('a sale with decimals keeps an exact amount due', () {
    final Map<String, dynamic> map = row()
      ..['total'] = 0.3
      ..['paid_amount'] = 0.1;

    final Sale entity = SaleModel.fromMap(map).toEntity();

    expect(entity.amountDue, 0.2);
  });

  test('a missing required money column throws instead of defaulting', () {
    final Map<String, dynamic> map = row()..remove('total');

    expect(() => SaleModel.fromMap(map), throwsA(isA<FormatException>()));
  });

  test('an unreadable money column throws', () {
    final Map<String, dynamic> map = row()..['paid_amount'] = 'oops';

    expect(() => SaleModel.fromMap(map), throwsA(isA<FormatException>()));
  });

  test('a sale item row parses its quantity and price', () {
    final SaleItemModel item = SaleItemModel.fromMap(<String, dynamic>{
      'id': 'item-1',
      'company_id': 'company-1',
      'sale_id': 'sale-1',
      'product_id': 'product-1',
      'unit_id': 'unit-1',
      'quantity': '3',
      'unit_price': '0.1',
      'line_total': 0.3,
      'notes': null,
      'created_at': '2026-02-03T09:15:00Z',
      'updated_at': '2026-02-03T09:15:00Z',
    });

    expect(item.quantity, 3.0);
    expect(item.unitPrice, 0.1);
    expect(item.lineTotal, 0.3);
  });

  test('a sale item without a sale id throws', () {
    expect(
      () => SaleItemModel.fromMap(<String, dynamic>{
        'id': 'item-1',
        'company_id': 'company-1',
        'product_id': 'product-1',
        'unit_id': 'unit-1',
        'quantity': 1,
        'unit_price': 1,
        'line_total': 1,
        'created_at': '2026-02-03T09:15:00Z',
        'updated_at': '2026-02-03T09:15:00Z',
      }),
      throwsA(isA<FormatException>()),
    );
  });
}
