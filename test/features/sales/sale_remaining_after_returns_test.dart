import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/sales/domain/sale_paid_totals.dart';

void main() {
  group('remainingForSale بعد المرتجعات', () {
    test('مرتجع كاش كامل على فاتورة مدفوعة بالكامل: مفيش متبقي', () {
      expect(
        remainingForSale(total: 60, paidAmount: 60, payments: 0, returns: 0),
        0,
      );
    });

    test('مرتجع كامل بإشعار دائن على فاتورة مدفوعة: رصيد 60 للعميل', () {
      expect(
        remainingForSale(total: 60, paidAmount: 60, payments: 0, returns: 60),
        -60,
      );
    });

    test('مرتجع 60 على فاتورة مدفوعة 30 (30 كاش + 30 رصيد): مفيش متبقي', () {
      expect(
        remainingForSale(total: 60, paidAmount: 30, payments: 0, returns: 30),
        0,
      );
    });

    test('مرتجع جزئي 20 كاش على فاتورة مدفوعة 20: الباقي 40', () {
      expect(
        remainingForSale(total: 60, paidAmount: 20, payments: 0, returns: 0),
        40,
      );
    });
  });
}
