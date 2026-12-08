// lib/features/inventory/domain/entities/price_quote.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/money/money.dart';

/// Why the price typed on a quote line cannot be used.
enum QuotePriceViolation {
  /// Below zero.
  negative,

  /// Below the product's `min_selling_price`.
  belowMinimum,

  /// Above the product's `max_selling_price`.
  aboveMaximum,
}

/// One item on a price quote.
///
/// A quote line is a *document* line, not a product update: the price lives
/// here, on the quote, and is bounded by the product's own minimum and maximum
/// selling price. Nothing on this class writes to the catalog.
@immutable
class PriceQuoteLine extends Equatable {
  const PriceQuoteLine({
    required this.productId,
    required this.name,
    required this.unitName,
    required this.quantity,
    required this.price,
    this.minPrice,
    this.maxPrice,
  });

  final String productId;
  final String name;
  final String unitName;

  /// How many units the quote asks for. Zero (or less) leaves the item off the
  /// quote without losing the row on screen.
  final double quantity;

  final Money price;

  /// The product's `min_selling_price`, when it has one.
  final Money? minPrice;

  /// The product's `max_selling_price`, when it has one.
  final Money? maxPrice;

  /// Whether this line belongs on the printed quote.
  bool get isIncluded => quantity > 0;

  /// `price × quantity`, exact.
  Money get lineTotal => price.times(quantity);

  /// `null` when the price is inside the allowed range.
  QuotePriceViolation? get priceViolation {
    if (price.isNegative) return QuotePriceViolation.negative;
    final Money? min = minPrice;
    if (min != null && price < min) return QuotePriceViolation.belowMinimum;
    final Money? max = maxPrice;
    if (max != null && price > max) return QuotePriceViolation.aboveMaximum;
    return null;
  }

  bool get hasValidPrice => priceViolation == null;

  bool get hasPriceRange => minPrice != null || maxPrice != null;

  /// The allowed range as text, for the hint under the price field.
  ///
  /// «الحد الأدنى 10.00 — الأقصى 15.00», «الحد الأدنى 10.00» when there is no
  /// cap, «حتى 15.00» when there is only a cap, `null` when the product sets
  /// neither.
  String? get rangeLabel {
    final Money? min = minPrice;
    final Money? max = maxPrice;
    if (min != null && max != null) {
      return 'من ${min.toString()} إلى ${max.toString()}';
    }
    if (min != null) return 'الحد الأدنى ${min.toString()}';
    if (max != null) return 'الحد الأقصى ${max.toString()}';
    return null;
  }

  PriceQuoteLine copyWith({double? quantity, Money? price}) {
    return PriceQuoteLine(
      productId: productId,
      name: name,
      unitName: unitName,
      quantity: quantity ?? this.quantity,
      price: price ?? this.price,
      minPrice: minPrice,
      maxPrice: maxPrice,
    );
  }

  @override
  List<Object?> get props => <Object?>[
        productId,
        name,
        unitName,
        quantity,
        price,
        minPrice,
        maxPrice,
      ];
}

/// A whole price quote: every line, the customer name and the exact total.
@immutable
class PriceQuote extends Equatable {
  const PriceQuote({required this.lines, this.customerName = ''});

  final List<PriceQuoteLine> lines;

  /// Optional name printed on the quote («السيد/ …»).
  final String customerName;

  /// The lines that actually appear on the quote (quantity above zero).
  List<PriceQuoteLine> get includedLines =>
      lines.where((PriceQuoteLine line) => line.isIncluded).toList(
            growable: false,
          );

  int get includedCount => includedLines.length;

  /// Sum of the included lines, exact to 1/10000 of the currency unit.
  Money get total {
    Money sum = Money.zero;
    for (final PriceQuoteLine line in includedLines) {
      sum = sum + line.lineTotal;
    }
    return sum;
  }

  /// Included lines whose price is outside the product's range.
  List<PriceQuoteLine> get invalidLines => includedLines
      .where((PriceQuoteLine line) => !line.hasValidPrice)
      .toList(growable: false);

  /// A quote can be printed when it has at least one line and every included
  /// line sits inside its price range.
  bool get isValid => includedCount > 0 && invalidLines.isEmpty;

  @override
  List<Object?> get props => <Object?>[lines, customerName];
}
