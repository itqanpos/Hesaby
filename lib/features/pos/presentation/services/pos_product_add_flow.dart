// lib/features/pos/presentation/services/pos_product_add_flow.dart
//
// Adding a product to the POS cart from a list row. The phone layout and the
// desktop catalogue share this flow so a tap behaves the same on both: the
// stock check, the duplicate-line confirmation, the unit sheet and the error
// messages all live here.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../inventory/presentation/providers/inventory_providers.dart';
import '../../../warehouses/presentation/providers/pos_warehouse_provider.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/product_unit.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/pos_cart.dart';
import '../../data/pos_stock_snapshot.dart';
import '../../domain/offline_stock_guard.dart';
import '../../../../core/network/operation_queue.dart';
import '../../../../core/network/operation_queue_providers.dart';
import '../../domain/entities/pos_cart_line.dart';
import '../dialogs/pos_duplicate_line_dialog.dart';
import '../dialogs/pos_unit_quick_add_sheet.dart';
import '../widgets/pos_mixed_carton_sheet.dart';
import '../state/pos_focus_providers.dart';
import '../state/pos_providers.dart';
import '../../../../app/config/app_constants.dart';
import '../../../../shared/widgets/app_feedback.dart';

/// Adds [product] to the cart, or opens the unit sheet when the product has
/// more than one selling unit.
Future<void> posAddProductFlow(
  BuildContext context,
  WidgetRef ref,
  Product product,
) async {
  // الكرتونة المشكّلة: مكان شاشة الوحدات بتفتح شاشة المكوّنات — الكاشير
  // بيختار أصنافها وكمياتها للعميل ده، والسطر بيدخل بسعر واحد.
  if (product.isMixedCarton) {
    final bool? added =
        await showPosMixedCartonSheet(context: context, product: product);
    if (added == true && context.mounted) {
      final String? focusKey = posFocusLineKeyAfterAdd(
        compact: posIsCompactLayout(context),
        product: product,
        unitId: product.defaultUnitId,
      );
      if (focusKey != null) {
        // نفس مسار الأصناف العادية: التركيز على كمية سطر الكرتونة.
        ref.read(posSearchProvider.notifier).clear();
        ref.read(focusedCartLineProvider.notifier).state = focusKey;
      }
    }
    return;
  }

  List<ProductUnit> extras;
  try {
    extras = await ref.read(productUnitsProvider(product.id).future);
  } on Object {
    if (!context.mounted) return;
    await _openUnitSheet(context, ref, product);
    return;
  }
  if (!context.mounted) return;

  final bool compact = posIsCompactLayout(context);

  // الموبايل والتابلت: سلوك ما قبل #752 بالحرف — أي صنف ليه أكتر من وحدة
  // بيفتح شيت الوحدات وقت الإضافة، واسم الوحدة في سطر السلة نص عادي.
  if (posShouldOpenUnitSheet(compact: compact, hasExtras: extras.isNotEmpty)) {
    await _openUnitSheet(context, ref, product);
    return;
  }
  if (compact) {
    await _addDirectly(context, ref, product);
    return;
  }

  // الديسكتوب: الإضافة على طول بالوحدة الأساسية. شيت الوحدات بيتفتح بس لما
  // الأساسية مش متاحة (مش في قايمة الوحدات) أو سعرها صفر — يعني الحالة اللي
  // الكاشير لازم يختار فيها وحدة تانية. تغيير الوحدة بعد كده من سطر السلة.
  if (posBaseUnitUsable(product, ref.read(unitsProvider).valueOrNull)) {
    await _addDirectly(context, ref, product);
  } else {
    await _openUnitSheet(context, ref, product);
  }
}

/// الشكل المضغوط (موبايل/تابلت) ولا شكل الديسكتوب؟
///
/// نقطة البيع بتقلب على [PosDesktopLayout] عند 1024، فكل حاجة أقل من كده
/// بتشيل سطر السلة المضغوط. القرار هنا متطابق مع نفس الحد.
bool posIsCompactLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width < AppConstants.breakpointTablet;

/// مفتاح سطر السلة اللي ياخد التركيز بعد إضافة صنف، أو null يعني التركيز
/// يفضل في خانة البحث.
///
/// المضغوط (موبايل/تابلت): خانة كمية السطر الجديد — نفس اللي بيحصل بعد شيت
/// الوحدات، سواء الصنف ليه وحدة واحدة أو أكتر. الديسكتوب: خانة البحث، عشان
/// قارئ الباركود يكمّل مسح.
@visibleForTesting
String? posFocusLineKeyAfterAdd({
  required bool compact,
  required Product product,
  required String unitId,
}) =>
    compact ? '${product.id}::$unitId' : null;

/// الشيت بيتفتح ولا الإضافة تروح على طول؟
///
/// * المضغوط (موبايل/تابلت): أي صنف ليه أكتر من وحدة بيفتح الشيت — سلوك ما
///   قبل #752، وهو اللي محمد رجّعه.
/// * الديسكتوب: الإضافة بالوحدة الأساسية على طول، والشيت بس لما الأساسية
///   مش متاحة.
bool posShouldOpenUnitSheet({
  required bool compact,
  required bool hasExtras,
  bool baseUnitUsable = true,
}) =>
    compact ? hasExtras : !baseUnitUsable;

/// هل ينفع نضيف بالوحدة الأساسية على طول من غير شيت؟
///
/// لأ لما: مفيش وحدة أساسية، أو سعرها صفر، أو الوحدة الأساسية مش موجودة في
/// قايمة الوحدات المحمّلة.
bool posBaseUnitUsable(Product product, List<Unit>? units) {
  if (product.sellingPrice <= 0) return false;
  final String baseId = product.defaultUnitId;
  if (baseId.isEmpty) return false;
  if (units != null && units.isNotEmpty && !units.any((Unit u) => u.id == baseId)) {
    return false;
  }
  return true;
}

Future<void> _addDirectly(
  BuildContext context,
  WidgetRef ref,
  Product product,
) async {
  // المتاح = رصيد الجهاز ناقص اللي في الطابور. الحارس ده شغال أوفلاين كمان
  // (قرار محمد ١ يناير: ممنوع البيع أكتر من الموجود).
  final PosStockAvailability? availability =
      await posAvailabilityFor(ref, product.id);
  if (!context.mounted) return;
  final double? stock = availability?.available;

  final PosCartLine? existing = findExistingCartLine(
    ref.read(posCartProvider),
    product.id,
    product.defaultUnitId,
  );

  if (stock != null) {
    final double currentQty = existing?.quantity ?? 0;
    final double newQty = currentQty + 1;
    if (newQty > stock) {
      posShowMessage(
        context,
        stock <= 0
            ? _noStockMessage(product, availability)
            : _onlyAvailableMessage(product, stock, currentQty, availability),
        isError: true,
      );
      return;
    }
  }

  final PosQuickAddResult result = posQuickAddProduct(
    ref,
    product,
    availableStock: stock,
  );
  if (!context.mounted) return;
  switch (result) {
    case PosQuickAddResult.success:
      ref.read(posSearchProvider.notifier).clear();
      // نفس اللي بيحصل بعد شيت الوحدات: التركيز بيروح على خانة كمية السطر
      // الجديد، والكاشير بيكتب الرقم على طول. على الديسكتوب بيفضل في خانة
      // البحث عشان القارئ/الباركود يكمّل مسح من غير ما يقاطع.
      final String? focusKey = posFocusLineKeyAfterAdd(
        compact: posIsCompactLayout(context),
        product: product,
        unitId: product.defaultUnitId,
      );
      if (focusKey == null) {
        requestPosSearchFocus(ref);
      } else {
        ref.read(focusedCartLineProvider.notifier).state = focusKey;
      }
      if (existing != null) {
        posShowDuplicateNotice(
          context,
          productName: product.name,
          newQuantity: existing.quantity + 1,
          unitName: existing.unitName,
        );
      }
    case PosQuickAddResult.noBranch:
      posShowMessage(context, L10n.current.chooseTheBranchBeforeAddingProducts,
          isError: true);
    case PosQuickAddResult.unitsNotLoaded:
      posShowMessage(context, L10n.current.theUnitsAreStillLoadingTryAgain,
          isError: true);
    case PosQuickAddResult.noDefaultUnit:
      posShowMessage(
          context, L10n.current.couldNotWorkOutTheDefaultUnitForThisProduct,
          isError: true);
    case PosQuickAddResult.rejected:
      if (stock != null) {
        posShowMessage(
          context,
          stock <= 0
              ? _noStockMessage(product, availability)
              : L10n.current.onlyAvailable(
                  product.name,
                  posFormatQuantity(stock),
                ),
          isError: true,
        );
      } else {
        posShowMessage(
          context,
          L10n.current.couldNotAddTheQuantityMayNotBeEnoughOrThePriceIs(
            product.name,
          ),
          isError: true,
        );
      }
  }
}

Future<void> _openUnitSheet(
  BuildContext context,
  WidgetRef ref,
  Product product,
) async {
  // كميات السلة قبل الشيت: بعد ما الشيت يقفل بنعرف منه إذا كان زوّد كمية على
  // بند موجود أصلًا، فالكاشير يشوف «الكمية بقت كام» زي مسار الوحدة الواحدة.
  final Map<String, double> before = <String, double>{
    for (final PosCartLine line in ref.read(posCartProvider).lines)
      '${line.productId}|${line.unitId}': line.quantity,
  };

  final bool? added = await showPosUnitQuickAddSheet(
    context: context,
    product: product,
  );
  if (added != true) return;

  ref.read(posSearchProvider.notifier).clear();
  requestPosSearchFocus(ref);
  if (!context.mounted) return;

  final PosCartLine? merged =
      findMergedCartLine(ref.read(posCartProvider), before, product.id);
  if (merged != null) {
    posShowDuplicateNotice(
      context,
      productName: merged.productName,
      newQuantity: merged.quantity,
      unitName: merged.unitName,
    );
  }
}

/// البند اللي كانت كميته موجودة قبل شيت الوحدات وزادت بعده.
///
/// البند بيتعرّف بـ(الصنف، الوحدة)، فلو الشيت ضاف وحدة تانية للصنف نفسه،
/// البند الجديد مش في [before] ومش بنعتبره تكرار.
PosCartLine? findMergedCartLine(
  PosCart cart,
  Map<String, double> before,
  String productId,
) {
  for (final PosCartLine line in cart.lines) {
    if (line.productId != productId) continue;
    final double? was = before['${line.productId}|${line.unitId}'];
    if (was != null && line.quantity > was) return line;
  }
  return null;
}

/// Snack bar used by the add flow.
void posShowMessage(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  if (!context.mounted) return;
  showAppMessage(
    context,
    message,
    kind: isError ? AppMessageKind.error : AppMessageKind.info,
  );
}

/// رصيد [productId] في المخزن اللي نقطة البيع بتشتغل عليه، أو null لو
/// الرصيد مش معروف (مش معروف ≠ صفر).
///
/// كل مخزن رصيده لوحده: البضاعة اللي في مخزن تاني مش متاحة للبيع من هنا.
/// لو `warehouse_balances` لسه مش موجودة على القاعدة (نشر التطبيق قبل
/// الميجريشن) بنرجع لرصيد الفرع، عشان الشاشة تفضل شغالة.
/// «مفيش رصيد» — ولو النقص سببه فاتورة لسه في الطابور، بنقول كده.
///
/// من غير السبب، الكاشير يفتكر المخزون غلط ويروح يراجع الجرد بدل ما يزامن.
String _noStockMessage(
  Product product,
  PosStockAvailability? availability,
) {
  if (availability != null && availability.hasQueueReservation) {
    return '${product.name}: ${availableWithQueueLabel(
      available: 0,
      reserved: availability.reserved,
      conversionFactor: 1,
      unitName: 'من الوحدة الأساسية',
    )}';
  }
  return L10n.current.noStockLeftFor(product.name);
}

/// «المتاح كذا ومعاك كذا» — ومعاها المحجوز في الطابور لو فيه.
String _onlyAvailableMessage(
  Product product,
  double available,
  double currentQty,
  PosStockAvailability? availability,
) {
  final String base = L10n.current.onlyAvailableAndYouAlreadyHaveInTheCart(
    product.name,
    posFormatQuantity(available),
    posFormatQuantity(currentQty),
  );
  if (availability == null || !availability.hasQueueReservation) return base;
  return '$base — فيه فاتورة معلّقة بـ'
      '${posFormatQuantity(availability.reserved)} من الوحدة الأساسية';
}

Future<double?> posStockFor(WidgetRef ref, String productId) async {
  final PosStockAvailability? availability =
      await posAvailabilityFor(ref, productId);
  return availability?.available;
}

/// المتاح للبيع لصنف: رصيد الجهاز **ناقص** الكميات اللي في فواتير لسه في
/// الطابور (قرار محمد ١ يناير: ممنوع البيع أكتر من الموجود).
///
/// `null` = الرصيد مش معروف على الجهاز (مفيش اتصال ومفيش نسخة محفوظة) —
/// وساعتها مش بنمنع البيع، لأن المنع بلا رقم أسوأ من البيع بلا حارس.
Future<PosStockAvailability?> posAvailabilityFor(
  WidgetRef ref,
  String productId,
) async {
  try {
    final String? companyId = ref.read(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    final String? branchId = ref.read(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentBranch?.id,
      ),
    );
    if (branchId == null) return null;

    final Map<String, double>? snapshot =
        await ref.read(posStockSnapshotProvider(branchId).future);

    double reserved = 0;
    if (companyId != null) {
      final OperationQueue queue =
          await ref.read(operationQueueProvider.future);
      reserved = reservedByProduct(
            queue.forCompany(companyId),
            companyId: companyId,
          )[productId] ??
          0;
    }

    // الرصيد مش معروف → مفيش حارس، بس بنعرف إن فيه حجز في الطابور.
    if (snapshot == null) {
      return reserved > 0
          ? PosStockAvailability(available: null, reserved: reserved)
          : null;
    }

    return PosStockAvailability(
      available: availableForSale(
        onHand: snapshot[productId] ?? 0,
        reserved: reserved,
      ),
      reserved: reserved,
    );
  } on Object {
    return null;
  }
}

/// رقم المتاح + الكمية المحجوزة في الطابور (سبب النقص).
class PosStockAvailability {
  const PosStockAvailability({required this.available, required this.reserved});

  /// المتاح للبيع، أو null لو الرصيد مش معروف على الجهاز.
  final double? available;

  /// اللي محجوز في فواتير لسه ما اتزامنتش، بالوحدة الأساسية.
  final double reserved;

  bool get hasQueueReservation => reserved > 0;
}

String posFormatQuantity(double value) {
  if (value == value.roundToDouble()) {
    return value.toInt().toString();
  }
  return value.toStringAsFixed(2);
}

// ============================================================================
// Public quick-add helper
// ============================================================================

PosQuickAddResult posQuickAddProduct(
  WidgetRef ref,
  Product product, {
  double? availableStock,
}) {
  final CompanyContextState state = ref.read(companyContextProvider);
  final String? branchId = state.currentBranch?.id;
  if (branchId == null) return PosQuickAddResult.noBranch;

  final AsyncValue<List<Unit>> unitsAsync = ref.read(unitsProvider);
  final List<Unit>? units = unitsAsync.valueOrNull;
  if (units == null) return PosQuickAddResult.unitsNotLoaded;

  String? unitName;
  for (final Unit unit in units) {
    if (unit.id == product.defaultUnitId) {
      unitName = unit.name;
      break;
    }
  }
  if (unitName == null) return PosQuickAddResult.noDefaultUnit;

  final bool added = ref.read(posCartProvider.notifier).addLine(
        productId: product.id,
        productName: product.name,
        unitId: product.defaultUnitId,
        unitName: unitName,
        conversionFactor: 1,
        quantity: 1,
        unitPrice: product.sellingPrice,
        minSellingPrice: product.minSellingPrice,
        maxSellingPrice: product.maxSellingPrice,
        // الأرضية: متوسط التكلفة في الفرع، وإلا cost_price بتاع الصنف —
        // نفس ترتيب الباك-إند.
        unitCost: _unitCost(ref, branchId, product),
        cataloguePrice: product.sellingPrice,
        availableStock: availableStock,
      );

  if (added) {
    // التركيز بيرجع لخانة البحث في مسار الإضافة (مش لحقل الكمية): الصنف
    // العادي بقى ضغطة واحدة، والكمية بتتكتب من السطر لما الكاشير يدوس عليه.
    return PosQuickAddResult.success;
  }
  return PosQuickAddResult.rejected;
}

enum PosQuickAddResult {
  success,
  noBranch,
  unitsNotLoaded,
  noDefaultUnit,
  rejected,
}

/// تكلفة الوحدة اللي الباك-إند بيحسب بيها الربح:
/// `coalesce(nullif(inventory_balances.average_cost, 0), products.cost_price, 0)`.
/// بترجع `null` لما الاتنين صفر/مش موجودين — ساعتها مفيش أرضية تكلفة.
double? _unitCost(WidgetRef ref, String branchId, Product product) {
  final Map<String, double>? costs =
      ref.read(posCostMapProvider(branchId)).valueOrNull;
  final double? average = costs?[product.id];
  if (average != null && average > 0) return average;
  if (product.costPrice > 0) return product.costPrice;
  return null;
}
