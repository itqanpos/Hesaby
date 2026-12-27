// lib/features/pos/domain/entities/pos_cart_line.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/money/money.dart';

/// A single line in the POS cart.
///
/// This is a pure value object. It knows nothing about Supabase, Flutter
/// widgets, or persistence. It carries just enough information for the
/// cart UI and the future `sale_items` payload:
///
/// * product identity (`productId`, `productName`),
/// * the chosen unit (`unitId`, `unitName`, `conversionFactor`),
/// * the effective quantity and unit price (after any cashier edit),
/// * the selling-price bounds, used for validation,
/// * the currently available stock, used for display.
///
/// A line is uniquely identified within a cart by the pair
/// `(productId, unitId)`. Adding the same product with the same unit merges
/// quantities into a single line; adding it with a different unit creates a
/// second line.
/// مكوّن واحد داخل «كرتونة مشكّلة» في سلة نقطة البيع.
@immutable
class PosCartComponent extends Equatable {
  const PosCartComponent({
    required this.productId,
    required this.productName,
    required this.unitId,
    required this.unitName,
    required this.conversionFactor,
    required this.quantity,
    required this.unitPrice,
    this.unitCost = 0,
  });

  final String productId;
  final String productName;
  final String unitId;
  final String unitName;
  final double conversionFactor;

  /// الكمية بالوحدة المختارة (كيس/كيلو/علبة).
  final double quantity;
  final double unitPrice;

  /// تكلفة الوحدة وقت الإضافة — أساس تكلفة الكرتونة.
  final double unitCost;

  double get lineTotal => unitPrice * quantity;

  double get lineCost => unitCost * quantity;

  @override
  List<Object?> get props => <Object?>[
        productId,
        productName,
        unitId,
        unitName,
        conversionFactor,
        quantity,
        unitPrice,
        unitCost,
      ];
}

@immutable
class PosCartLine extends Equatable {
  const PosCartLine({
    required this.productId,
    required this.productName,
    required this.unitId,
    required this.unitName,
    required this.conversionFactor,
    required this.quantity,
    required this.unitPrice,
    this.minSellingPrice,
    this.maxSellingPrice,
    this.unitCost,
    this.cataloguePrice,
    this.availableStock,
    this.notes,
    this.components = const <PosCartComponent>[],
  });

  /// Unique identifier of the product.
  final String productId;

  /// Display name of the product. Cached to avoid re-resolving on rebuild.
  final String productName;

  /// Identifier of the unit chosen for this line.
  final String unitId;

  /// Display name of the unit. Cached for the same reason as [productName].
  final String unitName;

  /// How many base units equal one of [unitId]. Provided for display and
  /// future receipt printing; not used for pricing.
  final double conversionFactor;

  /// Quantity in [unitId]. Always strictly positive.
  final double quantity;

  /// Selling price per [unitId]. Chosen by the cashier within the bounds
  /// [minSellingPrice] and [maxSellingPrice] when those are set.
  final double unitPrice;

  /// Optional lower bound for [unitPrice]. When `null`, unbounded below.
  final double? minSellingPrice;

  /// تكلفة الوحدة وقت الإضافة — نفس اللي التطبيق بيحسب بيها الربح:
  /// `coalesce(nullif(inventory_balances.average_cost, 0), products.cost_price, 0)`
  /// للفرع الحالي (ميجريشن 202612120023/24).
  final double? unitCost;

  /// السعر القياسي للوحدة المختارة (سعر الصنف × معامل التحويل).
  ///
  /// قاعدة محمد (2026-12-21): «امنع أي تعديل سعر أقل من التكلفة» — فالصنف
  /// اللي سعره القياسي أصلاً تحت التكلفة بيفضل يتباع بسعره.
  final double? cataloguePrice;

  /// الأرضية الفعلية للسعر = **أقل** قيمة من السعر القياسي والتكلفة.
  ///
  ///   * قياسي 30 وتكلفة 25 → الأرضية 25: تعديل لـ26 يعدي، لـ24 يترفض.
  ///   * قياسي 30 وتكلفة 33 → الأرضية 30: يتباع بـ30 عادي، وأي تنزيل يترفض.
  ///   * قياسي مش معروف → صفر (السيرفر هو الحكم).
  ///
  /// نفس قاعدة `assert_sale_item_price_floor` في القاعدة بالحرف.
  double get priceFloor {
    final double minBound = minSellingPrice ?? 0;
    final double costFloor = _costFloor;
    return minBound > costFloor ? minBound : costFloor;
  }

  /// أرضية «ممنوع أقل من التكلفة» وحدها = least(السعر القياسي, التكلفة).
  /// صفر لما السعر القياسي مش معروف: ساعتها السيرفر هو الحكم.
  double get _costFloor {
    final double? catalogue = cataloguePrice;
    if (catalogue == null) return 0;
    final double cost = unitCost ?? 0;
    return cost < catalogue ? cost : catalogue;
  }

  /// هل الأرضية الفعلية جاية من التكلفة (مش من حد الصنف)؟ بتحدد نص الرسالة.
  bool get floorIsCost {
    final double costFloor = _costFloor;
    return costFloor > 0 && costFloor > (minSellingPrice ?? 0);
  }

  /// Optional upper bound for [unitPrice]. When `null`, unbounded above.
  final double? maxSellingPrice;

  /// Snapshot of the branch stock at the moment the line was created or
  /// last refreshed. Advisory only: the authoritative check happens on the
  /// server when the sale is confirmed.
  final double? availableStock;

  /// Optional free-form note for this line.
  final String? notes;

  /// مكوّنات «الكرتونة المشكّلة». فاضية لأي صنف عادي — والكرتونة بتبان في
  /// السلة كسطر واحد بسعر واحد، ومكوّناتها هي اللي مخزونها بيتخصم.
  final List<PosCartComponent> components;

  /// هل السطر ده كرتونة مشكّلة؟
  bool get isMixedCarton => components.isNotEmpty;

  /// تكلفة المكوّنات (أساس ربح الكرتونة).
  double get componentsCost =>
      components.fold<double>(0, (double sum, PosCartComponent c) => sum + c.lineCost);

  // ---------------------------------------------------------------------------
  // Derived
  // ---------------------------------------------------------------------------

  /// Line total = [quantity] * [unitPrice].
  double get lineTotal =>
      Money.fromDouble(unitPrice).times(quantity).toDouble();

  /// Stable key for merging / replacing operations inside the cart.
  String get key => '$productId::$unitId';

  /// Whether a note is present.
  bool get hasNotes => notes != null && notes!.trim().isNotEmpty;

  /// Whether an explicit price range is enforced.
  /// التعديل مسموح بس لو الصنف له حد مسجّل (min أو max). التكلفة أرضية
  /// للحماية مش إذن تعديل: صنف ملوش حدود سعره يفضل مقفول في نقطة البيع.
  bool get hasPriceRange =>
      minSellingPrice != null || maxSellingPrice != null;

  /// رسالة الحدود اللي الكاشير بيشوفها لما يكتب سعر برّه المسموح.
  ///
  /// بتقول الحد نفسه («أقل سعر 28.00 وأعلى سعر 36.00») بدل «خارج النطاق»
  /// اللي مكانش بيقول له يكتب كام.
  String get priceRangeMessage {
    final double? max = maxSellingPrice;
    final double floor = priceFloor;
    String fmt(double v) => v == v.roundToDouble()
        ? v.toInt().toString()
        : v.toStringAsFixed(2);
    final String floorText = floor <= 0
        ? ''
        : floorIsCost
            ? 'ممنوع البيع بأقل من التكلفة ${fmt(floor)}'
            : 'أقل سعر ${fmt(floor)}';
    if (floorText.isEmpty) {
      return max == null ? '' : 'أعلى سعر ${fmt(max)}';
    }
    if (max == null) return floorText;
    return floorIsCost
        ? '$floorText وأعلى سعر ${fmt(max)}'
        : '$floorText وأعلى سعر ${fmt(max)}';
  }

  /// Whether the current [unitPrice] is within the allowed range.
  bool get isPriceValid {
    if (priceFloor > 0 && unitPrice < priceFloor) {
      return false;
    }
    if (maxSellingPrice != null && unitPrice > maxSellingPrice!) {
      return false;
    }
    return true;
  }

  /// Whether the line quantity can still be increased without exceeding
  /// the known available stock. When [availableStock] is `null`, the
  /// quantity is assumed to be unbounded (the authoritative check happens
  /// on the server).
  bool get canIncrease {
    final double? available = availableStock;
    if (available == null) {
      return true;
    }
    // `availableStock` بالوحدة الأساسية (قطعة)، والكمية بالوحدة المختارة
    // (كرتونة) — لازم التحويل قبل المقارنة، وإلا 2 كرتونة تبان أقل من 30.
    return baseQuantity(quantity, conversionFactor) < available;
  }

  // ---------------------------------------------------------------------------
  // copyWith
  // ---------------------------------------------------------------------------

  PosCartLine copyWith({
    String? productName,
    String? unitName,
    double? conversionFactor,
    double? quantity,
    double? unitPrice,
    double? minSellingPrice,
    bool clearMinSellingPrice = false,
    double? maxSellingPrice,
    bool clearMaxSellingPrice = false,
    double? availableStock,
    bool clearAvailableStock = false,
    double? unitCost,
    bool clearUnitCost = false,
    double? cataloguePrice,
    String? notes,
    bool clearNotes = false,
    List<PosCartComponent>? components,
  }) {
    return PosCartLine(
      productId: productId,
      productName: productName ?? this.productName,
      unitId: unitId,
      unitName: unitName ?? this.unitName,
      conversionFactor: conversionFactor ?? this.conversionFactor,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
      minSellingPrice: clearMinSellingPrice
          ? null
          : (minSellingPrice ?? this.minSellingPrice),
      maxSellingPrice: clearMaxSellingPrice
          ? null
          : (maxSellingPrice ?? this.maxSellingPrice),
      unitCost: clearUnitCost ? null : (unitCost ?? this.unitCost),
      cataloguePrice: cataloguePrice ?? this.cataloguePrice,
      availableStock : clearAvailableStock
          ? null
          : (availableStock ?? this.availableStock),
      notes: clearNotes ? null : (notes ?? this.notes),
      components: components ?? this.components,
    );
  }

  @override
  List<Object?> get props => <Object?>[
        productId,
        productName,
        unitId,
        unitName,
        conversionFactor,
        quantity,
        unitPrice,
        minSellingPrice,
        maxSellingPrice,
        unitCost,
        cataloguePrice,
        availableStock,
        notes,
        components,
      ];

  @override
  String toString() =>
      'PosCartLine(productId: $productId, unitId: $unitId, '
      'quantity: $quantity, unitPrice: $unitPrice)';
}

/// الكمية بالوحدة الأساسية.
///
/// كل مقارنة مخزون لازم تعدّي من هنا: `availableStock` محفوظ بالوحدة
/// الأساسية، وأي كمية على سطر بتتقاس بوحدة السطر. الكرتونة بمعامل 12 تعني
/// 2 كرتونة = 24 قطعة، مش 2.
double baseQuantity(double quantity, double conversionFactor) {
  final double factor = conversionFactor <= 0 ? 1 : conversionFactor;
  return quantity * factor;
}
