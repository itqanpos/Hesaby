// test/features/sales/sale_return_guards_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/domain/entities/sale_return.dart';

/// A return moves money back out of the till, so the rules that decide
/// *whether* it can be edited, confirmed or written off against a customer
/// balance are pinned here.
void main() {
  SaleReturn build({
    String status = ReturnStatus.draft,
    String refundMethod = RefundMethod.creditNote,
    String? customerId = 'customer-1',
    String? saleId = 'sale-1',
    String? returnNumber,
    String? notes,
    DateTime? confirmedAt,
    DateTime? cancelledAt,
    double total = 120,
  }) {
    return SaleReturn(
      id: 'return-1',
      companyId: 'company-1',
      branchId: 'branch-1',
      saleId: saleId,
      customerId: customerId,
      returnNumber: returnNumber,
      returnDate: DateTime(2026, 2, 10),
      status: status,
      subtotal: 120,
      discount: 0,
      taxAmount: 0,
      total: total,
      refundMethod: refundMethod,
      notes: notes,
      confirmedAt: confirmedAt,
      cancelledAt: cancelledAt,
      createdAt: DateTime.utc(2026, 2, 10, 9),
      updatedAt: DateTime.utc(2026, 2, 10, 9),
    );
  }

  group('refund method', () {
    test('only a credit note with a customer touches the customer balance', () {
      expect(build(refundMethod: RefundMethod.creditNote).affectsCustomerBalance, isTrue);
      expect(
        build(refundMethod: RefundMethod.creditNote, customerId: null)
            .affectsCustomerBalance,
        isFalse,
      );
      expect(build(refundMethod: RefundMethod.cash).affectsCustomerBalance, isFalse);
      expect(build(refundMethod: RefundMethod.card).affectsCustomerBalance, isFalse);
      expect(build(refundMethod: RefundMethod.none).affectsCustomerBalance, isFalse);
    });

    test('each refund method is recognised', () {
      expect(build(refundMethod: RefundMethod.cash).isCashRefund, isTrue);
      expect(build(refundMethod: RefundMethod.card).isCardRefund, isTrue);
      expect(build(refundMethod: RefundMethod.creditNote).isCreditNote, isTrue);
      expect(build(refundMethod: RefundMethod.none).isNoRefund, isTrue);
      expect(build(refundMethod: RefundMethod.none).isCashRefund, isFalse);
    });
  });

  group('status guards', () {
    test('a draft can be edited and moved on', () {
      final SaleReturn draft = build();
      expect(draft.isDraft, isTrue);
      expect(draft.canEdit, isTrue);
      expect(draft.canTransition, isTrue);
    });

    test('a confirmed return can no longer be edited', () {
      final SaleReturn confirmed = build(
        status: ReturnStatus.confirmed,
        confirmedAt: DateTime.utc(2026, 2, 10, 10),
      );
      expect(confirmed.isConfirmed, isTrue);
      expect(confirmed.canEdit, isFalse);
      expect(confirmed.canTransition, isTrue);
      expect(confirmed.wasConfirmed, isTrue);
    });

    test('a cancelled return is final', () {
      final SaleReturn cancelled = build(
        status: ReturnStatus.cancelled,
        cancelledAt: DateTime.utc(2026, 2, 10, 11),
      );
      expect(cancelled.isCancelled, isTrue);
      expect(cancelled.canEdit, isFalse);
      expect(cancelled.canTransition, isFalse);
      expect(cancelled.wasCancelled, isTrue);
    });
  });

  group('optional fields', () {
    test('a standalone return has no sale', () {
      expect(build(saleId: null).hasSale, isFalse);
      expect(build().hasSale, isTrue);
    });

    test('blank text counts as absent', () {
      expect(build(returnNumber: '   ').hasReturnNumber, isFalse);
      expect(build(returnNumber: 'RET-12').hasReturnNumber, isTrue);
      expect(build(notes: '').hasNotes, isFalse);
      expect(build(notes: 'تالف').hasNotes, isTrue);
    });
  });

  test('a return item is worth its line total', () {
    final SaleReturnItem item = SaleReturnItem(
      id: 'item-1',
      companyId: 'company-1',
      returnId: 'return-1',
      productId: 'product-1',
      unitId: 'unit-1',
      quantity: 2,
      unitPrice: 60,
      lineTotal: 120,
      createdAt: DateTime.utc(2026, 2, 10, 9),
      updatedAt: DateTime.utc(2026, 2, 10, 9),
    );

    expect(item.value, 120);
    expect(item.hasNotes, isFalse);
  });
}
