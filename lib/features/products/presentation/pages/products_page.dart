// lib/features/products/presentation/pages/products_page.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
import '../../../../shared/widgets/row_actions.dart';
import '../../../companies/presentation/widgets/subscription_guard.dart';
import '../../domain/entities/category.dart';
import '../../domain/entities/product.dart';
import '../../domain/entities/unit.dart';
import '../../domain/repositories/product_repository.dart';
import '../providers/category_providers.dart';
import '../providers/product_providers.dart';
import '../providers/unit_providers.dart';
import 'product_form_dialog.dart';
import 'product_units_dialog.dart';
import 'products_desktop_layout.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/simple_filter_sheet.dart';
import '../../../../shared/utils/server_error_message.dart';

/// Product management page.
///
/// Layout (top → bottom):
/// 1. KPI row (total / active / inactive) — global for the whole company.
/// 2. Search field (debounced, server-side).
/// 3. Status chips + Category dropdown + Sort dropdown — server-side.
/// 4. Paginated product list (20 items per page, auto-loads on scroll).
///
/// **Interaction model:** tapping a product card does nothing — actions
/// live in the per-card overflow menu. This prevents accidental edits
/// while scrolling.
///
/// **Phase T-1:** all write entry points (add / edit / toggle / delete /
/// manage units) are guarded by [SubscriptionGuard.ensureCanWrite]. An
/// expired account can still browse, search, and filter the catalog.
class ProductsPage extends ConsumerStatefulWidget {
  const ProductsPage({super.key});

  @override
  ConsumerState<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends ConsumerState<ProductsPage> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Scroll → load more
  // ---------------------------------------------------------------------------

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    // `position` بيبقى موجود قبل أول layout (بعد ما الـcontroller يتمسّك
    // بالـScrollable)، وقراءة أبعاد قبل ما الـRenderBox يتعملها layout بترمي
    // «Bad state: RenderBox was not laid out» — وده كان بيتكرر على الويب مع
    // كل rebuild للقائمة.
    final ScrollPosition position = _scrollController.position;
    if (!position.hasContentDimensions || !position.hasPixels) return;
    final double threshold = position.maxScrollExtent * 0.85;
    if (position.pixels >= threshold) {
      unawaited(ref.read(pagedProductsProvider.notifier).loadMore());
    }
  }

  // ---------------------------------------------------------------------------
  // Search — debounced
  // ---------------------------------------------------------------------------

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      ref.read(productsFilterProvider.notifier).setSearch(value);
      _jumpToTop();
    });
  }

  /// الرجوع لأول القائمة بعد البحث/الفلاتر.
  ///
  /// بيتأجل لآخر الـframe: لحظة تغيير الفلاتر القائمة ممكن تكون بتتبني من
  /// جديد (أو اتستبدلت بواجهة «مفيش نتائج»)، و`jumpTo` على scrollable لسه
  /// ماتعملّهاش layout بيرمي «Bad state: RenderBox was not laid out».
  void _jumpToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final ScrollPosition position = _scrollController.position;
      if (!position.hasContentDimensions || !position.hasPixels) return;
      _scrollController.jumpTo(0);
    });
  }

  void _clearAllFilters() {
    _searchController.clear();
    ref.read(productsFilterProvider.notifier).clearAll();
    _jumpToTop();
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final AsyncValue<ProductCounts> countsAsync =
        ref.watch(productCountsProvider);
    final AsyncValue<List<ProductCategory>> categoriesAsync =
        ref.watch(categoriesProvider);
    final AsyncValue<List<Unit>> unitsAsync = ref.watch(unitsProvider);
    final AsyncValue<PagedProducts> pagedAsync =
        ref.watch(pagedProductsProvider);
    final ProductsFilter filter = ref.watch(productsFilterProvider);

    final bool anyLoading = categoriesAsync.isLoading || unitsAsync.isLoading;
    final Object? firstError =
        categoriesAsync.error ?? unitsAsync.error;

    final bool desktop = isDeskLayout(context);

    return AppShell(
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      backgroundColor: desktop ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: AppBar(
        title: const Text('المنتجات'),
      ),
      pageActions: <PageAction>[
      ],
      body: desktop
          ? _buildDesktopBody(
              context,
              categoriesAsync: categoriesAsync,
              unitsAsync: unitsAsync,
              pagedAsync: pagedAsync,
              countsAsync: countsAsync,
              filter: filter,
            )
          : Builder(
        builder: (BuildContext context) {
          if (anyLoading) {
            return const AppLoader();
          }
          if (firstError != null) {
            return AppErrorView(
              title: 'تعذّر تحميل البيانات الأساسية',
              message: _errorMessage(firstError),
              retryLabel: 'إعادة المحاولة',
              onRetry: () {
                ref.invalidate(categoriesProvider);
                ref.invalidate(unitsProvider);
              },
            );
          }

          final List<ProductCategory> categories =
              categoriesAsync.value ?? const <ProductCategory>[];
          final List<Unit> units = unitsAsync.value ?? const <Unit>[];

          final Map<String, String> categoryNames = <String, String>{
            for (final ProductCategory category in categories)
              category.id: category.name,
          };
          final Map<String, String> unitNames = <String, String>{
            for (final Unit unit in units) unit.id: unit.name,
          };

          final bool hasActiveFilters =
              filter.searchQuery.trim().isNotEmpty ||
                  filter.categoryId != null ||
                  filter.isActive != null ||
                  filter.sortField != ProductSortField.name ||
                  !filter.sortAscending;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s8, bottom: AppSpacing.s12),
                child: _KpiRow(
                  counts: countsAsync.valueOrNull ??
                      const ProductCounts.zero(),
                  isLoading: countsAsync.isLoading,
                  activeFilter: filter.isActive,
                  onStatusTap: (bool? status) {
                    ref.read(productsFilterProvider.notifier).setStatus(status);
                    _jumpToTop();
                  },
                ),
              ),

              // جدول لكل فئة: عدد الأصناف | التكلفة | سعر البيع — جمع مباشر
              // من بيانات الأصناف نفسها (نفس اللي الكارت بيعرضه).
              _CategoryBreakdown(categoryNames: categoryNames),
              const SizedBox(height: AppSpacing.s8),

              // بحث + زرار فلتر واحد في نفس الصف (مفيش صف chips).
              AppSearchField(
                controller: _searchController,
                hint: 'ابحث بالاسم أو SKU أو الباركود',
                onChanged: _onSearchChanged,
                onClear: () {
                  _searchController.clear();
                  _searchDebounce?.cancel();
                  ref.read(productsFilterProvider.notifier).setSearch('');
                  _jumpToTop();
                },
                filter: AppFilterButton(
                  count: _activeFilterCount(filter),
                  onPressed: () => _openFilterSheet(context, categories),
                ),
              ),

              const SizedBox(height: AppSpacing.s8),

              // صف الفلتر: الإضافة الأساسية فوق القايمة.
              if (pagedAsync.valueOrNull?.items.isNotEmpty ?? false)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AppButton(
                    label: 'إضافة منتج',
                    icon: Icons.add,
                    onPressed: () => _openProductForm(context),
                  ),
                ),

              Expanded(
                child: Builder(
                  builder: (BuildContext context) {
                    final PagedProducts? paged = pagedAsync.valueOrNull;
                    final bool isInitialLoad =
                        pagedAsync.isLoading && (paged?.items.isEmpty ?? true);
                    final Object? pagedError = pagedAsync.error;

                    if (isInitialLoad) {
                      return const AppLoader();
                    }

                    Widget content;

                    if (pagedError != null &&
                        (paged?.items.isEmpty ?? true)) {
                      content = AppErrorView(
                        title: 'تعذّر تحميل المنتجات',
                        message: _errorMessage(pagedError),
                        retryLabel: 'إعادة المحاولة',
                        onRetry: () => ref
                            .read(pagedProductsProvider.notifier)
                            .refresh(),
                      );
                    } else {
                      final List<Product> items =
                          paged?.items ?? const <Product>[];

                      if (items.isEmpty) {
                        if (hasActiveFilters) {
                          content = AppEmptyView(
                            icon: Icons.search_off_outlined,
                            title: 'لا نتائج',
                            message:
                                'لم يُطابق أي منتج الفلاتر أو كلمة البحث.',
                            action: AppButton(
                              label: 'مسح الفلاتر',
                              icon: Icons.filter_alt_off_outlined,
                              variant: AppButtonVariant.secondary,
                              onPressed: _clearAllFilters,
                            ),
                          );
                        } else {
                          content = AppEmptyView(
                            icon: Icons.inventory_2_outlined,
                            title: 'لا توجد منتجات',
                            message: units.isEmpty
                                ? 'أضف وحدة قياس واحدة على الأقل قبل إنشاء المنتجات.'
                                : 'ابدأ بإضافة أول منتج إلى كتالوجك.',
                            action: units.isEmpty
                                ? null
                                : AppButton(
                                    label: 'إضافة منتج',
                                    icon: Icons.add,
                                    onPressed: () =>
                                        _openProductForm(context),
                                  ),
                          );
                        }
                      } else {
                        final bool showLoader = paged?.isLoadingMore ?? false;

                        content = ListView.separated(
                          controller: _scrollController,
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.only(bottom: AppSpacing.s24),
                          itemCount: items.length + (showLoader ? 1 : 0),
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: AppSpacing.s8),
                          itemBuilder: (BuildContext context, int index) {
                            if (index >= items.length) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: AppSpacing.s16),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              );
                            }
                            final Product product = items[index];
                            return _ProductCard(
                              product: product,
                              categoryName: product.categoryId == null
                                  ? null
                                  : categoryNames[product.categoryId],
                              unitName: unitNames[product.defaultUnitId],
                              onEdit: () => _openProductForm(
                                context,
                                product: product,
                              ),
                              onToggleActive: () =>
                                  _toggleActive(context, product),
                              onDelete: () => _confirmDelete(context, product),
                              onManageUnits: () =>
                                  _openProductUnits(context, product),
                            );
                          },
                        );
                      }
                    }

                    // Wrap non-scrollable content (empty/error views) so the RefreshIndicator works.
                    if (content is! ListView) {
                      content = LayoutBuilder(
                        builder: (BuildContext context, BoxConstraints constraints) {
                          return SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minHeight: constraints.maxHeight),
                              child: content,
                            ),
                          );
                        }
                      );
                    }

                    return RefreshIndicator(
                      onRefresh: () async {
                        ref.invalidate(productCountsProvider);
                        // ✅ إضافة await لإصلاح تحذير المحلل وضمان بقاء المؤشر حتى انتهاء التحديث
                        await ref.read(pagedProductsProvider.notifier).refresh();
                        // Small delay to ensure the refresh indicator is visible if data loads instantly
                        await Future<void>.delayed(const Duration(milliseconds: 300));
                      },
                      child: content,
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  /// نسخة الديسكتوب: جدول الكتالوج + لوحة تفاصيل فيها كل الإجراءات.
  Widget _buildDesktopBody(
    BuildContext context, {
    required AsyncValue<List<ProductCategory>> categoriesAsync,
    required AsyncValue<List<Unit>> unitsAsync,
    required AsyncValue<PagedProducts> pagedAsync,
    required AsyncValue<ProductCounts> countsAsync,
    required ProductsFilter filter,
  }) {
    if (categoriesAsync.isLoading || unitsAsync.isLoading) {
      return const DeskLoading();
    }
    final Object? error = categoriesAsync.error ?? unitsAsync.error;
    if (error != null) {
      return DeskErrorState(
        icon: Icons.cloud_off_outlined,
        title: 'تعذّر تحميل البيانات الأساسية',
        message: _errorMessage(error),
        danger: true,
        action: DeskIconAction(
          icon: Icons.refresh,
          tooltip: 'إعادة المحاولة',
          label: 'إعادة المحاولة',
          onPressed: () {
            ref.invalidate(categoriesProvider);
            ref.invalidate(unitsProvider);
          },
        ),
      );
    }
    final PagedProducts paged =
        pagedAsync.value ?? const PagedProducts.initial();

    return ProductsDesktopLayout(
      products: paged.items,
      counts: countsAsync.valueOrNull ?? const ProductCounts.zero(),
      filter: filter,
      categories: <({String id, String name})>[
        for (final ProductCategory category
            in categoriesAsync.value ?? const <ProductCategory>[])
          (id: category.id, name: category.name),
      ],
      unitNames: <String, String>{
        for (final Unit unit in unitsAsync.value ?? const <Unit>[])
          unit.id: unit.name,
      },
      hasMore: paged.hasMore,
      isLoadingMore: paged.isLoadingMore,
      onSearch: (String value) {
        _searchDebounce?.cancel();
        _searchDebounce = Timer(
          const Duration(milliseconds: 300),
          () => ref.read(productsFilterProvider.notifier).setSearch(value),
        );
      },
      onCategory: (String? id) =>
          ref.read(productsFilterProvider.notifier).setCategory(id),
      onStatus: (bool? status) =>
          ref.read(productsFilterProvider.notifier).setStatus(status),
      onSort: (ProductSortField field, bool ascending) =>
          ref.read(productsFilterProvider.notifier)
              .setSort(field, ascending: ascending),
      onRefresh: () async {
        ref.invalidate(productCountsProvider);
        await ref.read(pagedProductsProvider.notifier).refresh();
      },
      onLoadMore: () => ref.read(pagedProductsProvider.notifier).loadMore(),
      onAdd: () => _openProductForm(context),
      onEdit: (Product product) =>
          _openProductForm(context, product: product),
      onUnits: (Product product) => _openProductUnits(context, product),
      onToggleActive: (Product product) => _toggleActive(context, product),
      onDelete: (Product product) => _confirmDelete(context, product),
    );
  }

  /// عدد الفلاتر الشغّالة — بيظهر كبادج على زرار الفلتر.
  int _activeFilterCount(ProductsFilter filter) {
    int count = 0;
    if (filter.isActive != null) count++;
    if (filter.categoryId != null) count++;
    if (filter.sortField != ProductSortField.name || !filter.sortAscending) {
      count++;
    }
    return count;
  }

  Future<void> _openFilterSheet(
    BuildContext context,
    List<ProductCategory> categories,
  ) async {
    final ProductsFilter filter = ref.read(productsFilterProvider);
    final Map<String, String>? picked = await showFilterSheet(
      context: context,
      sections: <FilterSection>[
        FilterSection(
          key: 'status',
          title: 'الحالة',
          value: switch (filter.isActive) {
            null => '',
            true => 'active',
            false => 'inactive',
          },
          options: const <(String, String)>[
            ('', 'الكل'),
            ('active', 'نشط'),
            ('inactive', 'معطّل'),
          ],
        ),
        if (categories.isNotEmpty)
          FilterSection(
            key: 'category',
            title: 'التصنيف',
            value: filter.categoryId ?? '',
            options: <(String, String)>[
              const ('', 'كل التصنيفات'),
              for (final ProductCategory category in categories)
                (category.id, category.name),
            ],
          ),
        FilterSection(
          key: 'sort',
          title: 'الترتيب',
          value: '${filter.sortField.name}|${filter.sortAscending ? 'asc' : 'desc'}',
          options: <(String, String)>[
            for (final ProductSortField field in ProductSortField.values) ...<
                (String, String)>[
              ('${field.name}|asc', '${_sortLabel(field)} ↑'),
              ('${field.name}|desc', '${_sortLabel(field)} ↓'),
            ],
          ],
        ),
      ],
    );
    if (picked == null) return;

    final String status = picked['status'] ?? '';
    final String sortRaw = picked['sort'] ?? '';
    final List<String> sortParts = sortRaw.split('|');
    final List<ProductSortField> fields = ProductSortField.values
        .where((ProductSortField f) =>
            sortParts.isNotEmpty && f.name == sortParts.first)
        .toList(growable: false);

    ref.read(productsFilterProvider.notifier)
      ..setStatus(switch (status) {
        'active' => true,
        'inactive' => false,
        _ => null,
      })
      ..setCategory((picked['category'] ?? '').isEmpty
          ? null
          : picked['category'])
      ..setSort(
        fields.isEmpty ? filter.sortField : fields.first,
        ascending: sortParts.length < 2 ? filter.sortAscending : sortParts[1] == 'asc',
      );
    _jumpToTop();
  }

  static String _sortLabel(ProductSortField field) {
    switch (field) {
      case ProductSortField.name:
        return 'الاسم';
      case ProductSortField.sellingPrice:
        return 'سعر البيع';
      case ProductSortField.costPrice:
        return 'التكلفة';
      case ProductSortField.createdAt:
        return 'تاريخ الإضافة';
    }
  }

  Future<void> _openProductForm(
    BuildContext context, {
    Product? product,
  }) async {
    final bool allowed = await SubscriptionGuard.ensureCanWrite(
      context: context,
      ref: ref,
    );
    if (!allowed || !context.mounted) return;

    final bool? saved = await showProductFormDialog(
      context: context,
      existing: product,
    );

    if (!context.mounted || saved != true) {
      return;
    }

    showAppMessage(context, product == null ? 'تم إضافة المنتج' : 'تم تحديث المنتج');
  }

  Future<void> _openProductUnits(
    BuildContext context,
    Product product,
  ) async {
    final bool allowed = await SubscriptionGuard.ensureCanWrite(
      context: context,
      ref: ref,
    );
    if (!allowed || !context.mounted) return;

    await showProductUnitsDialog(
      context: context,
      product: product,
    );
  }

  Future<void> _toggleActive(
    BuildContext context,
    Product product,
  ) async {
    final bool allowed = await SubscriptionGuard.ensureCanWrite(
      context: context,
      ref: ref,
    );
    if (!allowed || !context.mounted) return;

    try {
      await ref.read(productsProvider.notifier).updateProduct(
            productId: product.id,
            isActive: !product.isActive,
          );
      if (!context.mounted) {
        return;
      }
      showAppMessage(context, product.isActive ? 'تم تعطيل المنتج' : 'تم تفعيل المنتج');
    } on ProductException catch (error) {
      if (!context.mounted) {
        return;
      }
      _showError(context, error);
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    Product product,
  ) async {
    final bool allowed = await SubscriptionGuard.ensureCanWrite(
      context: context,
      ref: ref,
    );
    if (!allowed || !context.mounted) return;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('حذف المنتج'),
        content: Text(
          'هل تريد حذف "${product.name}"؟ سيتم حذف كل تحويلات الوحدات '
          'المرتبطة به. لا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: <Widget>[
          AppButton(
            label: 'إلغاء',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: 'حذف',
            variant: AppButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) {
      return;
    }

    try {
      await ref.read(productsProvider.notifier).deleteProduct(product.id);
      if (!context.mounted) {
        return;
      }
      showAppMessage(context, 'تم حذف المنتج');
    } on ProductException catch (error) {
      if (!context.mounted) {
        return;
      }
      _showError(context, error);
    }
  }
}

// ============================================================================
// KPI row
// ============================================================================

/// جدول الفئات: الفئة | عدد الأصناف | التكلفة | سعر البيع.
/// الأرقام مجموع مباشر من بيانات الأصناف المعروضة في الكارت (costPrice /
/// sellingPrice)، مفيش قاعدة حساب جديدة.
class _CategoryBreakdown extends ConsumerWidget {
  const _CategoryBreakdown({required this.categoryNames});

  final Map<String, String> categoryNames;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final List<Product> products =
        ref.watch(productsProvider).valueOrNull ?? const <Product>[];

    final Map<String, ({int count, double cost, double price})> byCategory =
        <String, ({int count, double cost, double price})>{};
    for (final Product product in products) {
      final String key = product.categoryId ?? '';
      final ({int count, double cost, double price}) current =
          byCategory[key] ?? (count: 0, cost: 0, price: 0);
      byCategory[key] = (
        count: current.count + 1,
        cost: current.cost + product.costPrice,
        price: current.price + product.sellingPrice,
      );
    }

    if (byCategory.isEmpty) return const SizedBox.shrink();

    final List<String> keys = byCategory.keys.toList()
      ..sort((String a, String b) {
        final int byCount =
            byCategory[b]!.count.compareTo(byCategory[a]!.count);
        if (byCount != 0) return byCount;
        return (categoryNames[a] ?? 'بدون فئة')
            .compareTo(categoryNames[b] ?? 'بدون فئة');
      });

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppColors.radiusSummary),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                flex: 4,
                child: Text(
                  'الفئة',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.brownSoft,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  'أصناف',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.brownSoft,
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: Text(
                  'التكلفة',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.brownSoft,
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: Text(
                  'سعر البيع',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.brownSoft,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: AppSpacing.s12),
          for (final String key in keys)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s4),
              child: Row(
                children: <Widget>[
                  Expanded(
                    flex: 4,
                    child: Text(
                      categoryNames[key] ?? 'بدون فئة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      AppFormatters.integer(byCategory[key]!.count),
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: Text(
                      AppFormatters.money(byCategory[key]!.cost),
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: Text(
                      AppFormatters.money(byCategory[key]!.price),
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _KpiRow extends StatelessWidget {
  const _KpiRow({
    required this.counts,
    required this.isLoading,
    required this.activeFilter,
    required this.onStatusTap,
  });

  final ProductCounts counts;
  final bool isLoading;
  final bool? activeFilter;
  final ValueChanged<bool?> onStatusTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _KpiCard(
            icon: Icons.inventory_2_outlined,
            label: 'الإجمالي',
            value: isLoading
                ? '…'
                : AppFormatters.integer(counts.total),
            color: AppColors.info,
            selected: activeFilter == null,
            onTap: () => onStatusTap(null),
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: _KpiCard(
            icon: Icons.check_circle_outline,
            label: 'نشط',
            value: isLoading
                ? '…'
                : AppFormatters.integer(counts.active),
            color: AppColors.accent,
            selected: activeFilter == true,
            onTap: () => onStatusTap(true),
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: _KpiCard(
            icon: Icons.pause_circle_outline,
            label: 'معطّل',
            value: isLoading
                ? '…'
                : AppFormatters.integer(counts.inactive),
            color: AppColors.warning,
            selected: activeFilter == false,
            onTap: () => onStatusTap(false),
          ),
        ),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? color : AppColors.cardBorder,
              width: selected ? 1.8 : 1,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10, vertical: AppSpacing.s8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.s4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(icon, size: 14, color: color),
                  ),
                  const SizedBox(width: AppSpacing.s6),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s6),
              Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: selected ? color : scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Filter bar
// ============================================================================

// ============================================================================
// Product card
// ============================================================================

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.categoryName,
    required this.unitName,
    required this.onEdit,
    required this.onToggleActive,
    required this.onDelete,
    required this.onManageUnits,
  });

  final Product product;
  final String? categoryName;
  final String? unitName;
  final VoidCallback onEdit;
  final VoidCallback onToggleActive;
  final VoidCallback onDelete;
  final VoidCallback onManageUnits;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isActive = product.isActive;

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            CircleAvatar(
              radius: 20,
              backgroundColor: isActive
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHighest,
              foregroundColor: isActive
                  ? scheme.onPrimaryContainer
                  : scheme.onSurfaceVariant,
              child: Text(
                product.name.characters.first.toUpperCase(),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          product.name,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!isActive)
                        _Badge(
                          label: 'معطّل',
                          background: scheme.surfaceContainerHighest,
                          foreground: scheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                  if (product.hasSku || product.hasBarcode) ...<Widget>[
                    const SizedBox(height: AppSpacing.s3),
                    _CodeLine(product: product),
                  ],
                  if (categoryName != null || unitName != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.s6),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: <Widget>[
                        if (categoryName != null)
                          _Badge(
                            icon: Icons.category_outlined,
                            label: categoryName!,
                            background: scheme.tertiaryContainer,
                            foreground: scheme.onTertiaryContainer,
                          ),
                        if (unitName != null)
                          _Badge(
                            icon: Icons.straighten_outlined,
                            label: unitName!,
                            background: scheme.secondaryContainer,
                            foreground: scheme.onSecondaryContainer,
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AppSpacing.s8),
                  // السعر والتكلفة كل واحد في عمود رقمي لوحده تحت عنوانه،
                  // أرقام نضيفة من غير رمز عملة جوه القيمة (نفس أسلوب جدول
                  // الفواتير) — بدل ما الاتنين يتزاحموا في سطر واحد ويلفّوا.
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      _PriceCell(
                        label: AppFormatters.withCurrencyUnit('سعر البيع'),
                        value: AppFormatters.moneyPlain(product.sellingPrice),
                        emphasized: true,
                      ),
                      const SizedBox(width: AppSpacing.s18),
                      _PriceCell(
                        label: AppFormatters.withCurrencyUnit('التكلفة'),
                        value: AppFormatters.moneyPlain(product.costPrice),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            RowActionsButton(
              actions: <PageAction>[
                PageAction(
                  icon: Icons.edit_outlined,
                  label: 'تعديل',
                  onSelected: onEdit,
                ),
                PageAction(
                  icon: Icons.swap_horiz_outlined,
                  label: 'وحدات إضافية',
                  onSelected: onManageUnits,
                ),
                PageAction(
                  icon: isActive
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  label: isActive ? 'تعطيل' : 'تفعيل',
                  onSelected: onToggleActive,
                ),
                PageAction(
                  icon: Icons.delete_outline,
                  label: 'حذف',
                  isDestructive: true,
                  onSelected: onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Small pieces
// -----------------------------------------------------------------------------

/// خانة رقمية صغيرة: عنوان فوقه، والرقم تحته في عمود واحد.
class _PriceCell extends StatelessWidget {
  const _PriceCell({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: AppFontSize.f10_5,
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontSize: AppFontSize.f13,
            fontWeight: FontWeight.w800,
            color: emphasized ? scheme.primary : scheme.onSurface,
          ),
        ),
      ],
    );
  }
}

class _CodeLine extends StatelessWidget {
  const _CodeLine({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final List<String> parts = <String>[];
    if (product.hasSku) {
      parts.add('SKU: ${product.sku}');
    }
    if (product.hasBarcode) {
      parts.add('Barcode: ${product.barcode}');
    }

    return Text(
      parts.join('  ·  '),
      style: theme.textTheme.bodySmall?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8, vertical: AppSpacing.s2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 12, color: foreground),
              const SizedBox(width: AppSpacing.s4),
            ],
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Enums
// ============================================================================


// ============================================================================
// Localization helpers
// ============================================================================

String _errorMessage(Object error) {
  // رسالة السيرفر الحقيقية الأول (حد الباقة، قيود البيانات…)
  final String? server = serverMessageOf(error);
  if (server != null) return server;
  if (error is ProductException) {
    return _failureMessage(error.type);
  }
  return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
}

void _showError(BuildContext context, ProductException error) {
  showAppError(context, _failureMessage(error.type));
}

String _failureMessage(ProductFailureType type) => switch (type) {
      ProductFailureType.network =>
        'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.',
      ProductFailureType.unauthorized =>
        'انتهت صلاحية الجلسة أو لا تملك صلاحية. يرجى تسجيل الدخول مجددًا.',
      ProductFailureType.notFound =>
        'المنتج المطلوب غير موجود أو تم حذفه.',
      ProductFailureType.skuConflict =>
        'يوجد منتج آخر بنفس الـ SKU في هذه الشركة.',
      ProductFailureType.barcodeConflict =>
        'يوجد منتج آخر بنفس الباركود في هذه الشركة.',
      ProductFailureType.categoryNotFound =>
        'التصنيف المختار غير متاح. يرجى إعادة اختياره.',
      ProductFailureType.unitNotFound =>
        'وحدة القياس المختارة غير متاحة. يرجى إعادة اختيارها.',
      ProductFailureType.inUse =>
        'المنتج ده مستخدم في فواتير أو حركات مخزون، فمينفعش يتحذف — '
            'عطّله بدل الحذف عشان تاريخه يفضل سليم.',
      ProductFailureType.invalidResponse =>
        'تعذّر قراءة بيانات المنتجات. يرجى المحاولة لاحقًا.',
      ProductFailureType.unknown =>
        'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.',
    };
