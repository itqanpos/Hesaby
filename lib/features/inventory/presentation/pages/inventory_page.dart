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
import '../../../../shared/widgets/pull_to_refresh.dart';
import 'inventory_desktop_layout.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/domain/entities/member_permission.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../products/domain/entities/category.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/category_providers.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/inventory_balance.dart';
import '../../domain/repositories/inventory_repository.dart';
import '../../../warehouse_transfer/presentation/dialogs/warehouse_transfer_dialog.dart';
import '../providers/inventory_providers.dart';
import '../../../reports/domain/entities/inventory_reports.dart';
import '../../../reports/presentation/providers/reports_providers.dart';
import '../../../warehouses/presentation/providers/pos_warehouse_provider.dart';
import '../../../pos/presentation/widgets/pos_warehouse_chip.dart';
import '../../../../shared/utils/server_error_message.dart';
import '../../../../../shared/widgets/app_feedback.dart';


/// متوسط التكلفة للعرض: خانتين عشريتين على الأقل، وبيفضل يزوّد لـ4 لو الرقم
/// فيه كسور حقيقية (10.0050 → 10.005) عشان «الكمية × التكلفة = القيمة» تفضل
/// مطابقة بالنظر. الأرقام المستوية زي 62 بتظهر 62.00.
String _costText(double value) {
  String text = AppFormatters.unitCost(value);
  if (text.contains('.')) {
    while (text.endsWith('0') && text.split('.').last.length > 2) {
      text = text.substring(0, text.length - 1);
    }
  }
  return text;
}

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
    showAppMessage(context, 'تم التحويل واتحدّثت الأرصدة');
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
                  fontSize: AppFontSize.f14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: AppSpacing.s12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final (String value, String label) in <(String, String)>[
                    ('all', 'الكل'),
                    ('low', 'نواقص'),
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
        appBar: AppBar(title: const Text('مخزون الفرع')),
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
    // مفيش «افتراضي مسموح» لحد ما العضو يتحمّل: الصلاحية تتقرا من بيانات
    // العضو بس، وإلا الإجراء بيلمع لحظة لأي حد ثم يختفي.
    final bool canAdjust =
        member?.hasPermission(MemberPermission.inventoryAdjust) ?? false;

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
      appBar: AppBar(title: const Text('مخزون الفرع')),
      pageActions: <PageAction>[
        // الجرد أول إجراء: هو المسار الوحيد لتصحيح كمية — مفيش إدخال كمية
        // مباشر من كارت الصنف بعد 19 ديسمبر.
        PageAction(
          icon: Icons.fact_check_outlined,
          label: 'الجرد',
          onSelected: () => _openStockCount(context),
        ),
        PageAction(
          icon: Icons.request_quote_outlined,
          label: 'عرض أسعار',
          onSelected: () => context.goNamed(AppRouter.inventoryQuoteName),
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

          // تقسيم رصيد كل صنف (مخزن / عهدة مناديب / إجمالي) من نفس تقرير
          // تقييم المخزون، عشان أرقام الشاشتين تتطابق بالحرف.
          final Map<String, StockValuationItem> splitById =
              ref.watch(stockValuationProvider).maybeWhen(
                    data: (StockValuationReport r) =>
                        <String, StockValuationItem>{
                      for (final StockValuationItem i in r.items) i.productId: i,
                    },
                    orElse: () => const <String, StockValuationItem>{},
                  );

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

              // صف الفلتر: الإجراء الأساسي فوق القايمة، مفيش زرار في الهيدر.
              // ولما المخزون فاضي الحالة الفاضية هي اللي بتعرض زرار الجرد.
              if (balances.isNotEmpty)
                Row(
                  children: <Widget>[
                    FilledButton.icon(
                      onPressed: () => _openStockCount(context),
                      icon: const Icon(Icons.fact_check_outlined,
                          size: AppSpacing.s18),
                      label: const Text('الجرد'),
                    ),
                  ],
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
              const SizedBox(height: AppSpacing.s8),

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
                            separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.s12),
                            itemBuilder: (BuildContext context, int index) {
                              final InventoryBalance balance = filtered[index];
                              final Product? product = productsById[balance.productId];

                              return _BalanceCard(
                                balance: balance,
                                split: splitById[balance.productId],
                                productName: product?.name ?? 'منتج محذوف',
                                sku: product?.sku,
                                minStock: product?.minStock,
                                onOpenMovements: () => _openMovements(
                                  context,
                                  branchId: branchId,
                                  productId: balance.productId,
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
                const SizedBox(width: AppSpacing.s12),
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
      splitById: ref.watch(stockValuationProvider).maybeWhen(
            data: (StockValuationReport r) => <String, StockValuationItem>{
              for (final StockValuationItem i in r.items) i.productId: i,
            },
            orElse: () => const <String, StockValuationItem>{},
          ),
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
        return _isLowStock(
          balance.quantityOnHand,
          productsById[balance.productId]?.minStock,
        );
      }
      return true;
    }).toList(growable: false);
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

class _SummaryRow extends ConsumerWidget {
  const _SummaryRow({required this.balances});

  final List<InventoryBalance> balances;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    int itemCount = 0;
    double totalValue = 0;

    for (final InventoryBalance b in balances) {
      itemCount++;
      totalValue += b.totalValue;
    }

    // النواقص والنفد من نفس مصدر تقرير المخزون المنخفض (`min_stock` بتاع كل
    // صنف)، مش من رقم ثابت في الشاشة. الرقم الثابت (<= 10) كان بيعدّ كل
    // صنف رصيده أقل من عشرة على إنه «ناقص» حتى لو مفيش له حد أدنى متسجل،
    // فالشاشة كانت بتقول 1114 والتقرير صفر.
    final AsyncValue<List<LowStockItem>> lowStockAsync =
        ref.watch(lowStockProvider);
    final List<LowStockItem> lowStockItems =
        lowStockAsync.valueOrNull ?? const <LowStockItem>[];
    // «نفد» من القايمة المعروضة نفسها: أي صنف رصيده صفر. التقرير مش بيرجّع
    // الأصناف اللي ملهاش حد أدنى متسجل، فكان بيقول 0 والصفوف بتقول «نفد»
    // (سكرين شوت 1280: أصناف 1,122 · نفد 0 وفوقيهم 1,114 صف «نفد»).
    final int outOfStock =
        balances.where((InventoryBalance b) => b.quantityOnHand <= 0).length;
    // «نواقص» من التقرير: اللي رصيده فوق الصفر وتحت الحد الأدنى المسجّل.
    final int lowStock =
        lowStockItems.where((LowStockItem i) => !i.isOutOfStock).length;
    // التقرير لسه بيحمّل أو فشل: «مش معروف» مش صفر. الصفر الكدّاب ده هو اللي
    // خلّى الهيدر يقول «نواقص 0 · نفد 0» جنب صفوف حالتها «نفد».
    final bool known = lowStockAsync.hasValue;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _SummaryCard(
              icon: Icons.inventory_2_outlined,
              label: 'منتجات',
              value: AppFormatters.integer(itemCount),
              color: AppColors.info,
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: _SummaryCard(
              icon: Icons.attach_money_outlined,
              label: 'القيمة',
              value: AppFormatters.money(totalValue),
              color: AppColors.tealAction,
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: _SummaryCard(
              icon: Icons.warning_amber_outlined,
              label: 'نواقص',
              value: known ? AppFormatters.integer(lowStock) : '—',
              color: known && lowStock > 0
                  ? AppColors.warningVivid
                  : AppColors.brownSoft,
              emphasize: known && lowStock > 0,
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: _SummaryCard(
              icon: Icons.cancel_outlined,
              label: 'نفد',
              // «نفد» مالوش علاقة بالتقرير: بيتعدّ من نفس القايمة المعروضة،
              // فبيظهر حتى لو التقرير لسه بيحمّل.
              value: AppFormatters.integer(outOfStock),
              color: outOfStock > 0
                  ? DeskColors.danger
                  : AppColors.brownSoft,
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
                const SizedBox(width: AppSpacing.s4),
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
            const SizedBox(height: AppSpacing.s8),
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

/// «نواقص» = صنف له حد أدنى متسجل (أكبر من صفر)، ورصيده أكبر من صفر
/// وأقل من أو يساوي الحد الأدنى. صنف مالوش حد أدنى مش «ناقص» — مفيش حد
/// اتعداه، فمش بيظهر في عدّاد ولا في فلتر.
bool _isLowStock(double quantity, double? minStock) =>
    minStock != null && minStock > 0 && quantity > 0 && quantity <= minStock;

// -----------------------------------------------------------------------------
// Enterprise Balance Card
// -----------------------------------------------------------------------------

/// صف التقسيم: في المخزن | مع المناديب | الإجمالي — نفس تقسيم تقييم المخزون.
class _SplitRow extends StatelessWidget {
  const _SplitRow({required this.split});

  final StockValuationItem split;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _SplitCell(
            label: 'في المخزن',
            value: AppFormatters.quantity(split.warehouseQty),
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: _SplitCell(
            label: 'مع المناديب',
            value: AppFormatters.quantity(split.custodyQty),
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: _SplitCell(
            label: 'الإجمالي',
            value: AppFormatters.quantity(split.quantityOnHand),
            emphasize: true,
          ),
        ),
      ],
    );
  }
}

class _SplitCell extends StatelessWidget {
  const _SplitCell({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s8,
        vertical: AppSpacing.s6,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppColors.radiusSummary),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.brownSoft,
              fontSize: AppFontSize.f14,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppSpacing.s2),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: AppFontSize.f14,
              fontWeight: FontWeight.w800,
              color: emphasize ? AppColors.tealAction : AppColors.ink,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.balance,
    required this.productName,
    required this.sku,
    required this.minStock,
    required this.onOpenMovements,
    this.split,
  });

  final InventoryBalance balance;

  /// تقسيم الرصيد (مخزن / عهدة مناديب / إجمالي) من تقرير تقييم المخزون.
  /// بيبقى null لو التقرير لسه بيحمّل أو فشل، وساعتها بنعرض الرصيد الكلي بس.
  final StockValuationItem? split;
  final String productName;
  final double? minStock;
  final String? sku;
  final VoidCallback onOpenMovements;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final bool isOutOfStock = balance.quantityOnHand <= 0;
    final bool isLowStock = _isLowStock(balance.quantityOnHand, minStock);

    final Color statusColor = isOutOfStock
        ? scheme.error
        : (isLowStock ? Colors.orange.shade800 : AppColors.tealAction);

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
                    const SizedBox(width: AppSpacing.s12),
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
                            const SizedBox(height: AppSpacing.s2),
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
                  ],
                ),
                const SizedBox(height: AppSpacing.s12),

                if (split != null) ...<Widget>[
                  _SplitRow(split: split!),
                  const SizedBox(height: AppSpacing.s8),
                ],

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
                          const SizedBox(width: AppSpacing.s4),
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
                        const SizedBox(height: AppSpacing.s2),
                        Text(
                          'متوسط التكلفة: ${_costText(balance.averageCost)}',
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
// Localization helpers
// -----------------------------------------------------------------------------

String _errorMessage(Object error) {
  // رسالة السيرفر الحقيقية الأول (حد الباقة، قيود البيانات…)
  final String? server = serverMessageOf(error);
  if (server != null) return server;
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
            const SizedBox(height: AppSpacing.s8),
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
          const SizedBox(width: AppSpacing.s16),
          branch,
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Row(
        children: <Widget>[
          warehouse,
          const SizedBox(width: AppSpacing.s16),
          branch,
        ],
      ),
    );
  }
}
