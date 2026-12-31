// lib/features/pos/presentation/services/pos_barcode_scan_flow.dart
//
// مسار واحد لأي باركود بيتقرأ في نقطة البيع — سواء جاي من الكاميرا (البانر
// اللي فوق الشاشة على الموبايل، أو الشاشة الكاملة على التابلت) أو من قارئ
// USB/بلوتوث اللي بيكتب في خانة البحث.
//
// الخطوات هي نفس خطوات الإضافة السريعة القديمة بالحرف (البحث بالباركود ←
// صنف واحد ← فحص المخزون ← الإضافة)، ومنطق البيع والحسابات ما اتغيّرش:
// الدالة دي بتستخدم نفس `posQuickAddProduct` و`findExistingCartLine`
// و`posBaseUnitUsable` اللي بستخدمها باقي الشاشة.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/config/app_constants.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/pos_cart_line.dart';
import '../dialogs/pos_duplicate_line_dialog.dart'
    show findExistingCartLine, posShowDuplicateNotice;
import '../state/pos_providers.dart';
import '../widgets/pos_mixed_carton_sheet.dart';
import '../widgets/pos_results_list.dart' show posStockMapProvider;
import '../widgets/pos_unit_selector_sheet.dart';
import 'pos_product_add_flow.dart'
    show
        PosQuickAddResult,
        posBaseUnitUsable,
        posFormatQuantity,
        posQuickAddProduct,
        posShowMessage;

/// نتيجة معالجة باركود — الشاشة بتستخدمها عشان تعرف تعمل إيه بعدها
/// (مثلًا تفضل سايبة الكاميرا شغالة، أو تسيب نتايج البحث معروضة).
enum PosBarcodeScanOutcome {
  /// الصنف اتضاف للسلة (أو كميته زادت).
  added,

  /// مفيش صنف بالباركود ده.
  notFound,

  /// أكتر من صنف طلع للباركود — الكاشير يختار من النتايج.
  multiple,

  /// الكاشير لسه بيختار (شيت الكرتونة المشكّلة أو الوحدات).
  needsChoice,

  /// المخزون أو الوحدة رفضوا الإضافة.
  rejected,

  /// مفيش حاجة اتعملت (نتايج البحث لسه مش جاهزة).
  ignored,
}

/// هل الشاشة دي بتستخدم بانر الكاميرا جوه الصفحة بدل الشاشة الكاملة؟
///
/// الموبايل بس: أقل من [AppConstants.breakpointMobile] — نفس الحد اللي
/// بيختار بيه [PosMobileLayout].
bool posUsesInlineScanner(BuildContext context) =>
    ResponsiveHelper.deviceTypeOfContext(context) == DeviceType.mobile;

/// بياخد الباركود، يحطه في البحث، ويضيف الصنف المطابق للسلة.
///
/// مابيقفلش أي كاميرا ومابيفتحش شاشة: أي رسالة (صنف مش موجود، باركود
/// مكرر، مخزون مش كفاية) بتظهر كتنبيه قصير والكاميرا سايبة شغالة.
Future<PosBarcodeScanOutcome> posScanBarcodeToCart(
  BuildContext context,
  WidgetRef ref,
  String barcode,
) async {
  final String value = barcode.trim();
  if (value.isEmpty) return PosBarcodeScanOutcome.ignored;

  ref.read(posSearchProvider.notifier).setQuery(value);
  await Future<void>.delayed(Duration.zero);
  if (!context.mounted) return PosBarcodeScanOutcome.ignored;

  final List<Product>? products =
      ref.read(posSearchResultsProvider).valueOrNull;
  if (products == null) {
    // النتايج لسه بتتحمّل — مفيش قرار يتاخد دلوقتي.
    return PosBarcodeScanOutcome.ignored;
  }

  if (products.isEmpty) {
    posShowMessage(
      context,
      L10n.current.barcodeIsNotInTheCatalog(value),
      isError: true,
    );
    _clearQuery(ref, value);
    return PosBarcodeScanOutcome.notFound;
  }

  if (products.length > 1) {
    posShowMessage(
      context,
      L10n.current.moreThanOneProductMatchesPickTheProductFromTheLi,
      isError: true,
    );
    // بنسيب النص في خانة البحث عشان الكاشير يختار من النتايج.
    return PosBarcodeScanOutcome.multiple;
  }

  final Product product = products.first;

  if (product.isMixedCarton) {
    await showPosMixedCartonSheet(context: context, product: product);
    _clearQuery(ref, value);
    return PosBarcodeScanOutcome.needsChoice;
  }

  // الوحدة الأساسية مش متاحة أو سعرها صفر: الكاشير يختار الوحدة.
  if (!posBaseUnitUsable(product, ref.read(unitsProvider).valueOrNull)) {
    await showPosUnitSelectorSheet(context: context, product: product);
    _clearQuery(ref, value);
    return PosBarcodeScanOutcome.needsChoice;
  }

  final double? stock = await _scanStockFor(ref, product.id);
  if (!context.mounted) return PosBarcodeScanOutcome.ignored;

  final PosCartLine? existing = findExistingCartLine(
    ref.read(posCartProvider),
    product.id,
    product.defaultUnitId,
  );

  if (stock != null) {
    final double currentQty = existing?.quantity ?? 0;
    if (currentQty + 1 > stock) {
      posShowMessage(
        context,
        stock <= 0
            ? L10n.current.noStockLeftFor(product.name)
            : L10n.current.onlyAvailableAndYouAlreadyHaveInTheCart(
                product.name,
                posFormatQuantity(stock),
                posFormatQuantity(currentQty),
              ),
        isError: true,
      );
      _clearQuery(ref, value);
      return PosBarcodeScanOutcome.rejected;
    }
  }

  switch (posQuickAddProduct(ref, product, availableStock: stock)) {
    case PosQuickAddResult.success:
      if (existing != null) {
        posShowDuplicateNotice(
          context,
          productName: product.name,
          newQuantity: existing.quantity + 1,
          unitName: existing.unitName,
        );
      }
      _clearQuery(ref, value);
      return PosBarcodeScanOutcome.added;
    case PosQuickAddResult.noBranch:
      posShowMessage(
        context,
        L10n.current.chooseTheBranchBeforeAddingProducts,
        isError: true,
      );
    case PosQuickAddResult.unitsNotLoaded:
      posShowMessage(
        context,
        L10n.current.theUnitsAreStillLoadingTryAgain,
        isError: true,
      );
    case PosQuickAddResult.noDefaultUnit:
      posShowMessage(
        context,
        L10n.current.couldNotWorkOutTheDefaultUnitForThisProduct,
        isError: true,
      );
    case PosQuickAddResult.rejected:
      if (stock != null) {
        posShowMessage(
          context,
          stock <= 0
              ? L10n.current.noStockLeftFor(product.name)
              : L10n.current.onlyAvailable(
                  product.name,
                  posFormatQuantity(stock),
                ),
          isError: true,
        );
      } else {
        posShowMessage(
          context,
          L10n.current.couldNotAddToTheCart(product.name),
          isError: true,
        );
      }
  }

  _clearQuery(ref, value);
  return PosBarcodeScanOutcome.rejected;
}

/// بنمسح البحث بس لو لسه فيه نفس الباركود — لو الكاشير بدأ يكتب كلمة تانية
/// بنسيبها.
void _clearQuery(WidgetRef ref, String value) {
  if (ref.read(posSearchProvider).query.trim() != value) return;
  ref.read(posSearchProvider.notifier).clear();
}

/// رصيد [productId] في الفرع اللي نقطة البيع شغالة عليه — نفس اللي كان
/// بيستخدمه مسح الباركود قبل كده بالحرف.
Future<double?> _scanStockFor(WidgetRef ref, String productId) async {
  try {
    final String? branchId = ref.read(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentBranch?.id,
      ),
    );
    if (branchId == null) return null;

    final Map<String, double> stock =
        await ref.read(posStockMapProvider(branchId).future);
    return stock[productId] ?? 0;
  } on Object {
    return null;
  }
}
