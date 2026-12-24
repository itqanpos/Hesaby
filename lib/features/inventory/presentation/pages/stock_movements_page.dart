// lib/features/inventory/presentation/pages/stock_movements_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../../app/theme/app_colors.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import 'stock_movements_desktop_layout.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../domain/entities/stock_movement.dart';
import '../../domain/repositories/inventory_repository.dart';
import '../providers/inventory_providers.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_search_field.dart';
import '../../../../shared/widgets/simple_filter_sheet.dart';
import '../../../../shared/utils/server_error_message.dart';

/// Stock movements ledger page.
class StockMovementsPage extends ConsumerStatefulWidget {
  const StockMovementsPage({super.key});

  @override
  ConsumerState<StockMovementsPage> createState() => _StockMovementsPageState();
}

class _StockMovementsPageState extends ConsumerState<StockMovementsPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _filterType = 'all'; // 'all', 'in', 'out'

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, String?>? extra = _readExtra(context);
    final String? extraBranchId = extra?['branchId'];
    final String? extraProductId = extra?['productId'];

    final CompanyContextState contextState = ref.watch(companyContextProvider);
    final String? branchId = extraBranchId ?? contextState.currentBranch?.id;

    if (branchId == null) {
      return AppShell(
        appBar: AppBar(
          title: const Text('سجل الحركات'),
        ),
        body: const AppEmptyView(
          icon: Icons.store_mall_directory_outlined,
          title: 'لم يتم اختيار فرع',
          message: 'اختر فرعًا من الصفحة الرئيسية لعرض سجل حركاته.',
        ),
      );
    }

    final AsyncValue<List<StockMovement>> movementsAsync =
        ref.watch(stockMovementsProvider(branchId));
    final AsyncValue<List<Product>> productsAsync =
        ref.watch(productsProvider);

    final bool anyLoading =
        movementsAsync.isLoading || productsAsync.isLoading;
    final Object? firstError = movementsAsync.error ?? productsAsync.error;
    final bool desktop = isDeskLayout(context);

    return AppShell(
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      backgroundColor: desktop ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: AppBar(
        title: const Text('سجل الحركات'),
      ),
      body: desktop
          ? _buildDesktopBody(
              branchId: branchId,
              movementsAsync: movementsAsync,
              productsAsync: productsAsync,
              extraProductId: extraProductId,
            )
          : PullToRefresh(
        onRefresh: () async {
          await ref
              .read(stockMovementsProvider(branchId).notifier)
              .refresh();
        },
        child: Builder(
        builder: (BuildContext context) {
          if (anyLoading) {
            return const AppLoader();
          }

          if (firstError != null) {
            return AppErrorView(
              title: 'تعذّر تحميل سجل الحركات',
              message: _errorMessage(firstError),
              retryLabel: 'إعادة المحاولة',
              onRetry: () {
                ref.invalidate(stockMovementsProvider(branchId));
                ref.invalidate(productsProvider);
              },
            );
          }

          final List<StockMovement> allMovements =
              movementsAsync.value ?? const <StockMovement>[];
          final List<Product> products =
              productsAsync.value ?? const <Product>[];

          final Map<String, Product> productsById = <String, Product>{
            for (final Product product in products) product.id: product,
          };

          // 1. Filter by extraProductId if passed
          List<StockMovement> movements = extraProductId == null
              ? allMovements
              : allMovements
                  .where((StockMovement m) => m.productId == extraProductId)
                  .toList(growable: false);

          // 2. Apply Search
          if (_searchQuery.isNotEmpty) {
            final String query = _searchQuery.toLowerCase();
            movements = movements.where((StockMovement m) {
              final String pName = productsById[m.productId]?.name.toLowerCase() ?? '';
              return pName.contains(query);
            }).toList(growable: false);
          }

          // 3. Apply Type Filter
          if (_filterType == 'in') {
            movements = movements.where((StockMovement m) => m.isIncrease).toList(growable: false);
          } else if (_filterType == 'out') {
            movements = movements.where((StockMovement m) => !m.isIncrease).toList(growable: false);
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _SearchAndFilters(
                searchController: _searchController,
                searchQuery: _searchQuery,
                filterType: _filterType,
                onSearchChanged: (String v) => setState(() => _searchQuery = v),
                onClearSearch: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
                onFilterChanged: (String v) => setState(() => _filterType = v),
              ),
              _MovementsSummary(movements: movements),
              Expanded(
                child: movements.isEmpty
                    ? AppEmptyView(
                        icon: Icons.history,
                        title: 'لا توجد حركات',
                        message: _searchQuery.isNotEmpty || _filterType != 'all'
                            ? 'لا توجد حركات تطابق البحث أو الفلتر.'
                            : extraProductId == null
                                ? 'لم تُسجَّل أي حركة مخزون في هذا الفرع بعد.'
                                : 'لم تُسجَّل أي حركة لهذا المنتج في هذا الفرع بعد.',
                      )
                    : ListView.separated(physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        itemCount: movements.length,
                        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.s8),
                        itemBuilder: (BuildContext context, int index) {
                          final StockMovement movement = movements[index];
                          final Product? product = productsById[movement.productId];

                          return _MovementCard(
                            movement: movement,
                            productName: product?.name ?? 'منتج محذوف',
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

  /// نسخة الديسكتوب من السجل: جدول كثيف + لوحة تفاصيل. مفيش طباعة هنا.
  Widget _buildDesktopBody({
    required String branchId,
    required AsyncValue<List<StockMovement>> movementsAsync,
    required AsyncValue<List<Product>> productsAsync,
    required String? extraProductId,
  }) {
    if (movementsAsync.isLoading || productsAsync.isLoading) {
      return const DeskLoading();
    }
    final Object? error = movementsAsync.error ?? productsAsync.error;
    if (error != null) {
      return DeskErrorState(
        icon: Icons.cloud_off_outlined,
        title: 'تعذّر تحميل سجل الحركات',
        message: _errorMessage(error),
        danger: true,
        action: DeskIconAction(
          icon: Icons.refresh,
          tooltip: 'إعادة المحاولة',
          label: 'إعادة المحاولة',
          onPressed: () {
            ref.invalidate(stockMovementsProvider(branchId));
            ref.invalidate(productsProvider);
          },
        ),
      );
    }

    final List<Product> products = productsAsync.value ?? const <Product>[];
    final Map<String, Product> productsById = <String, Product>{
      for (final Product product in products) product.id: product,
    };
    final List<StockMovement> allMovements =
        movementsAsync.value ?? const <StockMovement>[];
    final List<StockMovement> movements = extraProductId == null
        ? allMovements
        : allMovements
            .where((StockMovement m) => m.productId == extraProductId)
            .toList(growable: false);

    return StockMovementsDesktopLayout(
      branchName: ref.watch(companyContextProvider).currentBranch?.name ?? '—',
      movements: movements,
      productsById: productsById,
      productFilterName:
          extraProductId == null ? null : productsById[extraProductId]?.name,
      onRefresh: () async {
        await ref.read(stockMovementsProvider(branchId).notifier).refresh();
      },
    );
  }

  /// Reads the `extra` value passed by the router, when present.
  static Map<String, String?>? _readExtra(BuildContext context) {
    final GoRouterState state = GoRouterState.of(context);
    final Object? extra = state.extra;
    if (extra is Map<String, String?>) {
      return extra;
    }
    if (extra is Map) {
      final Map<String, String?> casted = <String, String?>{};
      for (final MapEntry<Object?, Object?> entry in extra.entries) {
        final Object? key = entry.key;
        final Object? value = entry.value;
        if (key is String && (value == null || value is String)) {
          casted[key] = value as String?;
        }
      }
      return casted.isEmpty ? null : casted;
    }
    return null;
  }
}

// -----------------------------------------------------------------------------
// Search & Filters Bar
// -----------------------------------------------------------------------------

/// كارت ملخص فوق السجل: عدد الحركات | إجمالي الكمية | إجمالي التكلفة.
/// كل رقم مجموع مباشر من صفوف الحركات المعروضة — مفيش قاعدة حساب جديدة.
class _MovementsSummary extends StatelessWidget {
  const _MovementsSummary({required this.movements});

  final List<StockMovement> movements;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    double totalQty = 0;
    double totalCost = 0;
    bool anyCost = false;
    for (final StockMovement m in movements) {
      totalQty += m.quantity;
      final double? unitCost = m.unitCost;
      if (unitCost != null) {
        anyCost = true;
        totalCost += m.quantity * unitCost;
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        0,
        AppSpacing.s16,
        AppSpacing.s12,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _SummaryCell(
              label: 'حركات',
              value: AppFormatters.integer(movements.length),
              theme: theme,
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: _SummaryCell(
              label: 'الكمية',
              value: AppFormatters.quantity(totalQty),
              theme: theme,
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: _SummaryCell(
              label: 'التكلفة',
              value: anyCost ? AppFormatters.money(totalCost) : '—',
              theme: theme,
              emphasize: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCell extends StatelessWidget {
  const _SummaryCell({
    required this.label,
    required this.value,
    required this.theme,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final ThemeData theme;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s8,
        vertical: AppSpacing.s6,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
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
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppSpacing.s2),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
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

class _SearchAndFilters extends StatelessWidget {
  const _SearchAndFilters({
    required this.searchController,
    required this.searchQuery,
    required this.filterType,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onFilterChanged,
  });

  final TextEditingController searchController;
  final String searchQuery;
  final String filterType;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<String> onFilterChanged;

  /// صف الـchips اتشال: بحث + زرار فلتر واحد بيفتح شيت فيه وارد/صادر.
  Future<void> _openFilter(BuildContext context) async {
    final SimpleFilterResult<String>? picked =
        await showSimpleFilterSheet<String>(
      context: context,
      sectionTitle: 'نوع الحركة',
      current: filterType,
      options: const <(String?, String)>[
        ('all', 'الكل'),
        ('in', 'إدخال (وارد)'),
        ('out', 'إخراج (صادر)'),
      ],
    );
    if (picked == null) return;
    onFilterChanged(picked.$1 ?? 'all');
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: AppSearchField(
            controller: searchController,
            hint: 'ابحث باسم المنتج...',
            onChanged: onSearchChanged,
            onClear: onClearSearch,
            filter: AppFilterButton(
              count: filterType == 'all' ? 0 : 1,
              onPressed: () => _openFilter(context),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        Divider(height: 1, color: scheme.outlineVariant),
      ],
    );
  }
}


// -----------------------------------------------------------------------------
// Movement Card (Improved Design)
// -----------------------------------------------------------------------------

class _MovementCard extends StatelessWidget {
  const _MovementCard({
    required this.movement,
    required this.productName,
  });

  final StockMovement movement;
  final String productName;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isIncrease = movement.isIncrease;

    // Green for incoming (increase), Red for outgoing (decrease)
    final Color accent = isIncrease ? AppColors.tealAction : scheme.error;

    final NumberFormat numberFormat = NumberFormat.decimalPattern('en_US');
    final NumberFormat moneyFormat = NumberFormat.currency(
      locale: 'en_US',
      symbol: AppFormatters.amountPrefix,
      decimalDigits: 2,
    );

    final DateFormat dateTimeFormat = DateFormat('yyyy/MM/dd HH:mm', 'en_US');

    final String quantityLabel =
        '${isIncrease ? '+' : '-'}'
        '${numberFormat.format(movement.absoluteQuantity)}';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // Icon
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isIncrease ? Icons.arrow_downward : Icons.arrow_upward,
                    color: accent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: AppSpacing.s12),
                // Product & Meta Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        productName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: AppSpacing.s6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              _movementTypeLabel(movement.movementType),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                          Text(
                            dateTimeFormat.format(movement.createdAt.toLocal()),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                // Quantity & Cost
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text(
                      quantityLabel,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (movement.hasUnitCost) ...[
                      const SizedBox(height: AppSpacing.s2),
                      Text(
                        'تكلفة: ${moneyFormat.format(movement.unitCost!)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            if (movement.hasNotes) ...[
              const SizedBox(height: AppSpacing.s10),
              const Divider(height: 1),
              const SizedBox(height: AppSpacing.s8),
              Text(
                movement.notes!,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: scheme.onSurfaceVariant,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Localization helpers
// -----------------------------------------------------------------------------

String _movementTypeLabel(String type) => switch (type) {
      StockMovementType.adjustmentIn => 'تسوية إدخال',
      StockMovementType.adjustmentOut => 'تسوية إخراج',
      StockMovementType.purchaseIn => 'شراء',
      StockMovementType.saleOut => 'بيع',
      StockMovementType.transferIn => 'تحويل وارد',
      StockMovementType.transferOut => 'تحويل صادر',
      StockMovementType.returnIn => 'مرتجع وارد',
      StockMovementType.returnOut => 'مرتجع صادر',
      StockMovementType.openingBalance => 'رصيد افتتاحي',
      _ => 'حركة',
    };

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
        'السجل المطلوب غير موجود أو تم حذفه.',
      InventoryFailureType.insufficientStock =>
        'الرصيد غير كافٍ.',
      InventoryFailureType.productNotFound => 'المنتج المختار غير متاح.',
      InventoryFailureType.branchNotFound => 'الفرع المختار غير متاح.',
      InventoryFailureType.invalidMovementType => 'نوع الحركة غير معروف.',
      InventoryFailureType.invalidMovement =>
        'بيانات الحركة غير صحيحة.',
      InventoryFailureType.invalidResponse =>
        'تعذّر قراءة سجل الحركات. يرجى المحاولة لاحقًا.',
      InventoryFailureType.unknown =>
        'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.',
    };
