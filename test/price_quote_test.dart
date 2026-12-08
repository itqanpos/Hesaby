// test/price_quote_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/money/money.dart';
import 'package:hesabi/features/inventory/domain/entities/price_quote.dart';

PriceQuoteLine _line({
  String id = 'p1',
  String name = 'صنف',
  double quantity = 1,
  double price = 10,
  double? min,
  double? max,
}) {
  return PriceQuoteLine(
    productId: id,
    name: name,
    unitName: 'قطعة',
    quantity: quantity,
    price: Money.fromDouble(price),
    minPrice: min == null ? null : Money.fromDouble(min),
    maxPrice: max == null ? null : Money.fromDouble(max),
  );
}

void main() {
  group('PriceQuoteLine', () {
    test('the line total is exact to 1/10000 of the currency unit', () {
      final PriceQuoteLine line = _line(price: 12.3456, quantity: 3);
      expect(line.lineTotal, Money.fromUnits(370368));
      expect(line.lineTotal.toString(), '37.0368');
    });

    test('a price below the minimum is rejected', () {
      final PriceQuoteLine line = _line(price: 9, min: 10, max: 15);
      expect(line.priceViolation, QuotePriceViolation.belowMinimum);
      expect(line.hasValidPrice, isFalse);
    });

    test('a price above the maximum is rejected', () {
      final PriceQuoteLine line = _line(price: 16, min: 10, max: 15);
      expect(line.priceViolation, QuotePriceViolation.aboveMaximum);
    });

    test('the bounds themselves are allowed', () {
      expect(_line(price: 10, min: 10, max: 15).hasValidPrice, isTrue);
      expect(_line(price: 15, min: 10, max: 15).hasValidPrice, isTrue);
    });

    test('a negative price is rejected even without a range', () {
      expect(
        _line(price: -1).priceViolation,
        QuotePriceViolation.negative,
      );
    });

    test('a product without a range accepts any non-negative price', () {
      expect(_line(price: 0).hasValidPrice, isTrue);
      expect(_line(price: 999999).hasValidPrice, isTrue);
    });

    test('only a minimum, or only a maximum, is enough to bound the price', () {
      expect(_line(price: 4, min: 5).priceViolation,
          QuotePriceViolation.belowMinimum);
      expect(_line(price: 6, max: 5).priceViolation,
          QuotePriceViolation.aboveMaximum);
    });

    test('rangeLabel describes the bound that exists', () {
      expect(_line(min: 10, max: 15).rangeLabel, 'من 10 إلى 15');
      expect(_line(min: 10).rangeLabel, 'الحد الأدنى 10');
      expect(_line(max: 15).rangeLabel, 'الحد الأقصى 15');
      expect(_line().rangeLabel, isNull);
    });

    test('quantity zero keeps the line off the quote', () {
      expect(_line(quantity: 0).isIncluded, isFalse);
      expect(_line(quantity: 0.5).isIncluded, isTrue);
    });
  });

  group('PriceQuote', () {
    test('the total sums only the included lines', () {
      final PriceQuote quote = PriceQuote(
        lines: <PriceQuoteLine>[
          _line(id: 'a', price: 10, quantity: 2),
          _line(id: 'b', price: 5.5, quantity: 3),
          _line(id: 'c', price: 100, quantity: 0),
        ],
      );

      expect(quote.includedCount, 2);
      expect(quote.total, Money.fromDouble(36.5));
    });

    test('an invalid included line blocks the quote', () {
      final PriceQuote quote = PriceQuote(
        lines: <PriceQuoteLine>[
          _line(id: 'a', price: 10),
          _line(id: 'b', price: 3, min: 5),
        ],
      );

      expect(quote.isValid, isFalse);
      expect(quote.invalidLines.length, 1);
      expect(quote.invalidLines.first.productId, 'b');
    });

    test('an invalid line with zero quantity does not block the quote', () {
      final PriceQuote quote = PriceQuote(
        lines: <PriceQuoteLine>[
          _line(id: 'a', price: 10),
          _line(id: 'b', price: 3, min: 5, quantity: 0),
        ],
      );

      expect(quote.isValid, isTrue);
      expect(quote.invalidLines, isEmpty);
    });

    test('an empty quote is not printable', () {
      final PriceQuote quote = PriceQuote(
        lines: <PriceQuoteLine>[_line(quantity: 0)],
      );
      expect(quote.includedCount, 0);
      expect(quote.isValid, isFalse);
      expect(quote.total, Money.zero);
    });
  });
}
