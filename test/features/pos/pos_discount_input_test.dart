import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/domain/entities/pos_discount_input.dart';

void main() {
  group('PosDiscountInput — تحويل النسبة لمبلغ', () {
    test('10% من 305.50 = 30.55', () {
      expect(
        PosDiscountInput.amountForPercent(subtotal: 305.50, percent: 10),
        30.55,
      );
    });

    test('النسبة بتتقرب لقرشين', () {
      expect(
        PosDiscountInput.amountForPercent(subtotal: 100, percent: 33.333),
        33.33,
      );
    });

    test('إجمالي صفر أو نسبة صفر = خصم صفر', () {
      expect(
        PosDiscountInput.amountForPercent(subtotal: 0, percent: 10),
        0,
      );
      expect(
        PosDiscountInput.amountForPercent(subtotal: 200, percent: 0),
        0,
      );
    });
  });

  group('PosDiscountInput — تحويل المبلغ لنسبة', () {
    test('30.55 من 305.50 = 10%', () {
      expect(
        PosDiscountInput.percentForAmount(subtotal: 305.50, amount: 30.55),
        10,
      );
    });

    test('إجمالي صفر = نسبة صفر', () {
      expect(
        PosDiscountInput.percentForAmount(subtotal: 0, amount: 50),
        0,
      );
    });
  });

  group('PosDiscountInput — سقف الشركة', () {
    test('سقف المبلغ = الإجمالي × نسبة الحد الأقصى', () {
      expect(
        PosDiscountInput.maxAmount(subtotal: 200, maxPercent: 15),
        30,
      );
    });

    test('مبلغ أكبر من السقف بيتقصّ', () {
      expect(
        PosDiscountInput.clampAmount(
          amount: 100,
          subtotal: 200,
          maxPercent: 15,
        ),
        30,
      );
    });

    test('مبلغ سالب = صفر', () {
      expect(
        PosDiscountInput.clampAmount(
          amount: -5,
          subtotal: 200,
          maxPercent: 15,
        ),
        0,
      );
    });

    test('نسبة أكبر من السقف بتتقصّ', () {
      expect(
        PosDiscountInput.clampPercent(percent: 50, maxPercent: 15),
        15,
      );
    });

    test('شركة منعت الخصم (سقف صفر) = صفر في الوضعين', () {
      expect(
        PosDiscountInput.clampPercent(percent: 10, maxPercent: 0),
        0,
      );
      expect(
        PosDiscountInput.clampAmount(
          amount: 10,
          subtotal: 200,
          maxPercent: 0,
        ),
        0,
      );
    });
  });
}
