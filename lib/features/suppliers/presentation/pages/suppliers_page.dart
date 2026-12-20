// lib/features/suppliers/presentation/pages/suppliers_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../../purchases/presentation/dialogs/supplier_payment_dialog.dart';
import '../../domain/entities/supplier.dart';
import '../../domain/repositories/supplier_repository.dart';
import '../providers/supplier_providers.dart';
import '../providers/supplier_stats_providers.dart';
import '../widgets/supplier_card_widgets.dart';
import '../widgets/supplier_form_dialog.dart';
import '../widgets/supplier_support.dart';
import 'suppliers_desktop_view.dart';
import '../../../../shared/widgets/app_search_field.dart';
import '../../../../shared/widgets/simple_filter_sheet.dart';
import '../../../../app/theme/app_colors.dart';

/// Supplier management page.
///
/// Layout (top → bottom):
/// 1. KPI row (total / active / inactive) — clickable status shortcuts.
/// 2. Search field (name / code / phone).
/// 3. Status chips + Sort dropdown.
/// 4. Enhanced supplier card showing the running balance.
///
/// **Interaction model:** tapping a supplier card opens its account
/// statement. Edit / payment / toggle / delete are reachable only from
/// the per-card overflow menu — accidental taps never open the edit form.
class SuppliersPage extends ConsumerStatefulWidget {
  const SuppliersPage({super.key});

  @override
  ConsumerState<SuppliersPage> createState() => _SuppliersPageState();
}

class _SuppliersPageState extends ConsumerState<SuppliersPage> {
  final TextEditingController _searchController = TextEditingController();

  String _searchQuery = '';
  SupplierStatusFilter _statusFilter = SupplierStatusFilter.all;
  SupplierSortOption _sort = SupplierSortOption.nameAsc;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Supplier>> suppliersAsync =
        ref.watch(suppliersProvider);
    final AsyncValue<SupplierCounts> countsAsync =
        ref.watch(supplierCountsProvider);
    final AsyncValue<Map<String, SupplierBalance>> balancesAsync =
        ref.watch(supplierBalancesProvider);

    // A failed balance query used to fall through to an empty map, which the
    // screen printed as 0.00 — a confident, wrong number. Say it failed.
    if (balancesAsync.hasError) {
      return AppShell(
        appBar: AppBar(title: const Text('الموردون')),
        body: AppErrorView(
          title: 'تعذّر تحميل أرصدة الموردين',
          message: supplierErrorMessage(balancesAsync.error!),
          retryLabel: 'إعادة المحاولة',
          onRetry: () {
            ref.invalidate(supplierBalancesProvider);
            ref.invalidate(suppliersProvider);
            ref.invalidate(supplierCountsProvider);
          },
        ),
      );
    }

    final Map<String, SupplierBalance> balances =
        balancesAsync.valueOrNull ?? const <String, SupplierBalance>{};

    final bool desktop = isDeskLayout(context);

    return AppShell(
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      backgroundColor: desktop ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: AppBar(title: const Text('الموردون')),
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.add,
          label: 'إضافة مورد',
          onSelected: () => _openSupplierForm(context),
        ),
      ],
      body: PullToRefresh(
        onRefresh: () async {
          ref.invalidate(suppliersProvider);
          ref.invalidate(supplierCountsProvider);
          ref.invalidate(supplierBalancesProvider);
        },
        child: suppliersAsync.when(
        loading: () => const AppLoader(),
        error: (Object error, StackTrace _) => AppErrorView(
          title: 'تعذّر تحميل الموردين',
          message: supplierErrorMessage(error),
          retryLabel: 'إعادة المحاولة',
          onRetry: () {
            ref.invalidate(suppliersProvider);
            ref.invalidate(supplierCountsProvider);
            ref.invalidate(supplierBalancesProvider);
          },
        ),
        data: (List<Supplier> suppliers) {
          final List<Supplier> visible = _filterAndSort(suppliers, balances);

          // الديسكتوب: نفس الفلاتر والترتيب، بس جدول كثيف ولوحة تفاصيل.
          if (desktop) {
            return SuppliersDesktopView(
              suppliers: visible,
              allCount: suppliers.length,
              balances: balances,
              counts: countsAsync.valueOrNull ?? const SupplierCounts.zero(),
              searchController: _searchController,
              onSearchChanged: (String value) =>
                  setState(() => _searchQuery = value),
              statusFilter: _statusFilter,
              onStatusChanged: (SupplierStatusFilter value) =>
                  setState(() => _statusFilter = value),
              sort: _sort,
              onSortChanged: (SupplierSortOption value) =>
                  setState(() => _sort = value),
              onRefresh: () async {
                ref.invalidate(suppliersProvider);
                ref.invalidate(supplierCountsProvider);
                ref.invalidate(supplierBalancesProvider);
              },
              onAdd: () => _openSupplierForm(context),
              onEdit: (Supplier supplier) =>
                  _openSupplierForm(context, existing: supplier),
              onViewStatement: (Supplier supplier) =>
                  _viewStatement(context, supplier),
              onRecordPayment: (Supplier supplier) =>
                  _recordPayment(context, supplier),
              onToggleActive: (Supplier supplier) =>
                  _toggleActive(context, supplier),
              onDelete: (Supplier supplier) =>
                  _confirmDelete(context, supplier),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // ---- KPI ----
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s8, bottom: AppSpacing.s12),
                child: _KpiRow(
                  counts: countsAsync.valueOrNull ??
                      const SupplierCounts.zero(),
                  isLoading: countsAsync.isLoading,
                  selected: _statusFilter,
                  onSelect: (SupplierStatusFilter f) =>
                      setState(() => _statusFilter = f),
                ),
              ),

              // ---- بحث + زرار فلتر واحد ----
              AppSearchField(
                controller: _searchController,
                hint: 'ابحث بالاسم أو الكود أو الهاتف',
                onChanged: (String v) => setState(() => _searchQuery = v),
                onClear: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
                filter: AppFilterButton(
                  count: (_statusFilter == SupplierStatusFilter.all ? 0 : 1) +
                      (_sort == SupplierSortOption.nameAsc ? 0 : 1),
                  onPressed: () => _openFilterSheet(context),
                ),
              ),

              // صف الفلتر: الإجراء الأساسي فوق القايمة، مفيش زرار في الهيدر.
              // كان مدفون جوّه قائمة ⋮ وضاع. والقايمة الفاضية بتشيله:
              // الحالة الفاضية عندها زرارها.
              if (suppliers.isNotEmpty)
                Row(
                  children: <Widget>[
                    const Spacer(),
                    FilledButton.icon(
                      onPressed: () => _openSupplierForm(context),
                      icon: const Icon(Icons.add, size: AppSpacing.s18),
                      label: const Text('إضافة مورد'),
                    ),
                  ],
                ),

              const SizedBox(height: AppSpacing.s8),

              // ---- List ----
              Expanded(
                child: suppliers.isEmpty
                    ? AppEmptyView(
                        icon: Icons.local_shipping_outlined,
                        title: 'لا يوجد موردون',
                        message:
                            'ابدأ بإضافة أول مورد للشركة (مَن تشتري منه).',
                        action: AppButton(
                          label: 'إضافة مورد',
                          icon: Icons.add,
                          onPressed: () => _openSupplierForm(context),
                        ),
                      )
                    : visible.isEmpty
                        ? AppEmptyView(
                            icon: Icons.search_off_outlined,
                            title: 'لا نتائج',
                            message:
                                'لم يُطابق أي مورد الفلاتر أو كلمة البحث.',
                            action: AppButton(
                              label: 'مسح الفلاتر',
                              icon: Icons.filter_alt_off_outlined,
                              variant: AppButtonVariant.secondary,
                              onPressed: _clearAllFilters,
                            ),
                          )
                        : ListView.separated(physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.only(bottom: AppSpacing.s24),
                            itemCount: visible.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: AppSpacing.s8),
                            itemBuilder:
                                (BuildContext context, int index) {
                              final Supplier supplier = visible[index];
                              return SupplierListCard(
                                supplier: supplier,
                                balance: balances[supplier.id] ??
                                    SupplierBalance.zero(
                                      supplierId: supplier.id,
                                    ),
                                onViewStatement: () =>
                                    _viewStatement(context, supplier),
                                onRecordPayment: () =>
                                    _recordPayment(context, supplier),
                                onEdit: () => _openSupplierForm(
                                  context,
                                  existing: supplier,
                                ),
                                onToggleActive: () =>
                                    _toggleActive(context, supplier),
                                onDelete: () =>
                                    _confirmDelete(context, supplier),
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

  // ---------------------------------------------------------------------------
  // Filtering + sorting
  // ---------------------------------------------------------------------------

  List<Supplier> _filterAndSort(
    List<Supplier> suppliers,
    Map<String, SupplierBalance> balances,
  ) {
    final String q = _searchQuery.trim().toLowerCase();

    Iterable<Supplier> result = suppliers;

    // Status
    switch (_statusFilter) {
      case SupplierStatusFilter.all:
        break;
      case SupplierStatusFilter.active:
        result = result.where((s) => s.isActive);
      case SupplierStatusFilter.inactive:
        result = result.where((s) => !s.isActive);
    }

    // Search
    if (q.isNotEmpty) {
      result = result.where((Supplier s) {
        final String name = s.name.toLowerCase();
        final String code = (s.code ?? '').toLowerCase();
        final String phone = (s.phone ?? '').toLowerCase();
        return name.contains(q) || code.contains(q) || phone.contains(q);
      });
    }

    final List<Supplier> list = result.toList(growable: false);

    switch (_sort) {
      case SupplierSortOption.nameAsc:
        list.sort((a, b) => a.name.compareTo(b.name));
      case SupplierSortOption.nameDesc:
        list.sort((a, b) => b.name.compareTo(a.name));
      case SupplierSortOption.newest:
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case SupplierSortOption.oldest:
        list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      case SupplierSortOption.balanceDesc:
        list.sort((a, b) {
          final double ba = balances[a.id]?.balance ?? 0;
          final double bb = balances[b.id]?.balance ?? 0;
          return bb.compareTo(ba);
        });
      case SupplierSortOption.balanceAsc:
        list.sort((a, b) {
          final double ba = balances[a.id]?.balance ?? 0;
          final double bb = balances[b.id]?.balance ?? 0;
          return ba.compareTo(bb);
        });
    }

    return list;
  }

  void _clearAllFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _statusFilter = SupplierStatusFilter.all;
      _sort = SupplierSortOption.nameAsc;
    });
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<void> _viewStatement(
    BuildContext context,
    Supplier supplier,
  ) async {
    // كشف الحساب راوت حقيقي: المسار بيتغيّر والتحديث بيفضل على نفس المورد.
    context.goNamed(
      AppRouter.supplierStatementName,
      pathParameters: <String, String>{'id': supplier.id},
    );
  }

  Future<void> _recordPayment(
    BuildContext context,
    Supplier supplier,
  ) async {
    final bool? saved = await showSupplierPaymentDialog(
      context: context,
      supplierId: supplier.id,
      supplierName: supplier.name,
    );
    if (saved == true && context.mounted) {
      ref.invalidate(supplierBalancesProvider);
    }
  }

  Future<void> _openSupplierForm(
    BuildContext context, {
    Supplier? existing,
  }) async {
    final bool? saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => SupplierFormDialog(
        existing: existing,
      ),
    );

    if (!context.mounted || saved != true) {
      return;
    }

    ref.invalidate(supplierCountsProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          existing == null ? 'تم إضافة المورد' : 'تم تحديث المورد',
        ),
      ),
    );
  }

  Future<void> _toggleActive(
    BuildContext context,
    Supplier supplier,
  ) async {
    try {
      await ref.read(suppliersProvider.notifier).updateSupplier(
            supplierId: supplier.id,
            isActive: !supplier.isActive,
          );
      if (!context.mounted) return;
      ref.invalidate(supplierCountsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            supplier.isActive ? 'تم تعطيل المورد' : 'تم تفعيل المورد',
          ),
        ),
      );
    } on SupplierException catch (error) {
      if (!context.mounted) return;
      showSupplierError(context, error);
    }
  }

  Future<void> _openFilterSheet(BuildContext context) async {
    final Map<String, String>? picked = await showFilterSheet(
      context: context,
      sections: <FilterSection>[
        FilterSection(
          key: 'status',
          title: 'الحالة',
          value: _statusFilter.name,
          options: <(String, String)>[
            for (final SupplierStatusFilter f in SupplierStatusFilter.values)
              (f.name, _statusLabel(f)),
          ],
        ),
        FilterSection(
          key: 'sort',
          title: 'الترتيب',
          value: _sort.name,
          options: <(String, String)>[
            for (final SupplierSortOption o in SupplierSortOption.values)
              (o.name, _sortLabel(o)),
          ],
        ),
      ],
    );
    if (picked == null) return;
    setState(() {
      final List<SupplierStatusFilter> statuses = SupplierStatusFilter.values
          .where((SupplierStatusFilter f) => f.name == picked['status'])
          .toList(growable: false);
      if (statuses.isNotEmpty) _statusFilter = statuses.first;
      final List<SupplierSortOption> sorts = SupplierSortOption.values
          .where((SupplierSortOption o) => o.name == picked['sort'])
          .toList(growable: false);
      if (sorts.isNotEmpty) _sort = sorts.first;
    });
  }

  static String _statusLabel(SupplierStatusFilter f) {
    switch (f) {
      case SupplierStatusFilter.all:
        return 'الكل';
      case SupplierStatusFilter.active:
        return 'نشط';
      case SupplierStatusFilter.inactive:
        return 'معطّل';
    }
  }

  static String _sortLabel(SupplierSortOption option) {
    switch (option) {
      case SupplierSortOption.nameAsc:
        return 'الاسم (أ-ي)';
      case SupplierSortOption.nameDesc:
        return 'الاسم (ي-أ)';
      case SupplierSortOption.newest:
        return 'الأحدث';
      case SupplierSortOption.oldest:
        return 'الأقدم';
      case SupplierSortOption.balanceDesc:
        return 'الأعلى رصيدًا';
      case SupplierSortOption.balanceAsc:
        return 'الأقل رصيدًا';
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    Supplier supplier,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('حذف المورد'),
        content: Text(
          'هل تريد حذف "${supplier.name}"؟ لا يمكن التراجع عن هذا الإجراء.',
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

    if (confirmed != true || !context.mounted) return;

    try {
      await ref.read(suppliersProvider.notifier).deleteSupplier(supplier.id);
      if (!context.mounted) return;
      ref.invalidate(supplierCountsProvider);
      ref.invalidate(supplierBalancesProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حذف المورد')),
      );
    } on SupplierException catch (error) {
      if (!context.mounted) return;
      showSupplierError(context, error);
    }
  }
}

// ============================================================================
// KPI row
// ============================================================================

class _KpiRow extends StatelessWidget {
  const _KpiRow({
    required this.counts,
    required this.isLoading,
    required this.selected,
    required this.onSelect,
  });

  final SupplierCounts counts;
  final bool isLoading;
  final SupplierStatusFilter selected;
  final ValueChanged<SupplierStatusFilter> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _KpiCard(
            icon: Icons.local_shipping_outlined,
            label: 'الإجمالي',
            value: isLoading
                ? '…'
                : AppFormatters.integer(counts.total),
            color: AppColors.info,
            isSelected: selected == SupplierStatusFilter.all,
            onTap: () => onSelect(SupplierStatusFilter.all),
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
            isSelected: selected == SupplierStatusFilter.active,
            onTap: () => onSelect(SupplierStatusFilter.active),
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
            isSelected: selected == SupplierStatusFilter.inactive,
            onTap: () => onSelect(SupplierStatusFilter.inactive),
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
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final bool isSelected;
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
              color: isSelected ? color : scheme.outlineVariant,
              width: isSelected ? 1.8 : 1,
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
                  color: isSelected ? color : scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

