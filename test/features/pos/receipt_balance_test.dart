// test/features/pos/receipt_balance_test.dart
//
// أرقام الرصيد اللي بتطبع على إيصال البيع. المصدر واحد: snapshot الفاتورة اللي
// الداتابيز بتجمّده وقت التأكيد — نفس اللي شاشة تفاصيل الفاتورة وإعادة الطباعة
// بيقروا منه. الحساب القديم من رصيد السلة كان بيطلّع رصيد مختلف على نفس
// الفاتورة لما نسخة السلة تكون أقدم من صف العميل على السيرفر.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/domain/receipt_balance.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';

Sale _confirmed({
  required bool withSnapshot,
  double? previous = 50,
  double? required_ = 150,
  double? newBalance = 50,
}) {
  final DateTime at = DateTime(2026, 12, 12, 18);
  return Sale(
    id: 'sale-1',
    companyId: 'company-1',
    branchId: 'branch-1',
    saleDate: at,
    status: SaleStatus.confirmed,
    subtotal: 100,
    discount: 0,
    taxAmount: 0,
    total: 100,
    paidAmount: 100,
    paymentStatus: PaymentStatus.paid,
    createdAt: at,
    updatedAt: at,
    customerId: 'customer-1',
    invoiceNumber: 'INV-TEST-1',
    previousBalance: withSnapshot ? previous : null,
    totalRequired: withSnapshot ? required_ : null,
    newBalance: withSnapshot ? newBalance : null,
    balanceSnapshotAt: withSnapshot ? at : null,
  );
}

void main() {
  test('the invoice snapshot wins over the cart copy of the balance', () {
    // السلة شايفة رصيد صفر (نسخة قديمة)، والسيرفر جمّد 50 قبل الفاتورة.
    final ReceiptBalance balance = receiptBalanceFor(
      hasCustomer: true,
      confirmedSale: _confirmed(withSnapshot: true),
      cartCustomerBalance: 0,
      saleTotal: 100,
      settledAmount: 100,
    );

    expect(balance.fromSnapshot, isTrue);
    expect(balance.previousBalance, 50,
        reason: 'الرصيد السابق هو اللي الفاتورة جمّدته');
    expect(balance.newBalance, 50,
        reason: 'المطلوب 150 والمدفوع 100، فالرصيد 50');
  });

  test('a balance payment taken in the same sale comes off the snapshot', () {
    // الفاتورة 100، العميل دفع 300: 100 للفاتورة و200 على الرصيد القديم.
    // الـsnapshot بيتاخد وقت التأكيد قبل ما الـ200 تتسجل، فبتتخصم هنا.
    final ReceiptBalance balance = receiptBalanceFor(
      hasCustomer: true,
      confirmedSale: _confirmed(withSnapshot: true),
      cartCustomerBalance: 50,
      saleTotal: 100,
      settledAmount: 300,
      balancePaidInThisSale: 200,
    );

    expect(balance.fromSnapshot, isTrue);
    expect(balance.previousBalance, 50);
    expect(balance.newBalance, -150,
        reason: '50 + 100 − 100 − 200: العميل بقى ليه 150 عندنا');
  });

  test('no snapshot (an offline sale) falls back to the cart arithmetic', () {
    final ReceiptBalance balance = receiptBalanceFor(
      hasCustomer: true,
      confirmedSale: null,
      cartCustomerBalance: 240,
      saleTotal: 100,
      settledAmount: 100,
    );

    expect(balance.fromSnapshot, isFalse);
    expect(balance.previousBalance, 240);
    expect(balance.newBalance, 240);
  });

  test('a cash customer has no balance on either line', () {
    final ReceiptBalance balance = receiptBalanceFor(
      hasCustomer: false,
      confirmedSale: _confirmed(withSnapshot: true),
      cartCustomerBalance: 0,
      saleTotal: 100,
      settledAmount: 100,
    );

    expect(balance.previousBalance, isNull);
    expect(balance.newBalance, isNull);
    expect(balance.fromSnapshot, isFalse);
  });
}
