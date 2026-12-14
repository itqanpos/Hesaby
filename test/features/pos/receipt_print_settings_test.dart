// اختبارات ربط إعدادات الطباعة بالإيصال: رمز العملة، الـQR، وبلوك
// الرصيد السابق. الباج الأصلي: الإعدادات كانت مفعّلة والقالب بيتجاهلها.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/domain/entities/receipt.dart';

Receipt _receipt({
  double discount = 0,
  double? previousBalance,
  String? customerName,
  bool showQrOnPrint = true,
}) {
  return Receipt(
    saleId: 's1',
    invoiceNumber: 'INV-1',
    dateTime: DateTime(2026, 12, 14),
    companyName: 'شركة',
    branchName: 'فرع',
    lines: const <ReceiptLine>[
      ReceiptLine(
        productName: 'أرز',
        unitName: 'كيلو',
        quantity: 1,
        unitPrice: 32,
        lineTotal: 32,
      ),
    ],
    subtotal: 32,
    discount: discount,
    taxAmount: 0,
    total: 32 - discount,
    paidAmount: 32,
    customerName: customerName,
    previousBalance: previousBalance,
    showQrOnPrint: showQrOnPrint,
  );
}

void main() {
  test('QR printing defaults to on and can be turned off', () {
    expect(_receipt().showQrOnPrint, isTrue);
    expect(_receipt(showQrOnPrint: false).showQrOnPrint, isFalse);
  });

  test('discount row is printed only when there is a discount', () {
    expect(_receipt().hasDiscountToPrint, isFalse);
    expect(_receipt(discount: 16).hasDiscountToPrint, isTrue);
  });

  test('previous-balance block needs a customer and a non-zero balance', () {
    expect(_receipt(previousBalance: 50).hasPreviousBalanceBlock, isFalse);
    expect(
      _receipt(previousBalance: 50, customerName: 'محمد')
          .hasPreviousBalanceBlock,
      isTrue,
    );
    expect(
      _receipt(previousBalance: 0, customerName: 'محمد')
          .hasPreviousBalanceBlock,
      isFalse,
    );
  });

  test('copyWith keeps the QR setting unless it is overridden', () {
    final Receipt off = _receipt(showQrOnPrint: false);
    expect(off.copyWith(paidAmount: 10).showQrOnPrint, isFalse);
    expect(off.copyWith(showQrOnPrint: true).showQrOnPrint, isTrue);
  });
}
