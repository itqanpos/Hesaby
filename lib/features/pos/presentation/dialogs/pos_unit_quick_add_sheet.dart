// lib/features/pos/presentation/dialogs/pos_unit_quick_add_sheet.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/product_unit.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/pos_cart_line.dart';
import '../../../warehouses/presentation/providers/pos_warehouse_provider.dart';
import '../../data/pos_stock_snapshot.dart';
import '../state/pos_providers.dart';
import 'pos_duplicate_line_dialog.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../app/theme/app_colors.dart';

Future<bool?> showPosUnitQuickAddSheet({
  required BuildContext context,
  required Product product,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (BuildContext ctx) => _PosUnitQuickAddSheet(product: product),
  );
}

/// الوحدة اللي الكاشير اختارها من شيت الوحدات — لما الشيت بيتفتح لتغيير وحدة
/// سطر موجود في السلة، مش لإضافة سطر جديد.
class PosUnitChoice {
  const PosUnitChoice({
    required this.unitId,
    required this.unitName,
    required this.conversionFactor,
    required this.unitPrice,
    required this.minSellingPrice,
    required this.maxSellingPrice,
  });

  final String unitId;
  final String unitName;
  final double conversionFactor;
  final double unitPrice;
  final double? minSellingPrice;
  final double? maxSellingPrice;
}

/// شيت اختيار وحدة لسطر موجود في السلة: الضغط على وحدة بيرجعها، ومفيش إضافة.
///
/// نفس شيت الإضافة بالظبط — نفس الوحدات ونفس الأسعار ونفس معامل التحويل —
/// عشان الكاشير ما يشوفش شكلين لاختيار الوحدة.
Future<PosUnitChoice?> showPosLineUnitPicker({
  required BuildContext context,
  required Product product,
}) {
  return showModalBottomSheet<PosUnitChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (BuildContext ctx) =>
        _PosUnitQuickAddSheet(product: product, pickMode: true),
  );
}

class _PosUnitQuickAddSheet extends ConsumerStatefulWidget {
  const _PosUnitQuickAddSheet({required this.product, this.pickMode = false});

  final Product product;

  /// true = الشيت بيختار وحدة لسطر موجود ويرجعها، مش بيضيف سطر جديد.
  final bool pickMode;

  @override
  ConsumerState<_PosUnitQuickAddSheet> createState() =>
      _PosUnitQuickAddSheetState();
}

class _PosUnitQuickAddSheetState extends ConsumerState<_PosUnitQuickAddSheet>
    with SheetErrorHost {
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Product product = widget.product;

    final AsyncValue<List<Unit>> unitsAsync = ref.watch(unitsProvider);
    final AsyncValue<List<ProductUnit>> extrasAsync =
        ref.watch(productUnitsProvider(product.id));

    final bool isLoading =
        unitsAsync.isLoading || extrasAsync.isLoading;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s0, AppSpacing.s16, AppSpacing.s16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                  tooltip: 'إغلاق',
                ),
                const Spacer(),
                Text(
                  widget.pickMode ? 'غيّر وحدة البيع' : 'اختر وحدة البيع',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 48),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  'المنتج: ${product.name}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s12),
            // رسالة الخطأ بتظهر هنا: أعلى الشيت، فوق أي حقل، ومش بتتغطى
            // بلوحة المفاتيح.
            buildSheetError(),

            if (isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              _UnitsList(
                product: product,
                units: unitsAsync.valueOrNull ?? const <Unit>[],
                extras: extrasAsync.valueOrNull ?? const <ProductUnit>[],
                onPick: widget.pickMode
                    ? (_UnitChoice choice) => Navigator.of(context).pop(
                          PosUnitChoice(
                            unitId: choice.unitId,
                            unitName: choice.unitName,
                            conversionFactor: choice.conversionFactor,
                            unitPrice: choice.unitPrice,
                            minSellingPrice: choice.minSellingPrice,
                            maxSellingPrice: choice.maxSellingPrice,
                          ),
                        )
                    : null,
                onAdded: () => Navigator.of(context).pop(true),
                onError: showSheetError,
                onDuplicate: (String name, double quantity, String unitName) {
                  showSheetMessage(
                    posDuplicateNoticeMessage(
                      productName: name,
                      newQuantity: quantity,
                      unitName: unitName,
                    ),
                    title: posDuplicateNoticeTitle(),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _UnitsList extends ConsumerWidget {
  const _UnitsList({
    required this.product,
    required this.units,
    required this.extras,
    required this.onAdded,
    required this.onError,
    required this.onDuplicate,
    this.onPick,
  });

  /// لما بيتحدد، الضغط على وحدة بيرجعها بدل ما يضيف سطر جديد.
  final ValueChanged<_UnitChoice>? onPick;

  /// بتوصل لرسالة الخطأ اللي بتتعرض في أعلى الشيت.
  final ValueChanged<String> onError;

  /// بتوصل لتنبيه «الصنف موجود في السلة» اللي بيتعرض فوق الشيت كمان.
  final void Function(String productName, double newQuantity, String unitName)
      onDuplicate;

  final Product product;
  final List<Unit> units;
  final List<ProductUnit> extras;
  final VoidCallback onAdded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Map<String, String> unitNames = <String, String>{
      for (final Unit u in units) u.id: u.name,
    };

    final String baseUnitName =
        unitNames[product.defaultUnitId] ?? 'وحدة';

    final List<_UnitChoice> choices = <_UnitChoice>[
      _UnitChoice(
        unitId: product.defaultUnitId,
        unitName: baseUnitName,
        isBase: true,
        conversionFactor: 1,
        unitPrice: product.sellingPrice,
        minSellingPrice: product.minSellingPrice,
        maxSellingPrice: product.maxSellingPrice,
        conversionNote: _baseUnitNote(),
        priceLabel: 'لللوحدة',
      ),
      for (final ProductUnit extra in extras)
        _UnitChoice(
          unitId: extra.unitId,
          unitName: unitNames[extra.unitId] ?? 'وحدة',
          isBase: false,
          conversionFactor: extra.conversionFactor,
          unitPrice: extra.sellingPrice ??
              product.sellingPrice * extra.conversionFactor,
          minSellingPrice: extra.minSellingPrice ??
              (product.minSellingPrice != null
                  ? product.minSellingPrice! * extra.conversionFactor
                  : null),
          maxSellingPrice: extra.maxSellingPrice ??
              (product.maxSellingPrice != null
                  ? product.maxSellingPrice! * extra.conversionFactor
                  : null),
          conversionNote: _extraUnitNote(
            extra.conversionFactor,
            baseUnitName,
          ),
          priceLabel: 'للـ${unitNames[extra.unitId] ?? 'وحدة'}',
        ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < choices.length; i++) ...<Widget>[
          _UnitCard(
            choice: choices[i],
            isFirst: i == 0,
            onTap: onPick != null
                ? () => onPick!(choices[i])
                : () => _addUnit(context, ref, choices[i]),
          ),
          if (i < choices.length - 1) const SizedBox(height: AppSpacing.s8),
        ],
      ],
    );
  }

  String _baseUnitNote() {
    final String? description = product.description;
    if (description != null && description.trim().isNotEmpty) {
      return 'العبوة الواحدة ${description.trim()}';
    }
    return 'الوحدة الأساسية';
  }

  static String _extraUnitNote(double factor, String baseUnitName) {
    final String factorLabel = factor == factor.roundToDouble()
        ? factor.toInt().toString()
        : factor.toStringAsFixed(2);
    return 'عدد $factorLabel $baseUnitName';
  }

  Future<void> _addUnit(
    BuildContext context,
    WidgetRef ref,
    _UnitChoice choice,
  ) async {
    // ⬇️ جلب المخزون الفعلي من الفرع الحالي قبل الإضافة
    final double? stock = await _fetchStockFor(ref, product.id);
    if (!context.mounted) return;

    final PosCartLine? existing = findExistingCartLine(
      ref.read(posCartProvider),
      product.id,
      choice.unitId,
    );

    // ⬇️ فحص مسبق: إذا كان المنتج في السلة والمخزون معروف، تأكد من أن
    //    الزيادة لن تتجاوز المخزون.
    if (stock != null) {
      final double currentQty = existing?.quantity ?? 0;
      final double newQty = currentQty + 1;
      if (newQty > stock) {
        _showError(
          context,
          stock <= 0
              ? 'لا يوجد مخزون متاح من «${product.name}» '
                  '(${choice.unitName}).'
              : 'الكمية المتاحة من «${product.name}» '
                  '(${choice.unitName}) هي '
                  '${_formatQty(stock)} فقط. '
                  'لديك بالفعل ${_formatQty(currentQty)} في السلة.',
        );
        return;
      }
    }

    final bool added = ref.read(posCartProvider.notifier).addLine(
          productId: product.id,
          productName: product.name,
          unitId: choice.unitId,
          unitName: choice.unitName,
          conversionFactor: choice.conversionFactor,
          quantity: 1,
          unitPrice: choice.unitPrice,
          minSellingPrice: choice.minSellingPrice,
          maxSellingPrice: choice.maxSellingPrice,
          unitCost: _unitCost(ref, product, choice.conversionFactor),
          cataloguePrice:
              product.sellingPrice * choice.conversionFactor,
          availableStock: stock, // ⬅️ تمرير المخزون
        );

    if (added) {
      ref.read(focusedCartLineProvider.notifier).state =
          '${product.id}::${choice.unitId}';
      if (existing != null) {
        onDuplicate(product.name, existing.quantity + 1, choice.unitName);
      }
      onAdded();
    } else {
      // ⬇️ لم يعد الرفض صامتًا
      _showError(
        context,
        stock != null
            ? (stock <= 0
                ? 'لا يوجد مخزون متاح من «${product.name}» '
                    '(${choice.unitName}).'
                : 'الكمية المتاحة من «${product.name}» '
                    '(${choice.unitName}) هي '
                    '${_formatQty(stock)} فقط.')
            : 'تعذّرت إضافة «${product.name}» (${choice.unitName}). '
                'قد تكون الكمية غير كافية أو السعر خارج النطاق المسموح.',
      );
    }
  }

  void _showError(BuildContext context, String message) {
    if (!context.mounted) return;
    // جوّه الشيت نفسه وفوق: كانت SnackBar تحت بتغطيها لوحة المفاتيح
    // وتختفي بعد ٥ ثواني، وبعدها بقت بانر في أعلى الصفحة ورا حاجز الشيت.
    onError(message);
  }

  static String _formatQty(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(2);
  }
}

// ============================================================================
// Stock helper
// ============================================================================

/// Returns the current stock of [productId] in the active branch, or
/// `null` if it cannot be determined (no branch, network error, missing
/// balance). When `null`, the caller should skip the local pre-check and
/// let the server be the source of truth.
///
/// NOTE: assumes [InventoryBalance] exposes a `quantityOnHand` numeric
/// field. If the field name differs, adjust the accessor below.
Future<double?> _fetchStockFor(WidgetRef ref, String productId) async {
  try {
    final String? branchId = ref.read(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentBranch?.id,
      ),
    );
    if (branchId == null) return null;

    // لقطة الرصيد (مش خريطة الرصيد): اللقطة بترجّع `null` لما الرصيد
    // **مش معروف**، والخريطة بترجّع خريطة فاضية — والفاضية كانت بتتقري
    // «صفر» فيمنع إضافة كل صنف أوفلاين.
    //
    // القاعدة: «الرصيد صفر» يمنع، و«الرصيد مش معروف» يسمح — والكمية
    // بتتحجز في الطابور وتتحسم على السيرفر وقت المزامنة.
    final Map<String, double>? snapshot =
        await ref.read(posStockSnapshotProvider(branchId).future);
    if (snapshot == null) return null;
    return snapshot[productId] ?? 0;
  } on Object {
    return null;
  }
}

class _UnitChoice {
  const _UnitChoice({
    required this.unitId,
    required this.unitName,
    required this.isBase,
    required this.conversionFactor,
    required this.unitPrice,
    required this.minSellingPrice,
    required this.maxSellingPrice,
    required this.conversionNote,
    required this.priceLabel,
  });

  final String unitId;
  final String unitName;
  final bool isBase;
  final double conversionFactor;
  final double unitPrice;
  final double? minSellingPrice;
  final double? maxSellingPrice;
  final String conversionNote;
  final String priceLabel;
}

class _UnitCard extends StatelessWidget {
  const _UnitCard({
    required this.choice,
    required this.isFirst,
    required this.onTap,
  });

  final _UnitChoice choice;
  final bool isFirst;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final NumberFormat money = NumberFormat.currency(
      locale: 'en_US',
      symbol: AppFormatters.amountPrefix,
      decimalDigits: 2,
    );

    final Color cardColor = isFirst
        ? scheme.primaryContainer.withValues(alpha: 0.35)
        : scheme.surface;
    final Color borderColor =
        isFirst ? scheme.primary : scheme.outlineVariant;
    final double borderWidth = isFirst ? 1.5 : 1;
    final Color radioColor =
        isFirst ? scheme.primary : scheme.outlineVariant;

    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: borderColor,
              width: borderWidth,
            ),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s14,
            vertical: AppSpacing.s14,
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: radioColor,
                    width: 2,
                  ),
                ),
                child: isFirst
                    ? Center(
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: scheme.primary,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      choice.unitName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppSpacing.s4),
                    Text(
                      choice.conversionNote,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    money.format(choice.unitPrice),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: isFirst ? scheme.primary : scheme.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  Text(
                    choice.priceLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// تكلفة الوحدة المختارة: متوسط التكلفة في الفرع × معامل التحويل، وإلا
/// `products.cost_price` — نفس ترتيب الباك-إند في `sale_items.unit_cost`.
double? _unitCost(WidgetRef ref, Product product, double conversionFactor) {
  final String? branchId = ref.read(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentBranch?.id,
    ),
  );
  if (branchId == null) return null;
  final Map<String, double>? costs =
      ref.read(posCostMapProvider(branchId)).valueOrNull;
  final double? base = costs?[product.id];
  if (base != null && base > 0) return base * conversionFactor;
  if (product.costPrice > 0) return product.costPrice * conversionFactor;
  return null;
}
