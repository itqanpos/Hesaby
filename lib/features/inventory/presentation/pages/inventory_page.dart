// lib/features/inventory/presentation/pages/inventory_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_search_field.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import 'inventory_desktop_layout.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/domain/entities/member_permission.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../products/domain/entities/category.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/product_unit.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/category_providers.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/inventory_balance.dart';
import '../../domain/entities/stock_movement.dart';
import '../../domain/repositories/inventory_repository.dart';
import '../../../warehouse_transfer/presentation/dialogs/warehouse_transfer_dialog.dart';
import '../providers/inventory_providers.dart';
import '../../../warehouses/presentation/providers/pos_warehouse_provider.dart';
import '../../../pos/presentation/widgets/pos_warehouse_chip.dart';

/// Inventory page: current stock levels for the selected branch.
class InventoryPage extends ConsumerStatefulWidget {
  const InventoryPage({super.key});

  @override
  ConsumerState<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends ConsumerState<InventoryPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _filterType = 'all'; // 'all', 'low', 'out'

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// تحويل بضاعة بين مخزنين رئيسيين. الكتابة بتحصل على السيرفر في
  /// `transfer_stock`، وبعد النجاح بنحدّث أرصدة الفرع.
  Future<void> _openTransfer(BuildContext context, String branchId) async {
    final String? companyId =
        ref.read(companyContextProvider).currentCompany?.id;
    if (companyId == null) return;

    final bool? done = await WarehouseTransferDialog.show(
      context,
      companyId: companyId,
    );
    if (done != true || !context.mounted) return;

    ref.invalidate(inventoryBalancesProvider(branchId));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم التحويل واتحدّثت الأرصدة')),
    );
  }

  /// فلتر المخزون بقى جوّه زرار الفلتر اللي جنب البحث، مش سطر شرائح تحته.
  Future<void> _openInventoryFilter(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppColors.radiusSummary),
        ),
      ),
      builder: (BuildContext sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'فلتر المخزون',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final (String value, String label) in <(String, String)>[
                    ('all', 'الكل'),
                    ('low', 'نواقص (1–10)'),
                    ('out', 'نفد المخزون'),
                  ])
                    _FilterChip(
                      label: label,
                      value: value,
                      currentValue: _filterType,
                      onSelected: (String v) {
                        setState(() => _filterType = v);
                        Navigator.of(sheetContext).pop();
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final CompanyContextState contextState = ref.watch(companyContextProvider);
    final String? branchId = contextState.currentBranch?.id;

    if (branchId == null) {
      return AppShell(
        appBar: AppBar(title: const Text('المخزون')),
        body: const AppEmptyView(
          icon: Icons.store_mall_directory_outlined,
          title: 'لم يتم اختيار فرع',
          message: 'اختر فرعًا من الصفحة الرئيسية لعرض مخزونه.',
        ),
      );
    }

    final AsyncValue<List<InventoryBalance>> balancesAsync =
        ref.watch(inventoryBalancesProvider(branchId));
    final AsyncValue<List<Product>> productsAsync =
        ref.watch(productsProvider);
    final AsyncValue<CompanyMember?> memberAsync =
        ref.watch(currentMemberProvider);

    final CompanyMember? member = memberAsync.valueOrNull;
    final bool canAdjust = memberAsync.isLoading && !memberAsync.hasValue
        ? true
        : (member == null
            ? false
            : member.hasPermission(MemberPermission.inventoryAdjust));

    // المخزن: كل مخزن رصيده لوحده. الشريحة بتظهر بس لو الفرع فيه أكتر من
    // مخزن رئيسي (نفس قاعدة نقطة البيع)؛ فرع بمخزن واحد بيفضل زي ما هو.
    final String? companyId = contextState.currentCompany?.id;
    final PosWarehouseState? warehouseState = companyId == null
        ? null
        : ref
            .watch(
              posWarehouseProvider(
                PosWarehouseScope(companyId: companyId, branchId: branchId),
              ),
            )
            .valueOrNull;
    final String? warehouseId =
        (warehouseState?.showSelector ?? false) ? warehouseState?.selected?.id : null;
    final Map<String, double>? warehouseStock = warehouseId == null
        ? null
        : ref.watch(warehouseStockProvider(warehouseId)).valueOrNull;

    final bool anyLoading =
        balancesAsync.isLoading || productsAsync.isLoading;
    final Object? firstError = balancesAsync.error ?? productsAsync.error;
    final bool desktop = isDeskLayout(context);

    return AppShell(
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      backgroundColor: desktop ? Theme.of(context).scaffoldBackgroundColor : null,
      // إجراءات الصفحة كداتا: الشريط الموحّد بيحوّلها لزرار «إجراءات» واحد
      // بدل أربع أزرار بتزحم العنوان على الموبايل.
      appBar: AppBar(title: const Text('المخزون')),
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.request_quote_outlined,
          label: 'عرض أسعار',
          onSelected: () => context.goNamed(AppRouter.inventoryQuoteName),
        ),
        PageAction(
          icon: Icons.fact_check_outlined,
          label: 'جلسات الجرد',
          onSelected: () => _openStockCount(context),
        ),
        PageAction(
          icon: Icons.history,
          label: 'سجل الحركات',
          isEnabled: !(anyLoading || firstError != null),
          onSelected: () => _openMovements(context, branchId: branchId),
        ),
        if (canAdjust)
          PageAction(
            icon: Icons.swap_horiz,
            label: 'تحويل بين المخازن',
            onSelected: () => _openTransfer(context, branchId),
          ),
      ],
      body: desktop
          ? _buildDesktopBody(
              context,
              branchId: branchId,
              balancesAsync: balancesAsync,
              productsAsync: productsAsync,
              canAdjust: canAdjust,
              warehouseId: warehouseId,
              warehouseStock: warehouseStock,
            )
          : PullToRefresh(
        onRefresh: () async {
          ref.invalidate(inventoryBalancesProvider(branchId));
          ref.invalidate(productsProvider);
          await ref.read(inventoryBalancesProvider(branchId).future);
        },
        child: Builder(
        builder: (BuildContext context) {
          if (anyLoading) {
            return const AppLoader();
          }

          if (firstError != null) {
            return AppErrorView(
              title: 'تعذّر تحميل المخزون',
              message: _errorMessage(firstError),
              retryLabel: 'إعادة المحاولة',
              onRetry: () {
                ref.invalidate(inventoryBalancesProvider(branchId));
                ref.invalidate(productsProvider);
              },
            );
          }

          final List<Product> products =
              productsAsync.value ?? const <Product>[];

          // الأصناف النشطة اللي ملهاش صف رصيد في الفرع ده رصيدها صفر، ولازم
          // تظهر في الشاشة وفي «نفد» — بدل ما تختفي من القايمة خالص.
          final Set<String> withBalance = <String>{
            for (final InventoryBalance b
                in balancesAsync.value ?? const <InventoryBalance>[])
              b.productId,
          };
          final List<InventoryBalance> balances = <InventoryBalance>[
            ...balancesAsync.value ?? const <InventoryBalance>[],
            for (final Product product in products)
              if (product.isActive && !withBalance.contains(product.id))
                InventoryBalance(
                  id: 'zero-${product.id}',
                  companyId: product.companyId,
                  branchId: branchId,
                  productId: product.id,
                  quantityOnHand: 0,
                  averageCost: 0,
                  createdAt: product.createdAt,
                  updatedAt: product.updatedAt,
                ),
          ];

          final Map<String, Product> productsById = <String, Product>{
            for (final Product product in products) product.id: product,
          };

          final List<InventoryBalance> shown =
              _applyWarehouse(balances, warehouseStock);
          final List<InventoryBalance> filtered =
              _filter(shown, productsById, _searchQuery, _filterType);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // ---- Dashboard KPIs ----
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (warehouseId != null) ...<Widget>[
                      const Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: PosWarehouseChip(),
                        ),
                      ),
                    ],
                    _SummaryRow(balances: shown),
                    if (warehouseId != null)
                      _WarehouseTotals(
                        warehouseTotal: _totalValue(shown),
                        branchTotal: _totalValue(balances),
                      ),
                  ],
                ),
              ),

              // ---- Search + filter in one row (مواصفات v2، قسم ٦) ----
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: AppSearchField(
                  controller: _searchController,
                  hint: 'ابحث بالاسم أو SKU أو الباركود',
                  onChanged: (String value) {
                    setState(() => _searchQuery = value);
                  },
                  onClear: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                  filter: AppFilterButton(
                    count: _filterType == 'all' ? 0 : 1,
                    onPressed: () => _openInventoryFilter(context),
                  ),
                ),
              ),
              const SizedBox(height: 8),

              Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),

              // ---- List ----
              Expanded(
                child: balances.isEmpty
                    ? _InventoryStartView(
                        hasProducts: products.isNotEmpty,
                        onStartCount: () => _openStockCount(context),
                        onAddProduct: () =>
                            context.goNamed(AppRouter.productsName),
                      )
                    : filtered.isEmpty
                        ? const AppEmptyView(
                            icon: Icons.search_off_outlined,
                            title: 'لا نتائج',
                            message: 'لم يُطابق أي منتج معايير البحث أو الفلترة.',
                          )
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 12),
                            itemBuilder: (BuildContext context, int index) {
                              final InventoryBalance balance = filtered[index];
                              final Product? product = productsById[balance.productId];

                              return _BalanceCard(
                                balance: balance,
                                productName: product?.name ?? 'منتج محذوف',
                                sku: product?.sku,
                                canAdjust: canAdjust,
                                onOpenMovements: () => _openMovements(
                                  context,
                                  branchId: branchId,
                                  productId: balance.productId,
                                ),
                                onAdjust: () => _openAdjustment(
                                  context,
                                  branchId: branchId,
                                  productId: balance.productId,
                                  productName: product?.name ?? 'منتج محذوف',
                                  currentQuantity: balance.quantityOnHand,
                                ),
                              );
                            },
                          ),
              ),
            ],
          );
        },
      ),
      ),
    );
  }

  /// نسخة الديسكتوب: نفس الأرصدة والأصناف، بس بجدول ولوحة تفاصيل.
  Widget _buildDesktopBody(
    BuildContext context, {
    required String branchId,
    required AsyncValue<List<InventoryBalance>> balancesAsync,
    required AsyncValue<List<Product>> productsAsync,
    required bool canAdjust,
    required String? warehouseId,
    required Map<String, double>? warehouseStock,
  }) {
    if (balancesAsync.isLoading || productsAsync.isLoading) {
      return const DeskLoading();
    }
    final Object? error = balancesAsync.error ?? productsAsync.error;
    if (error != null) {
      return DeskErrorState(
        icon: Icons.cloud_off_outlined,
        title: 'تعذّر تحميل المخزون',
        message: _errorMessage(error),
        danger: true,
        action: DeskIconAction(
          icon: Icons.refresh,
          tooltip: 'إعادة المحاولة',
          label: 'إعادة المحاولة',
          onPressed: () {
            ref.invalidate(inventoryBalancesProvider(branchId));
            ref.invalidate(productsProvider);
          },
        ),
      );
    }

    final List<Product> products = productsAsync.value ?? const <Product>[];
    final Set<String> withBalance = <String>{
      for (final InventoryBalance b
          in balancesAsync.value ?? const <InventoryBalance>[])
        b.productId,
    };
    final List<InventoryBalance> balances = <InventoryBalance>[
      ...balancesAsync.value ?? const <InventoryBalance>[],
      for (final Product product in products)
        if (product.isActive && !withBalance.contains(product.id))
          InventoryBalance(
            id: 'zero-${product.id}',
            companyId: product.companyId,
            branchId: branchId,
            productId: product.id,
            quantityOnHand: 0,
            averageCost: 0,
            createdAt: product.createdAt,
            updatedAt: product.updatedAt,
          ),
    ];
    final List<Unit> units =
        ref.watch(unitsProvider).valueOrNull ?? const <Unit>[];
    final List<ProductCategory> categories =
        ref.watch(categoriesProvider).valueOrNull ?? const <ProductCategory>[];

    final List<InventoryBalance> shown = _applyWarehouse(balances, warehouseStock);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (warehouseId != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: <Widget>[
                const PosWarehouseChip(),
                const SizedBox(width: 12),
                Expanded(
                  child: _WarehouseTotals(
                    warehouseTotal: _totalValue(shown),
                    branchTotal: _totalValue(balances),
                    inline: true,
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: InventoryDesktopLayout(
      branchName: ref.watch(companyContextProvider).currentBranch?.name ?? '—',
      balances: shown,
      productsById: <String, Product>{
        for (final Product product in products) product.id: product,
      },
      unitNames: <String, String>{
        for (final Unit unit in units) unit.id: unit.name,
      },
      categoryNames: <String, String>{
        for (final ProductCategory category in categories)
          category.id: category.name,
      },
      canAdjust: canAdjust,
      onRefresh: () async {
        ref.invalidate(inventoryBalancesProvider(branchId));
        ref.invalidate(productsProvider);
        await ref.read(inventoryBalancesProvider(branchId).future);
      },
      onAdjust: (InventoryBalance balance, Product? product) => _openAdjustment(
        context,
        branchId: branchId,
        productId: balance.productId,
        productName: product?.name ?? 'منتج محذوف',
        currentQuantity: balance.quantityOnHand,
      ),
      onMovements: (String? productId) =>
          _openMovements(context, branchId: branchId, productId: productId),
      onTransfer: () => _openTransfer(context, branchId),
      onQuote: () => context.goNamed(AppRouter.inventoryQuoteName),
      onStockCount: () => _openStockCount(context),
          ),
        ),
      ],
    );
  }

  /// رصيد المخزن المختار بدل رصيد الفرع، مع نفس بيانات الصنف.
  List<InventoryBalance> _applyWarehouse(
    List<InventoryBalance> rows,
    Map<String, double>? stock,
  ) {
    if (stock == null) return rows;
    return <InventoryBalance>[
      for (final InventoryBalance row in rows)
        InventoryBalance(
          id: row.id,
          companyId: row.companyId,
          branchId: row.branchId,
          productId: row.productId,
          quantityOnHand: stock[row.productId] ?? 0,
          averageCost: row.averageCost,
          createdAt: row.createdAt,
          updatedAt: row.updatedAt,
          lastMovementAt: row.lastMovementAt,
        ),
    ];
  }

  static double _totalValue(List<InventoryBalance> rows) {
    double total = 0;
    for (final InventoryBalance row in rows) {
      total += row.totalValue;
    }
    return total;
  }

  List<InventoryBalance> _filter(
    List<InventoryBalance> balances,
    Map<String, Product> productsById,
    String query,
    String filterType,
  ) {
    return balances.where((balance) {
      // 1. Text Search
      final String trimmed = query.trim().toLowerCase();
      if (trimmed.isNotEmpty) {
        final Product? product = productsById[balance.productId];
        final String name = (product?.name ?? '').toLowerCase();
        final String sku = (product?.sku ?? '').toLowerCase();
        final String barcode = (product?.barcode ?? '').toLowerCase();
        if (!name.contains(trimmed) &&
            !sku.contains(trimmed) &&
            !barcode.contains(trimmed)) {
          return false;
        }
      }

      // 2. Status Filter
      if (filterType == 'out') return balance.quantityOnHand <= 0;
      if (filterType == 'low') {
        return balance.quantityOnHand > 0 && balance.quantityOnHand <= 10;
      }
      return true;
    }).toList(growable: false);
  }

  Future<void> _openAdjustment(
    BuildContext context, {
    required String branchId,
    required String productId,
    required String productName,
    required double currentQuantity,
  }) async {
    final bool? saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => _StockAdjustmentDialog(
        branchId: branchId,
        productId: productId,
        productName: productName,
        currentQuantity: currentQuantity,
      ),
    );

    if (!context.mounted || saved != true) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('تم تسجيل الحركة')));
  }

  void _openMovements(BuildContext context, {required String branchId, String? productId}) {
    context.goNamed(
      AppRouter.stockMovementsName,
      extra: <String, String?>{'branchId': branchId, 'productId': productId},
    );
  }

  void _openStockCount(BuildContext context) {
    context.goNamed(AppRouter.stockCountSessionsName);
  }
}

// -----------------------------------------------------------------------------
// Filters
// -----------------------------------------------------------------------------

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.value,
    required this.currentValue,
    required this.onSelected,
  });

  final String label;
  final String value;
  final String currentValue;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: currentValue == value,
      onSelected: (_) => onSelected(value),
      showCheckmark: false,
    );
  }
}

// -----------------------------------------------------------------------------
// Summary Dashboard
// -----------------------------------------------------------------------------

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.balances});

  final List<InventoryBalance> balances;

  @override
  Widget build(BuildContext context) {
    int itemCount = 0;
    int outOfStock = 0;
    int lowStock = 0;
    double totalValue = 0;

    for (final InventoryBalance b in balances) {
      itemCount++;
      if (b.quantityOnHand <= 0) {
        outOfStock++;
      } else if (b.quantityOnHand <= 10) {
        lowStock++;
      }
      totalValue += b.totalValue;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _SummaryCard(
              icon: Icons.inventory_2_outlined,
              label: 'منتجات',
              value: AppFormatters.integer(itemCount),
              color: const Color(0xFF0288D1),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _SummaryCard(
              icon: Icons.attach_money_outlined,
              label: 'القيمة',
              value: AppFormatters.money(totalValue),
              color: const Color(0xFF0F7B6C),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _SummaryCard(
              icon: Icons.warning_amber_outlined,
              label: 'نواقص',
              value: AppFormatters.integer(lowStock),
              color: lowStock > 0 ? Colors.orange : const Color(0xFF7B5E3A),
              emphasize: lowStock > 0,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _SummaryCard(
              icon: Icons.cancel_outlined,
              label: 'نفد',
              value: AppFormatters.integer(outOfStock),
              color: outOfStock > 0 ? const Color(0xFFC62828) : const Color(0xFF7B5E3A),
              emphasize: outOfStock > 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.emphasize = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: emphasize ? color.withValues(alpha: 0.08) : scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: emphasize ? color.withValues(alpha: 0.5) : scheme.outlineVariant,
          width: emphasize ? 1.2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: emphasize ? color : scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: emphasize ? color : scheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Enterprise Balance Card
// -----------------------------------------------------------------------------

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.productName,
    required this.sku,
    required this.canAdjust,
    required this.onOpenMovements,
    required this.onAdjust,
  });

  final InventoryBalance balance;
  final String productName;
  final String? sku;
  final bool canAdjust;
  final VoidCallback onOpenMovements;
  final VoidCallback onAdjust;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final bool isOutOfStock = balance.quantityOnHand <= 0;
    final bool isLowStock = balance.quantityOnHand > 0 && balance.quantityOnHand <= 10;

    final Color statusColor = isOutOfStock
        ? scheme.error
        : (isLowStock ? Colors.orange.shade800 : const Color(0xFF0F7B6C));

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onOpenMovements,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(
              color: isOutOfStock ? scheme.error.withValues(alpha: 0.3) : scheme.outlineVariant,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // ---- Header Row (Icon + Info + Quick Add) ----
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: statusColor.withValues(alpha: 0.12),
                      foregroundColor: statusColor,
                      child: const Icon(Icons.inventory_2_outlined, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            productName,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (sku != null && sku!.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              'SKU: $sku',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (canAdjust)
                      IconButton.filledTonal(
                        tooltip: 'تسجيل حركة',
                        icon: const Icon(Icons.add, size: 20),
                        onPressed: onAdjust,
                        style: IconButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                
                // ---- Footer Row (Qty Badge + Pricing) ----
                Row(
                  children: <Widget>[
                    // Status Badge
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(isOutOfStock ? Icons.warning_amber_rounded : Icons.check_circle_outline, size: 16, color: statusColor),
                          const SizedBox(width: 4),
                          Text(
                            AppFormatters.quantity(balance.quantityOnHand),
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: statusColor,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    // Pricing
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'القيمة: ${AppFormatters.money(balance.totalValue)}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'متوسط التكلفة: ${AppFormatters.money(balance.averageCost)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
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

// -----------------------------------------------------------------------------
// Unit option — internal value object for the adjustment dialog
// -----------------------------------------------------------------------------

@immutable
class _UnitOption {
  const _UnitOption({
    required this.id,
    required this.name,
    required this.conversionFactor,
    required this.isBase,
  });

  final String id;
  final String name;
  final double conversionFactor;
  final bool isBase;
}

// -----------------------------------------------------------------------------
// Adjustment dialog
// -----------------------------------------------------------------------------

class _StockAdjustmentDialog extends ConsumerStatefulWidget {
  const _StockAdjustmentDialog({
    required this.branchId,
    required this.productId,
    required this.productName,
    required this.currentQuantity,
  });

  final String branchId;
  final String productId;
  final String productName;
  final double currentQuantity;

  @override
  ConsumerState<_StockAdjustmentDialog> createState() =>
      _StockAdjustmentDialogState();
}

class _StockAdjustmentDialogState
    extends ConsumerState<_StockAdjustmentDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _quantityController = TextEditingController();
  final TextEditingController _unitCostController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  String _movementType = StockMovementType.adjustmentIn;
  String? _selectedUnitId;

  bool _isSubmitting = false;
  InventoryFailureType? _failureType;

  bool get _isIncoming =>
      _movementType == StockMovementType.adjustmentIn ||
      _movementType == StockMovementType.openingBalance;

  @override
  void dispose() {
    _quantityController.dispose();
    _unitCostController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  List<_UnitOption> _buildUnitOptions(
    List<ProductUnit> productUnits,
    List<Unit> units,
    String baseUnitId,
  ) {
    String nameOf(String unitId) {
      for (final Unit u in units) {
        if (u.id == unitId) return u.name;
      }
      return 'وحدة';
    }

    final List<_UnitOption> options = <_UnitOption>[
      _UnitOption(
        id: baseUnitId,
        name: nameOf(baseUnitId),
        conversionFactor: 1,
        isBase: true,
      ),
    ];

    for (final ProductUnit pu in productUnits) {
      options.add(
        _UnitOption(
          id: pu.unitId,
          name: nameOf(pu.unitId),
          conversionFactor: pu.conversionFactor,
          isBase: false,
        ),
      );
    }

    return options;
  }

  _UnitOption? _resolveSelectedOption(List<_UnitOption> options) {
    if (options.isEmpty) return null;

    final String? id = _selectedUnitId;
    if (id != null) {
      for (final _UnitOption o in options) {
        if (o.id == id) return o;
      }
    }
    return options.first;
  }

  Future<void> _submit(List<_UnitOption> options) async {
    FocusScope.of(context).unfocus();

    if (_failureType != null) {
      setState(() => _failureType = null);
    }

    final bool isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    final _UnitOption? unit = _resolveSelectedOption(options);
    if (unit == null) {
      setState(() => _failureType = InventoryFailureType.invalidMovement);
      return;
    }

    final double? enteredQuantity =
        double.tryParse(_quantityController.text.trim());
    if (enteredQuantity == null || enteredQuantity <= 0) {
      setState(() => _failureType = InventoryFailureType.invalidMovement);
      return;
    }

    final double baseQuantity = enteredQuantity * unit.conversionFactor;
    final double signedBaseQuantity =
        _isIncoming ? baseQuantity : -baseQuantity;

    final String costText = _unitCostController.text.trim();
    final double? enteredUnitCost = costText.isEmpty
        ? null
        : double.tryParse(costText);
    final double? baseUnitCost = enteredUnitCost == null
        ? null
        : enteredUnitCost / unit.conversionFactor;

    final String notesText = _notesController.text.trim();
    final String? notes = notesText.isEmpty ? null : notesText;

    setState(() => _isSubmitting = true);

    final InventoryBalancesNotifier notifier =
        ref.read(inventoryBalancesProvider(widget.branchId).notifier);

    try {
      await notifier.recordMovement(
        productId: widget.productId,
        movementType: _movementType,
        quantity: signedBaseQuantity,
        unitId: unit.id,
        unitCost: _isIncoming ? baseUnitCost : null,
        notes: notes,
      );

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on InventoryException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _failureType = error.type;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _failureType = InventoryFailureType.unknown;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final InventoryFailureType? failure = _failureType;

    final AsyncValue<List<ProductUnit>> productUnitsAsync =
        ref.watch(productUnitsProvider(widget.productId));
    final AsyncValue<List<Unit>> unitsAsync = ref.watch(unitsProvider);
    final AsyncValue<List<Product>> productsAsync =
        ref.watch(productsProvider);

    String? baseUnitId;
    productsAsync.whenData((List<Product> products) {
      for (final Product p in products) {
        if (p.id == widget.productId) {
          baseUnitId = p.defaultUnitId;
          break;
        }
      }
    });

    final bool ready = productUnitsAsync.hasValue &&
        unitsAsync.hasValue &&
        baseUnitId != null;

    if (!ready) {
      return AlertDialog(
        title: Text('حركة مخزون — ${widget.productName}'),
        content: const SizedBox(
          height: 120,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final List<_UnitOption> options = _buildUnitOptions(
      productUnitsAsync.value ?? const <ProductUnit>[],
      unitsAsync.value ?? const <Unit>[],
      baseUnitId!,
    );
    final _UnitOption? selected = _resolveSelectedOption(options);
    final bool showOpening =
        widget.currentQuantity <= 0 &&
            _movementType != StockMovementType.adjustmentOut;

    final double? entered = double.tryParse(_quantityController.text.trim());
    final double? basePreview =
        (entered == null || selected == null)
            ? null
            : entered * selected.conversionFactor;

    return AlertDialog(
      title: Text('حركة مخزون — ${widget.productName}'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'الرصيد الحالي: '
                  '${AppFormatters.quantity(widget.currentQuantity)} '
                  '${options.first.name}',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),

                SegmentedButton<String>(
                  segments: <ButtonSegment<String>>[
                    if (showOpening)
                      const ButtonSegment<String>(
                        value: StockMovementType.openingBalance,
                        label: Text('افتتاحي'),
                        icon: Icon(Icons.flag_outlined),
                      ),
                    const ButtonSegment<String>(
                      value: StockMovementType.adjustmentIn,
                      label: Text('إدخال'),
                      icon: Icon(Icons.arrow_downward),
                    ),
                    const ButtonSegment<String>(
                      value: StockMovementType.adjustmentOut,
                      label: Text('إخراج'),
                      icon: Icon(Icons.arrow_upward),
                    ),
                  ],
                  selected: <String>{_movementType},
                  onSelectionChanged: _isSubmitting
                      ? null
                      : (Set<String> selection) {
                          if (selection.isEmpty) return;
                          setState(() {
                            _movementType = selection.first;
                          });
                        },
                ),
                const SizedBox(height: 12),

                if (options.length > 1)
                  DropdownButtonFormField<String>(
                    initialValue: selected?.id,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'الوحدة',
                      border: OutlineInputBorder(),
                    ),
                    items: <DropdownMenuItem<String>>[
                      for (final _UnitOption option in options)
                        DropdownMenuItem<String>(
                          value: option.id,
                          child: Text(
                            option.isBase
                                ? '${option.name} (أساسية)'
                                : '${option.name} '
                                    '(= ${AppFormatters.quantity(option.conversionFactor)} '
                                    '${options.first.name})',
                          ),
                        ),
                    ],
                    onChanged: _isSubmitting
                        ? null
                        : (String? value) {
                            setState(() => _selectedUnitId = value);
                          },
                  ),
                if (options.length > 1) const SizedBox(height: 12),

                AppTextField(
                  controller: _quantityController,
                  label: 'الكمية (${selected?.name ?? "وحدة"})',
                  hint: 'مثال: 5',
                  enabled: !_isSubmitting,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  validator: (String? value) {
                    final String trimmed = value?.trim() ?? '';
                    if (trimmed.isEmpty) return 'الرجاء إدخال الكمية';
                    final double? parsed = double.tryParse(trimmed);
                    if (parsed == null) return 'الرجاء إدخال رقم صحيح';
                    if (parsed <= 0) return 'يجب أن تكون الكمية أكبر من صفر';

                    if (_movementType ==
                            StockMovementType.adjustmentOut &&
                        selected != null) {
                      final double base =
                          parsed * selected.conversionFactor;
                      if (base > widget.currentQuantity) {
                        final double maxInUnit = widget.currentQuantity /
                            selected.conversionFactor;
                        return 'الكمية تتجاوز الرصيد. الأقصى: '
                            '${AppFormatters.quantity(maxInUnit)} '
                            '${selected.name}';
                      }
                    }
                    return null;
                  },
                ),

                if (basePreview != null &&
                    selected != null &&
                    !selected.isBase) ...<Widget>[
                  const SizedBox(height: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            Icons.info_outline,
                            size: 16,
                            color: scheme.onPrimaryContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'سيُسجَّل: '
                              '${AppFormatters.quantity(basePreview)} '
                              '${options.first.name} '
                              '(${AppFormatters.quantity(entered ?? 0)} × '
                              '${AppFormatters.quantity(selected.conversionFactor)})',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onPrimaryContainer,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                if (_isIncoming) ...<Widget>[
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: _unitCostController,
                    label: 'تكلفة الوحدة — اختياري '
                        '(${selected?.name ?? "وحدة"})',
                    hint: 'اتركه فارغًا للاحتفاظ بالمتوسط الحالي',
                    enabled: !_isSubmitting,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (String? value) {
                      final String trimmed = value?.trim() ?? '';
                      if (trimmed.isEmpty) return null;
                      final double? parsed = double.tryParse(trimmed);
                      if (parsed == null) return 'الرجاء إدخال رقم صحيح';
                      if (parsed < 0) return 'لا يمكن أن تكون التكلفة سالبة';
                      return null;
                    },
                  ),
                ],

                const SizedBox(height: 12),

                AppTextField(
                  controller: _notesController,
                  label: 'ملاحظات — اختياري',
                  enabled: !_isSubmitting,
                  maxLines: 3,
                  validator: (String? value) {
                    final String trimmed = value?.trim() ?? '';
                    if (trimmed.length > 1000) {
                      return 'الملاحظات طويلة جدًا (الحد الأقصى 1000 حرف)';
                    }
                    return null;
                  },
                ),

                if (failure != null) ...<Widget>[
                  const SizedBox(height: 12),
                  _FailureBanner(message: _failureMessage(failure)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: <Widget>[
        AppButton(
          label: 'إلغاء',
          variant: AppButtonVariant.text,
          onPressed:
              _isSubmitting ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          label: 'تسجيل',
          isLoading: _isSubmitting,
          onPressed: _isSubmitting ? null : () => _submit(options),
        ),
      ],
      backgroundColor: scheme.surface,
      scrollable: false,
    );
  }
}

// -----------------------------------------------------------------------------
// Inline error banner
// -----------------------------------------------------------------------------

class _FailureBanner extends StatelessWidget {
  const _FailureBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.error.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              Icons.error_outline,
              color: scheme.onErrorContainer,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Localization helpers
// -----------------------------------------------------------------------------

String _errorMessage(Object error) {
  if (error is InventoryException) {
    return _failureMessage(error.type);
  }
  return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
}

String _failureMessage(InventoryFailureType type) => switch (type) {
      InventoryFailureType.network =>
        'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.',
      InventoryFailureType.unauthorized =>
        'انتهت صلاحية الجلسة أو لا تملك صلاحية. يرجى تسجيل الدخول مجددًا.',
      InventoryFailureType.notFound =>
        'الرصيد المطلوب غير موجود أو تم حذفه.',
      InventoryFailureType.insufficientStock =>
        'الرصيد غير كافٍ. لا يمكن إخراج كمية أكبر من المتوفرة.',
      InventoryFailureType.productNotFound =>
        'المنتج المختار غير متاح. يرجى إعادة اختياره.',
      InventoryFailureType.branchNotFound =>
        'الفرع المختار غير متاح. يرجى إعادة اختياره.',
      InventoryFailureType.invalidMovementType =>
        'نوع الحركة غير معروف.',
      InventoryFailureType.invalidMovement =>
        'بيانات الحركة غير صحيحة. يرجى التحقق من القيم.',
      InventoryFailureType.invalidResponse =>
        'تعذّر قراءة بيانات المخزون. يرجى المحاولة لاحقًا.',
      InventoryFailureType.unknown =>
        'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.',
    };

// -----------------------------------------------------------------------------
// First-run view
// -----------------------------------------------------------------------------

/// صفحة المخزون لشركة لسه بادئة: مفيش أرقام، فبنقول له يبدأ منين بدل ما
/// يسيب الشاشة فاضية من غير أي زرار.
class _InventoryStartView extends StatelessWidget {
  const _InventoryStartView({
    required this.hasProducts,
    required this.onStartCount,
    required this.onAddProduct,
  });

  final bool hasProducts;
  final VoidCallback onStartCount;
  final VoidCallback onAddProduct;

  @override
  Widget build(BuildContext context) {
    if (!hasProducts) {
      return AppEmptyView(
        icon: Icons.inventory_2_outlined,
        title: 'لسه مفيش منتجات',
        message: 'ضيف منتجاتك الأول، وبعدها سجّل رصيدك الافتتاحي من جلسة جرد.',
        action: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AppButton(
              label: 'إضافة منتج',
              icon: Icons.add,
              onPressed: onAddProduct,
            ),
            const SizedBox(height: 8),
            AppButton(
              label: 'جلسات الجرد',
              icon: Icons.fact_check_outlined,
              variant: AppButtonVariant.secondary,
              onPressed: onStartCount,
            ),
          ],
        ),
      );
    }

    return AppEmptyView(
      icon: Icons.fact_check_outlined,
      title: 'لسه مفيش رصيد في الفرع ده',
      message: 'سجّل رصيدك الافتتاحي من جلسة جرد: بتدخل الكميات اللي عندك على '
          'الأرض، والنظام يبني عليها الحركة والتكلفة.',
      action: AppButton(
        label: 'بدء جرد افتتاحي',
        icon: Icons.fact_check_outlined,
        onPressed: onStartCount,
      ),
    );
  }
}

/// سطرين تحت الجدول: اللي فوق جزء من الكل مش رقم تاني.
class _WarehouseTotals extends StatelessWidget {
  const _WarehouseTotals({
    required this.warehouseTotal,
    required this.branchTotal,
    this.inline = false,
  });

  final double warehouseTotal;
  final double branchTotal;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextStyle? style = theme.textTheme.bodySmall
        ?.copyWith(color: scheme.onSurfaceVariant);
    final Widget warehouse = Text(
      'إجمالي المخزن: ${AppFormatters.money(warehouseTotal)}',
      style: style?.copyWith(
        color: scheme.onSurface,
        fontWeight: FontWeight.w700,
      ),
    );
    final Widget branch = Text(
      'إجمالي الفرع: ${AppFormatters.money(branchTotal)}',
      style: style,
    );

    if (inline) {
      return Row(
        children: <Widget>[
          warehouse,
          const SizedBox(width: 16),
          branch,
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Row(
        children: <Widget>[
          warehouse,
          const SizedBox(width: 16),
          branch,
        ],
      ),
    );
  }
}
