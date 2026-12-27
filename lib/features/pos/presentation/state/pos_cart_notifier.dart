// lib/features/pos/presentation/state/pos_cart_notifier.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/pos_cart.dart';
import '../../domain/entities/pos_cart_line.dart';

/// Owns the POS cart state.
class PosCartNotifier extends Notifier<PosCart> {
  @override
  PosCart build() => const PosCart();

  // ---------------------------------------------------------------------------
  // Line operations
  // ---------------------------------------------------------------------------

  bool addLine({
    required String productId,
    required String productName,
    required String unitId,
    required String unitName,
    required double conversionFactor,
    required double quantity,
    required double unitPrice,
    double? minSellingPrice,
    double? maxSellingPrice,
    double? unitCost,
    double? cataloguePrice,
    double? availableStock,
    String? notes,
    List<PosCartComponent> components = const <PosCartComponent>[],
  }) {
    if (quantity <= 0) {
      return false;
    }

    final String key = '$productId::$unitId';
    final List<PosCartLine> next = <PosCartLine>[];
    bool merged = false;

    for (final PosCartLine line in state.lines) {
      // كل كرتونة مشكّلة سطر مستقل بتركيبته وسعره: مفيش دمج حتى لو نفس
      // الصنف والوحدة، وإلا كرتونتين مختلفتين بيتحوّلوا لسطر واحد.
      if (line.key != key || components.isNotEmpty || line.isMixedCarton) {
        next.add(line);
        continue;
      }

      final double mergedQuantity = line.quantity + quantity;
      // المقارنة بالوحدة الأساسية: الكمية في السطر بالوحدة المختارة
      // (كرتونة مثلاً)، والمتاح محفوظ بالوحدة الأساسية (قطعة). من غير ضرب
      // معامل التحويل، 3 كراتين (36 قطعة) بتعدّي على متاح 30.
      if (availableStock != null &&
          baseQuantity(mergedQuantity, conversionFactor) > availableStock) {
        return false;
      }

      next.add(
        line.copyWith(
          productName: productName,
          unitName: unitName,
          conversionFactor: conversionFactor,
          quantity: mergedQuantity,
          unitPrice: unitPrice,
          minSellingPrice: minSellingPrice,
          clearMinSellingPrice: minSellingPrice == null,
          maxSellingPrice: maxSellingPrice,
          clearMaxSellingPrice: maxSellingPrice == null,
          unitCost: unitCost,
          cataloguePrice: cataloguePrice,
          clearUnitCost: unitCost == null,
          availableStock: availableStock,
          clearAvailableStock: availableStock == null,
          notes: notes,
          clearNotes: notes == null || notes.trim().isEmpty,
        ),
      );
      merged = true;
    }

    if (!merged) {
      if (availableStock != null &&
          baseQuantity(quantity, conversionFactor) > availableStock) {
        return false;
      }
      next.add(
        PosCartLine(
          productId: productId,
          productName: productName,
          unitId: unitId,
          unitName: unitName,
          conversionFactor: conversionFactor,
          quantity: quantity,
          unitPrice: unitPrice,
          minSellingPrice: minSellingPrice,
          maxSellingPrice: maxSellingPrice,
          unitCost: unitCost,
          cataloguePrice: cataloguePrice,
          availableStock: availableStock,
          notes: notes,
          components: components,
        ),
      );
    }

    state = state.copyWith(lines: next);
    return true;
  }

  /// بيغيّر وحدة سطر موجود في السلة (قطعة ← كرتونة أو العكس) من غير ما يشيل
  /// السطر ويضيفه من جديد.
  ///
  /// الكمية بتفضل زي ما هي، والسعر بيفضل سعر الوحدة الجديدة اللي الشيت بعته.
  /// بيرجع false لو السطر مش موجود، أو الوحدة هي نفسها، أو الصنف عنده سطر
  /// تاني بنفس الوحدة الجديدة (ساعتها الكاشير يشوف رسالة بدل ما الكميات
  /// تتجمع بهدوء)، أو الكمية في الوحدة الجديدة بتعدّي المتاح.
  bool changeLineUnit({
    required String lineKey,
    required String unitId,
    required String unitName,
    required double conversionFactor,
    required double unitPrice,
    double? minSellingPrice,
    double? maxSellingPrice,
    double? unitCost,
    double? cataloguePrice,
    double? availableStock,
  }) {
    final int index = state.lines.indexWhere((PosCartLine l) => l.key == lineKey);
    if (index < 0) return false;

    final PosCartLine line = state.lines[index];
    if (line.unitId == unitId) return false;

    // سطر تاني بنفس الصنف والوحدة الجديدة: التجميع الصامت بيخفي عن الكاشير
    // إن الكمية اتغيّرت، فبنرفض وبنخليه يقرر.
    final bool collides = state.lines.any((PosCartLine l) =>
        l.key != lineKey && l.productId == line.productId && l.unitId == unitId);
    if (collides) return false;

    if (availableStock != null &&
        baseQuantity(line.quantity, conversionFactor) > availableStock) {
      return false;
    }

    final List<PosCartLine> next = List<PosCartLine>.of(state.lines);
    next[index] = PosCartLine(
      productId: line.productId,
      productName: line.productName,
      unitId: unitId,
      unitName: unitName,
      conversionFactor: conversionFactor,
      quantity: line.quantity,
      unitPrice: unitPrice,
      minSellingPrice: minSellingPrice,
      maxSellingPrice: maxSellingPrice,
      unitCost: unitCost,
      cataloguePrice: cataloguePrice,
      availableStock: availableStock,
      notes: line.notes,
    );
    state = state.copyWith(lines: next);
    return true;
  }

  bool incrementLine({
    required String productId,
    required String unitId,
  }) {
    final String key = '$productId::$unitId';
    bool applied = false;

    final List<PosCartLine> next = state.lines.map((PosCartLine line) {
      if (line.key != key || !line.canIncrease) {
        return line;
      }
      final double candidate = line.quantity + 1;
      final double? available = line.availableStock;
      // بالوحدة الأساسية: candidate بالوحدة المختارة.
      if (available != null &&
          baseQuantity(candidate, line.conversionFactor) > available) {
        return line;
      }
      applied = true;
      return line.copyWith(quantity: candidate);
    }).toList(growable: false);

    if (applied) {
      state = state.copyWith(lines: next);
    }
    return applied;
  }

  void decrementLine({
    required String productId,
    required String unitId,
  }) {
    final String key = '$productId::$unitId';
    final List<PosCartLine> next = <PosCartLine>[];

    for (final PosCartLine line in state.lines) {
      if (line.key != key) {
        next.add(line);
        continue;
      }
      final double newQuantity = line.quantity - 1;
      if (newQuantity > 0) {
        next.add(line.copyWith(quantity: newQuantity));
      }
    }

    state = state.copyWith(lines: next);
  }

  bool setLineQuantity({
    required String productId,
    required String unitId,
    required double quantity,
  }) {
    final String key = '$productId::$unitId';
    final List<PosCartLine> next = <PosCartLine>[];
    bool rejected = false;

    for (final PosCartLine line in state.lines) {
      if (line.key != key) {
        next.add(line);
        continue;
      }
      if (quantity <= 0) {
        continue;
      }
      final double? available = line.availableStock;
      // بالوحدة الأساسية: quantity بالوحدة المختارة.
      if (available != null &&
          baseQuantity(quantity, line.conversionFactor) > available) {
        rejected = true;
        next.add(line);
        continue;
      }
      next.add(line.copyWith(quantity: quantity));
    }

    if (!rejected) {
      state = state.copyWith(lines: next);
      return true;
    }
    return false;
  }

  bool setLinePrice({
    required String productId,
    required String unitId,
    required double unitPrice,
  }) {
    final String key = '$productId::$unitId';
    final List<PosCartLine> next = <PosCartLine>[];
    bool rejected = false;

    for (final PosCartLine line in state.lines) {
      if (line.key != key) {
        next.add(line);
        continue;
      }
      if (unitPrice < 0) {
        rejected = true;
        next.add(line);
        continue;
      }
      final PosCartLine candidate = line.copyWith(unitPrice: unitPrice);
      if (!candidate.isPriceValid) {
        rejected = true;
        next.add(line);
        continue;
      }
      next.add(candidate);
    }

    if (!rejected) {
      state = state.copyWith(lines: next);
      return true;
    }
    return false;
  }

  /// ملاحظة على السطر. بتستخدم لتسجيل تأكيد الكاشير إن سعر السطر صفر
  /// («سعر صفر — تأكيد الكاشير»)، والملاحظة بتتحفظ مع بند الفاتورة
  /// (`sale_items.notes`) فالسجل بيقول إن الصفر كان مقصود مش غلطة إدخال.
  void setLineNote({
    required String productId,
    required String unitId,
    required String? note,
  }) {
    final String key = '$productId::$unitId';
    state = state.copyWith(lines: <PosCartLine>[
      for (final PosCartLine line in state.lines)
        if (line.key != key)
          line
        else
          line.copyWith(
            notes: note,
            clearNotes: note == null || note.trim().isEmpty,
          ),
    ]);
  }

  void removeLine({
    required String productId,
    required String unitId,
  }) {
    final String key = '$productId::$unitId';
    final List<PosCartLine> next = state.lines
        .where((PosCartLine line) => line.key != key)
        .toList(growable: false);
    state = state.copyWith(lines: next);
  }

  void clearLines() {
    // الخصم بيتفضّى مع السلة: قبل كده كان بيفضل متعلّق وينتقل لفاتورة
    // تانية من غير ما الكاشير ياخد باله.
    state = state.copyWith(
      lines: const <PosCartLine>[],
      discount: 0,
      taxAmount: 0,
    );
  }

  void reset() {
    state = const PosCart();
  }

  /// ⬇️ دالة جديدة: استعادة السلة المعلقة
  /// تستبدل الحالة الحالية بالكامل بالسلة المحفوظة مسبقاً.
  void restore(PosCart cart) {
    state = cart;
  }

  // ---------------------------------------------------------------------------
  // Customer
  // ---------------------------------------------------------------------------

  void setCustomer({
    required String customerId,
    required String customerName,
    required double customerBalance,
  }) {
    state = state.copyWith(
      customerId: customerId,
      customerName: customerName,
      customerBalance: customerBalance,
    );
  }

  void updateCustomerBalance(double customerBalance) {
    if (state.customerId == null) {
      return;
    }
    if (state.customerBalance == customerBalance) {
      return;
    }
    state = state.copyWith(customerBalance: customerBalance);
  }

  void clearCustomer() {
    state = state.copyWith(clearCustomer: true);
  }

  // ---------------------------------------------------------------------------
  // Discount / tax
  // ---------------------------------------------------------------------------

  void setDiscount(double discount) {
    state = state.copyWith(discount: discount < 0 ? 0 : discount);
  }

  void setTaxAmount(double taxAmount) {
    state = state.copyWith(taxAmount: taxAmount < 0 ? 0 : taxAmount);
  }
}
