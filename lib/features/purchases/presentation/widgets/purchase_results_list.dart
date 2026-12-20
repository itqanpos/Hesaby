// lib/features/purchases/presentation/widgets/purchase_results_list.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:intl/intl.dart';

import '../../../../core/utils/formatters.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/product_unit.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../../warehouses/presentation/providers/pos_warehouse_provider.dart'
    show posStockMapProvider;
import '../state/purchase_providers.dart';
import '../../../../app/theme/app_colors.dart';

/// Renders the filtered products for the current purchase search query.
///
/// Two presentations:
/// * **Desktop / tablet** (`compact: false`): grid of cards.
/// * **Mobile** (`compact: true`): linear list without cards.
///
/// On tap, the largest available unit is used by default (e.g. a carton
/// rather than a piece), with the unit cost derived from the base cost
/// multiplied by the unit's conversion factor. After a successful add, the
/// corresponding cart line is auto-focused so the user can type the
/// quantity immediately.
class PurchaseResultsList extends ConsumerWidget {
  const PurchaseResultsList({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Product>> resultsAsync =
        ref.watch(purchaseSearchResultsProvider);

    return resultsAsync.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.s24),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (Object error, StackTrace _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s16),
          child: Text(
            'تعذّر تحميل المنتجات.',
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ),
      ),
      data: (List<Product> products) {
        if (products.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s16),
              child: Text(
                'لا نتائج مطابقة. جرّب كلمة أخرى.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        if (compact) {
          return _ProductList(
            products: products,
            onTap: (Product p) => _addProduct(context, ref, p),
          );
        }

        return _ProductGrid(
          products: products,
          onTap: (Product p) => _addProduct(context, ref, p),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Add product logic
  // ---------------------------------------------------------------------------

  Future<void> _addProduct(
    BuildContext context,
    WidgetRef ref,
    Product product,
  ) async {
    try {
      final List<Unit> allUnits =
          ref.read(unitsProvider).valueOrNull ?? const <Unit>[];

      // Load the product's additional unit conversions (carton, box, etc.).
      final List<ProductUnit> productUnits =
          await ref.read(productUnitsProvider(product.id).future);

      // Pick the unit with the highest conversion factor, if any.
      ProductUnit? largest;
      for (final ProductUnit pu in productUnits) {
        if (largest == null || pu.conversionFactor > largest.conversionFactor) {
          largest = pu;
        }
      }

      Unit? pickedUnit;
      double pickedFactor = 1;

      if (largest != null) {
        for (final Unit u in allUnits) {
          if (u.id == largest.unitId) {
            pickedUnit = u;
            pickedFactor = largest.conversionFactor;
            break;
          }
        }
      }

      // Fall back to the product's base unit.
      if (pickedUnit == null) {
        for (final Unit u in allUnits) {
          if (u.id == product.defaultUnitId) {
            pickedUnit = u;
            break;
          }
        }
      }

      if (pickedUnit == null) {
        if (!context.mounted) return;
        _show(context, 'وحدة المنتج غير متاحة.');
        return;
      }

      // Cost per picked unit = base cost × conversion factor.
      final double pickedCost = product.costPrice * pickedFactor;

      ref.read(purchaseCartProvider.notifier).addProduct(
            product: product,
            unit: pickedUnit,
            quantity: 1,
            unitCost: pickedCost,
            conversionFactor: pickedFactor,
          );

      // Auto-focus the quantity field for the newly added line.
      ref.read(focusedCartLineProvider.notifier).state =
          '${product.id}::${pickedUnit.id}';
    } on Object {
      if (!context.mounted) return;
      _show(context, 'تعذّر إضافة المنتج.');
    }
  }

  void _show(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

// ============================================================================
// Mobile — linear list (no cards)
// ============================================================================

class _ProductList extends StatelessWidget {
  const _ProductList({required this.products, required this.onTap});

  final List<Product> products;
  final ValueChanged<Product> onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s4),
      itemCount: products.length,
      separatorBuilder: (_, __) => Divider(
        height: 1,
        color: scheme.outlineVariant.withValues(alpha: 0.4),
      ),
      itemBuilder: (BuildContext context, int index) {
        final Product product = products[index];
        return InkWell(
          onTap: () => onTap(product),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s10),
            child: Row(
              children: <Widget>[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.inventory_2_outlined,
                    size: 18,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        product.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if ((product.sku ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.s2),
                          child: Text(
                            product.sku!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Text(
                  AppFormatters.money(product.costPrice),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: AppSpacing.s4),
                Icon(Icons.chevron_left, size: 18, color: scheme.outline),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ============================================================================
// Desktop — grid of cards
// ============================================================================

class _ProductGrid extends ConsumerWidget {
  const _ProductGrid({required this.products, required this.onTap});

  final List<Product> products;
  final ValueChanged<Product> onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<Unit> units =
        ref.watch(unitsProvider).valueOrNull ?? const <Unit>[];

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s6, AppSpacing.s12, AppSpacing.s12),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 340,
        mainAxisExtent: 96,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
      ),
      itemCount: products.length,
      itemBuilder: (BuildContext context, int index) {
        final Product product = products[index];
        String? unitName;
        for (final Unit unit in units) {
          if (unit.id == product.defaultUnitId) {
            unitName = unit.name;
            break;
          }
        }
        return _ProductGridCard(
          product: product,
          unitName: unitName,
          onTap: () => onTap(product),
        );
      },
    );
  }
}

/// A purchase result card in the point-of-sale style: name and unit on the
/// right, the SKU top-left, and the cost with the stock badge and the add
/// button along the bottom.
class _ProductGridCard extends ConsumerStatefulWidget {
  const _ProductGridCard({
    required this.product,
    required this.unitName,
    required this.onTap,
  });

  final Product product;
  final String? unitName;
  final VoidCallback onTap;

  @override
  ConsumerState<_ProductGridCard> createState() => _ProductGridCardState();
}

class _ProductGridCardState extends ConsumerState<_ProductGridCard> {
  static final NumberFormat _number = NumberFormat.decimalPattern('en_US');
  static final NumberFormat _money = NumberFormat('#,##0.00', 'en_US');

  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Product product = widget.product;

    final String? branchId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState state) => state.currentBranch?.id,
      ),
    );

    // رصيد المخزن اللي الفاتورة هتتسجل عليه، مش مجموع مخازن الفرع:
    // رقم واحد في الكارت، وبيوصف المكان اللي البضاعة هتخشه.
    double? available;
    bool stockFailed = false;
    if (branchId != null) {
      final AsyncValue<Map<String, double>> stockAsync =
          ref.watch(posStockMapProvider(branchId));
      stockFailed = stockAsync.hasError && !stockAsync.hasValue;
      available = stockAsync.maybeWhen(
        data: (Map<String, double> stock) => stock[product.id] ?? 0.0,
        orElse: () => null,
      );
    }

    final bool outOfStock = available != null && available <= 0;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: Material(
        color: _isHovered
            ? scheme.primaryContainer.withValues(alpha: 0.18)
            : scheme.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: widget.onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _isHovered ? scheme.primary : scheme.outlineVariant,
              ),
            ),
            padding: const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s10, AppSpacing.s12, AppSpacing.s10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // ---- Name / unit / cost (right) ----
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        product.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (widget.unitName != null)
                        Text(
                          widget.unitName!,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      Row(
                        children: <Widget>[
                          Text(
                            'التكلفة',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.s4),
                          Text(
                            _money.format(product.costPrice),
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                // ---- SKU (top left) + stock and add (bottom left) ----
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      (product.sku ?? '').trim(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _StockChip(
                          available: available,
                          failed: stockFailed,
                          outOfStock: outOfStock,
                          unitName: widget.unitName,
                          number: _number,
                        ),
                        const SizedBox(width: AppSpacing.s6),
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.add,
                            size: 17,
                            color: scheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Stock badge on a result card: `مخزون 25 لفة`, `غير متوفر`, or a loading
/// state while the branch balances are still on their way.
class _StockChip extends StatelessWidget {
  const _StockChip({
    required this.available,
    required this.failed,
    required this.outOfStock,
    required this.unitName,
    required this.number,
  });

  final double? available;
  final bool failed;
  final bool outOfStock;
  final String? unitName;
  final NumberFormat number;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final String label;
    final Color foreground;
    if (available == null) {
      label = failed ? 'تعذّر تحميل المخزون' : 'المخزون…';
      foreground = failed ? scheme.error : scheme.onSurfaceVariant;
    } else if (outOfStock) {
      label = 'غير متوفر';
      foreground = scheme.error;
    } else {
      final String unit = unitName == null ? '' : ' ${unitName!}';
      label = 'مخزون ${number.format(available)}$unit';
      foreground = scheme.primary;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s6, vertical: AppSpacing.s3),
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
