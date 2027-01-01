// lib/features/purchases/presentation/pages/purchases_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/logger.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../companies/presentation/widgets/branch_required_view.dart';
import '../../domain/purchase_status_labels.dart';
import '../../../suppliers/domain/entities/supplier.dart';
import '../../../suppliers/presentation/providers/supplier_providers.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../providers/purchase_providers.dart';
import 'purchase_scan_flow.dart';
import 'purchases_desktop_layout.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/row_actions.dart';
import '../../../../shared/widgets/app_search_field.dart';
import '../../../../shared/widgets/simple_filter_sheet.dart';
import '../purchase_cancel_message.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/utils/server_error_message.dart';

/// Purchases list page.
///
/// Layout (top → bottom):
/// 1. KPI row (drafts / confirmed / cancelled / value this month).
/// 2. Search by invoice number or supplier name.
/// 3. Status filter chips + Sort dropdown.
/// 4. Rich purchase card with status badge, supplier, date and total.
///
/// All filtering and sorting are local; the underlying list is capped by
/// the repository (`defaultLimit` = 100) and covers the vast majority of
/// SME usage without pagination.
class PurchasesPage extends ConsumerStatefulWidget {
  const PurchasesPage({super.key});

  @override
  ConsumerState<PurchasesPage> createState() => _PurchasesPageState();
}

class _PurchasesPageState extends ConsumerState<PurchasesPage> {
  final TextEditingController _searchController = TextEditingController();

  String _searchQuery = '';
  String? _statusFilter;
  _SortOption _sort = _SortOption.dateDesc;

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
    final CompanyContextState contextState =
        ref.watch(companyContextProvider);
    final String? branchId = contextState.currentBranch?.id;

    final AsyncValue<List<Purchase>> purchasesAsync =
        ref.watch(purchasesProvider);
    final AsyncValue<List<Supplier>> suppliersAsync =
        ref.watch(suppliersProvider);
    // المدفوع والمرتجعات لكل فاتورة — نفس التعريف اللي شاشة الموردين بتستخدمه.
    final AsyncValue<PurchaseMoneyMaps> moneyMapsAsync =
        ref.watch(purchaseMoneyMapsProvider);

    final bool anyLoading =
        purchasesAsync.isLoading || suppliersAsync.isLoading;
    final Object? firstError = purchasesAsync.error ?? suppliersAsync.error;

    final bool desktop = isDeskLayout(context);

    return AppShell(
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      backgroundColor: desktop ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: AppBar(
        title: const Text('فواتير الشراء'),
      ),
      body: desktop
          ? _buildDesktopBody(
              context,
              purchasesAsync: purchasesAsync,
              suppliersAsync: suppliersAsync,
              branchId: branchId,
              moneyMaps: moneyMapsAsync.value ?? PurchaseMoneyMaps.empty,
            )
          : Builder(
        builder: (BuildContext context) {
          if (anyLoading) {
            return const AppLoader();
          }

          if (firstError != null) {
            return AppErrorView(
              title: 'تعذّر تحميل فواتير الشراء',
              message: _errorMessage(firstError),
              retryLabel: 'إعادة المحاولة',
              onRetry: () {
                ref.invalidate(purchasesProvider);
                ref.invalidate(suppliersProvider);
              },
            );
          }

          if (branchId == null) {
            return const BranchRequiredView(
              message:
                  'فواتير الشراء بتتسجل لكل فرع لوحده — اختار الفرع اللي تشتغل عليه.',
            );
          }

          final List<Purchase> allPurchases =
              purchasesAsync.value ?? const <Purchase>[];
          final List<Supplier> suppliers =
              suppliersAsync.value ?? const <Supplier>[];

          final Map<String, String> supplierNames = <String, String>{
            for (final Supplier supplier in suppliers)
              supplier.id: supplier.name,
          };

          final List<Purchase> visible = _applyFiltersAndSort(
            allPurchases,
            supplierNames,
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // ---- KPI ----
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s8, bottom: AppSpacing.s12),
                child: _KpiRow(purchases: allPurchases),
              ),

              // ---- بحث + زرار فلتر واحد ----
              AppSearchField(
                controller: _searchController,
                hint: 'ابحث برقم الفاتورة أو اسم المورد',
                onChanged: (String value) {
                  setState(() => _searchQuery = value);
                },
                onClear: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
                filter: AppFilterButton(
                  count: (_statusFilter == null ? 0 : 1) +
                      (_sort == _SortOption.dateDesc ? 0 : 1),
                  onPressed: () => _openFilterSheet(context),
                ),
              ),

              // صف الفلتر: الإجراء الأساسي فوق القايمة، مفيش زرار في الهيدر.
              // كان مدفون جوّه قائمة ⋮ وضاع. والقايمة الفاضية بتشيله:
              // الحالة الفاضية عندها زرارها.
              if (allPurchases.isNotEmpty)
                Row(
                  children: <Widget>[
                    FilledButton.icon(
                      onPressed: () =>
                          context.goNamed(AppRouter.purchaseNewName),
                      icon: const Icon(Icons.add, size: AppSpacing.s18),
                      label: const Text('إضافة فاتورة'),
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    // تصوير فاتورة المورد: قراءة آلية → مسودة → فورم الشراء.
                    OutlinedButton.icon(
                      onPressed: () => startPurchaseScanFlow(context, ref),
                      icon: const Icon(
                        Icons.document_scanner_outlined,
                        size: AppSpacing.s18,
                      ),
                      label: const Text('صوّر فاتورة'),
                    ),
                  ],
                ),

              const SizedBox(height: AppSpacing.s8),

              // ---- List ----
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(purchasesProvider);
                    ref.invalidate(suppliersProvider);
                    try {
                      await Future.wait(<Future<void>>[
                        ref.read(purchasesProvider.future),
                        ref.read(suppliersProvider.future),
                      ]);
                    } on Object catch (error, stackTrace) {
                      AppLogger.error('Purchases refresh failed', error, stackTrace);
                      // Errors are handled by the providers / UI
                    }
                  },
                  child: allPurchases.isEmpty
                      ? LayoutBuilder(
                          builder: (BuildContext context, BoxConstraints constraints) {
                            return SingleChildScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                                child: AppEmptyView(
                                  icon: Icons.receipt_long_outlined,
                                  title: 'لا توجد فواتير شراء',
                                  message: 'ابدأ بتسجيل أول فاتورة شراء من أحد الموردين.',
                                  // أول فاتورة: نفس المسارين اللي في الصف فوق.
                                  action: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      AppButton(
                                        label: 'إضافة فاتورة',
                                        icon: Icons.add,
                                        onPressed: () => context
                                            .goNamed(AppRouter.purchaseNewName),
                                      ),
                                      const SizedBox(height: AppSpacing.s8),
                                      TextButton.icon(
                                        onPressed: () => startPurchaseScanFlow(
                                            context, ref),
                                        icon: const Icon(
                                          Icons.document_scanner_outlined,
                                          size: AppSpacing.s18,
                                        ),
                                        label: const Text('صوّر فاتورة'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        )
                      : visible.isEmpty
                          ? LayoutBuilder(
                              builder: (BuildContext context, BoxConstraints constraints) {
                                return SingleChildScrollView(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                                    child: AppEmptyView(
                                      icon: Icons.search_off_outlined,
                                      title: 'لا نتائج',
                                      message: 'لم تُطابق أي فاتورة معايير البحث أو الفلترة.',
                                      action: AppButton(
                                        label: 'مسح الفلاتر',
                                        icon: Icons.filter_alt_off_outlined,
                                        variant: AppButtonVariant.secondary,
                                        onPressed: _clearAllFilters,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            )
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.only(bottom: AppSpacing.s24),
                              itemCount: visible.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: AppSpacing.s8),
                              itemBuilder: (BuildContext context, int index) {
                                final Purchase purchase = visible[index];
                                final String supplierName =
                                    supplierNames[purchase.supplierId] ??
                                        'مورد محذوف';
                                return _PurchaseCard(
                                  purchase: purchase,
                                  supplierName: supplierName,
                                  onTap: () => _openDetail(context, purchase),
                                  onReturn: purchase.isConfirmed
                                      ? () => _openReturn(context, purchase)
                                      : null,
                                  onEdit: purchase.canEdit
                                      ? () => _openEdit(context, purchase)
                                      : null,
                                  onConfirm: purchase.isDraft
                                      ? () => _confirmPurchase(
                                            context,
                                            purchase,
                                          )
                                      : null,
                                  onCancel: purchase.canTransition
                                      ? () => _confirmCancel(
                                            context,
                                            purchase,
                                          )
                                      : null,
                                  onDeleteDraft: purchase.isDraft
                                      ? () => _confirmDeleteDraft(
                                            context,
                                            purchase,
                                          )
                                      : null,
                                );
                              },
                            ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Filtering + sorting
  // ---------------------------------------------------------------------------

  List<Purchase> _applyFiltersAndSort(
    List<Purchase> purchases,
    Map<String, String> supplierNames,
  ) {
    final String trimmed = _searchQuery.trim().toLowerCase();

    Iterable<Purchase> result = purchases;

    // ---- Status filter ----
    if (_statusFilter != null) {
      result = result.where((p) => p.status == _statusFilter);
    }

    // ---- Search ----
    if (trimmed.isNotEmpty) {
      result = result.where((Purchase p) {
        final String invoice =
            (p.invoiceNumber ?? '').toLowerCase();
        if (invoice.contains(trimmed)) {
          return true;
        }
        final String supplier =
            (supplierNames[p.supplierId] ?? '').toLowerCase();
        return supplier.contains(trimmed);
      });
    }

    // ---- Sort ----
    final List<Purchase> list = result.toList(growable: false);
    switch (_sort) {
      case _SortOption.dateDesc:
        list.sort((a, b) => b.purchaseDate.compareTo(a.purchaseDate));
      case _SortOption.dateAsc:
        list.sort((a, b) => a.purchaseDate.compareTo(b.purchaseDate));
      case _SortOption.totalDesc:
        list.sort((a, b) => b.total.compareTo(a.total));
      case _SortOption.totalAsc:
        list.sort((a, b) => a.total.compareTo(b.total));
      case _SortOption.invoiceAsc:
        list.sort((a, b) => (a.invoiceNumber ?? '')
            .compareTo(b.invoiceNumber ?? ''));
      case _SortOption.invoiceDesc:
        list.sort((a, b) => (b.invoiceNumber ?? '')
            .compareTo(a.invoiceNumber ?? ''));
    }

    return list;
  }

  /// نسخة الديسكتوب: جدول الفواتير + لوحة تفاصيل بإجراءاتها.
  Widget _buildDesktopBody(
    BuildContext context, {
    required AsyncValue<List<Purchase>> purchasesAsync,
    required AsyncValue<List<Supplier>> suppliersAsync,
    required String? branchId,
    required PurchaseMoneyMaps moneyMaps,
  }) {
    if (purchasesAsync.isLoading || suppliersAsync.isLoading) {
      return const DeskLoading();
    }
    final Object? error = purchasesAsync.error ?? suppliersAsync.error;
    if (error != null) {
      return DeskErrorState(
        icon: Icons.cloud_off_outlined,
        title: 'تعذّر تحميل فواتير الشراء',
        message: _errorMessage(error),
        danger: true,
        action: DeskIconAction(
          icon: Icons.refresh,
          tooltip: 'إعادة المحاولة',
          label: 'إعادة المحاولة',
          onPressed: () {
            ref.invalidate(purchasesProvider);
            ref.invalidate(suppliersProvider);
          },
        ),
      );
    }
    if (branchId == null) {
      return const BranchRequiredView(
        desktop: true,
        message:
            'فواتير الشراء بتتسجل لكل فرع لوحده — اختار الفرع اللي تشتغل عليه.',
      );
    }

    final List<Supplier> suppliers =
        suppliersAsync.value ?? const <Supplier>[];

    return PurchasesDesktopLayout(
      branchName: ref.watch(companyContextProvider).currentBranch?.name ?? '—',
      purchases: purchasesAsync.value ?? const <Purchase>[],
      paidByPurchase: moneyMaps.paid,
      returnsByPurchase: moneyMaps.returns,
      supplierNames: <String, String>{
        for (final Supplier supplier in suppliers)
          supplier.id: supplier.name,
      },
      onRefresh: () async {
        ref.invalidate(purchasesProvider);
        ref.invalidate(suppliersProvider);
        ref.invalidate(purchaseMoneyMapsProvider);
        await ref.read(purchasesProvider.future);
      },
      onNew: () => context.goNamed(AppRouter.purchaseNewName),
      onScan: () => startPurchaseScanFlow(context, ref),
      onOpen: (Purchase purchase) => _openDetail(context, purchase),
      onEdit: (Purchase purchase) => _openEdit(context, purchase),
      onConfirm: (Purchase purchase) => _confirmPurchase(context, purchase),
      onCancel: (Purchase purchase) => _confirmCancel(context, purchase),
      onReturn: (Purchase purchase) => _openReturn(context, purchase),
    );
  }

  Future<void> _openFilterSheet(BuildContext context) async {
    final Map<String, String>? picked = await showFilterSheet(
      context: context,
      sections: <FilterSection>[
        FilterSection(
          key: 'status',
          title: 'الحالة',
          value: _statusFilter ?? '',
          options: <(String, String)>[
            ('', 'الكل'),
            ...purchaseStatusFilterOptions(includeAll: false),
          ],
        ),
        FilterSection(
          key: 'sort',
          title: 'الترتيب',
          value: _sort.name,
          options: <(String, String)>[
            for (final _SortOption option in _SortOption.values)
              (option.name, _sortLabel(option)),
          ],
        ),
      ],
    );
    if (picked == null) return;
    setState(() {
      final String status = picked['status'] ?? '';
      _statusFilter = status.isEmpty ? null : status;
      final List<_SortOption> matched = _SortOption.values
          .where((_SortOption o) => o.name == picked['sort'])
          .toList(growable: false);
      if (matched.isNotEmpty) _sort = matched.first;
    });
  }

  static String _sortLabel(_SortOption option) {
    switch (option) {
      case _SortOption.dateDesc:
        return 'الأحدث';
      case _SortOption.dateAsc:
        return 'الأقدم';
      case _SortOption.totalDesc:
        return 'الأعلى قيمة';
      case _SortOption.totalAsc:
        return 'الأقل قيمة';
      case _SortOption.invoiceAsc:
        return 'رقم الفاتورة ↑';
      case _SortOption.invoiceDesc:
        return 'رقم الفاتورة ↓';
    }
  }

  void _clearAllFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _statusFilter = null;
      _sort = _SortOption.dateDesc;
    });
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  void _openDetail(BuildContext context, Purchase purchase) {
    context.goNamed(
      AppRouter.purchaseDetailName,
      pathParameters: <String, String>{'id': purchase.id},
    );
  }

  void _openEdit(BuildContext context, Purchase purchase) {
    context.goNamed(
      AppRouter.purchaseEditName,
      pathParameters: <String, String>{'id': purchase.id},
    );
  }

  void _openReturn(BuildContext context, Purchase purchase) {
    context.goNamed(
      AppRouter.purchaseReturnName,
      pathParameters: <String, String>{'id': purchase.id},
    );
  }

  Future<void> _confirmPurchase(
    BuildContext context,
    Purchase purchase,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('تأكيد الفاتورة'),
        content: const Text(
          'سيتم تأكيد الفاتورة وإضافة الكميات إلى المخزون. '
          'لا يمكن التعديل بعد التأكيد.',
        ),
        actions: <Widget>[
          AppButton(
            label: 'إلغاء',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: 'تأكيد',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) {
      return;
    }

    try {
      await ref
          .read(purchasesProvider.notifier)
          .confirmPurchase(purchase.id);
    } on PurchaseException catch (error) {
      if (!context.mounted) return;
      _showError(context, error);
      return;
    }
    // الفاتورة اتأكدت: الرسالة بره الـtry.
    if (!context.mounted) return;
    showAppMessage(context, 'تم تأكيد الفاتورة');
  }

  /// حذف مسودة نهائيًا. المؤكدة مالهاش حذف (بتتلغي وكمياتها تترجع).
  Future<void> _confirmDeleteDraft(
    BuildContext context,
    Purchase purchase,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('حذف المسودة'),
        content: const Text(
          'المسودة هتتحذف نهائيًا ومش هتظهر في القائمة تاني. '
          'ده مش إلغاء فاتورة — مفيش كميات ولا حركات مخزون مرتبطة بيها.',
        ),
        actions: <Widget>[
          AppButton(
            label: 'رجوع',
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
      await ref.read(purchasesProvider.notifier).deleteDraft(purchase.id);
    } on PurchaseException catch (error) {
      if (!context.mounted) return;
      _showError(context, error);
      return;
    }
    // المسودة اتحذفت: الرسالة بره الـtry.
    if (!context.mounted) return;
    showAppMessage(context, 'المسودة اتحذفت');
  }

  Future<void> _confirmCancel(
    BuildContext context,
    Purchase purchase,
  ) async {
    final bool wasConfirmed = purchase.isConfirmed;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('إلغاء الفاتورة'),
        content: Text(purchaseCancelMessage(confirmed: wasConfirmed)),
        actions: <Widget>[
          AppButton(
            label: 'رجوع',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: 'إلغاء الفاتورة',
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
      await ref
          .read(purchasesProvider.notifier)
          .cancelPurchase(purchase.id);
    } on PurchaseException catch (error) {
      if (!context.mounted) return;
      _showError(context, error);
      return;
    }
    // الفاتورة اتلغت: الرسالة بره الـtry.
    if (!context.mounted) return;
    showAppMessage(context, 'تم إلغاء الفاتورة');
  }
}

// ============================================================================
// KPI row
// ============================================================================

class _KpiRow extends StatelessWidget {
  const _KpiRow({required this.purchases});

  final List<Purchase> purchases;

  @override
  Widget build(BuildContext context) {
    final DateTime now = DateTime.now();
    int draft = 0;
    int confirmed = 0;
    int cancelled = 0;
    int confirmedThisMonth = 0;
    double monthValue = 0;

    for (final Purchase p in purchases) {
      if (p.isDraft) draft++;
      if (p.isConfirmed) confirmed++;
      if (p.isCancelled) cancelled++;

      if (p.isConfirmed) {
        final DateTime d = p.purchaseDate.toLocal();
        if (d.year == now.year && d.month == now.month) {
          confirmedThisMonth++;
          monthValue += p.total;
        }
      }
    }

    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _KpiCard(
                icon: Icons.edit_note_outlined,
                label: 'مسودات',
                value: AppFormatters.integer(draft),
                color: AppColors.warning,
                emphasize: draft > 0,
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: _KpiCard(
                icon: Icons.check_circle_outline,
                label: 'مؤكدة',
                value: AppFormatters.integer(confirmed),
                color: AppColors.accent,
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: _KpiCard(
                icon: Icons.cancel_outlined,
                label: 'ملغاة',
                value: AppFormatters.integer(cancelled),
                color: AppColors.danger,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s8),
        _MonthValueCard(
          purchasesThisMonth: confirmedThisMonth,
          monthValue: monthValue,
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
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: emphasize
              ? color.withValues(alpha: 0.5)
              : scheme.outlineVariant,
          width: emphasize ? 1.5 : 1,
        ),
      ),
      child: Padding(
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
                color: emphasize ? color : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthValueCard extends StatelessWidget {
  const _MonthValueCard({
    required this.purchasesThisMonth,
    required this.monthValue,
  });

  final int purchasesThisMonth;
  final double monthValue;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[
            scheme.primary.withValues(alpha: 0.10),
            scheme.primary.withValues(alpha: 0.04),
          ],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14, vertical: AppSpacing.s10),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.shopping_bag_outlined,
              color: scheme.primary,
              size: 20,
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(
              child: Text(
                'مشتريات مؤكدة هذا الشهر',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  AppFormatters.money(monthValue),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: scheme.primary,
                  ),
                ),
                Text(
                  '${AppFormatters.integer(purchasesThisMonth)} فاتورة',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Filter bar (status chips + sort)
// ============================================================================

// ============================================================================
// Purchase card
// ============================================================================

class _PurchaseCard extends StatelessWidget {
  const _PurchaseCard({
    required this.purchase,
    required this.supplierName,
    required this.onTap,
    required this.onEdit,
    required this.onConfirm,
    required this.onCancel,
    this.onReturn,
    this.onDeleteDraft,
  });

  final Purchase purchase;
  final String supplierName;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;
  final VoidCallback? onReturn;
  final VoidCallback? onDeleteDraft;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final (Color badgeBg, Color badgeFg) = _statusColors(
      scheme,
      purchase.status,
    );
    final String statusLabel = _statusLabel(purchase.status);

    final String? invoice = purchase.invoiceNumber;
    final String headerTitle =
        (invoice != null && invoice.isNotEmpty)
            ? invoice
            : 'بدون رقم فاتورة';

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // ---- Status avatar ----
              CircleAvatar(
                radius: 20,
                backgroundColor: badgeBg,
                foregroundColor: badgeFg,
                child: const Icon(
                  Icons.receipt_long_outlined,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.s12),

              // ---- Content ----
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            headerTitle,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        _StatusBadge(
                          label: statusLabel,
                          background: badgeBg,
                          foreground: badgeFg,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s4),
                    Row(
                      children: <Widget>[
                        Icon(
                          Icons.local_shipping_outlined,
                          size: 14,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.s4),
                        Expanded(
                          child: Text(
                            supplierName,
                            style: theme.textTheme.bodyMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s4),
                    Row(
                      children: <Widget>[
                        Icon(
                          Icons.calendar_today_outlined,
                          size: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.s4),
                        Text(
                          AppFormatters.date(purchase.purchaseDate),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          AppFormatters.money(purchase.total),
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

              // ---- Menu ----
              _buildMenu(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMenu(BuildContext context) {
    final List<PageAction> actions = <PageAction>[
      if (onEdit != null)
        PageAction(
          icon: Icons.edit_outlined,
          label: 'تعديل',
          onSelected: () => onEdit!.call(),
        ),
      if (onConfirm != null)
        PageAction(
          icon: Icons.check_circle_outline,
          label: 'تأكيد',
          onSelected: () => onConfirm!.call(),
        ),
      if (onReturn != null)
        PageAction(
          icon: Icons.keyboard_return_outlined,
          label: 'مرتجع شراء',
          onSelected: () => onReturn!.call(),
        ),
      if (onCancel != null)
        PageAction(
          icon: Icons.cancel_outlined,
          label: 'إلغاء الفاتورة',
          isDestructive: true,
          onSelected: () => onCancel!.call(),
        ),
      if (onDeleteDraft != null)
        PageAction(
          icon: Icons.delete_outline,
          label: 'حذف المسودة',
          isDestructive: true,
          onSelected: () => onDeleteDraft!.call(),
        ),
    ];

    if (actions.isEmpty) {
      return const SizedBox(width: AppSpacing.s24);
    }

    return RowActionsButton(actions: actions);
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10, vertical: AppSpacing.s2),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Enums
// ============================================================================

enum _SortOption {
  dateDesc,
  dateAsc,
  totalDesc,
  totalAsc,
  invoiceAsc,
  invoiceDesc,
}

// ============================================================================
// Localization helpers
// ============================================================================

String _statusLabel(String status) {
  switch (status) {
    case PurchaseStatus.draft:
      return 'مسودة';
    case PurchaseStatus.confirmed:
      return 'مؤكدة';
    case PurchaseStatus.cancelled:
      return 'ملغاة';
    default:
      return 'غير معروفة';
  }
}

(Color background, Color foreground) _statusColors(
  ColorScheme scheme,
  String status,
) {
  switch (status) {
    case PurchaseStatus.draft:
      return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
    case PurchaseStatus.confirmed:
      return (scheme.primaryContainer, scheme.onPrimaryContainer);
    case PurchaseStatus.cancelled:
      return (scheme.errorContainer, scheme.onErrorContainer);
    default:
      return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
  }
}

void _showError(BuildContext context, PurchaseException error) {
  showAppError(context, _failureMessage(error.type));
}

String _errorMessage(Object error) {
  // رسالة السيرفر الحقيقية الأول (حد الباقة، قيود البيانات…)
  final String? server = serverMessageOf(error);
  if (server != null) return server;
  if (error is PurchaseException) {
    return _failureMessage(error.type);
  }
  return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
}

String _failureMessage(PurchaseFailureType type) => switch (type) {
      PurchaseFailureType.network =>
        'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.',
      PurchaseFailureType.unauthorized =>
        'انتهت صلاحية الجلسة أو لا تملك صلاحية. يرجى تسجيل الدخول مجددًا.',
      PurchaseFailureType.notFound =>
        'الفاتورة المطلوبة غير موجودة أو تم حذفها.',
      PurchaseFailureType.updateNotApplied =>
        'تعذّر تأكيد الفاتورة — لم يتغيّر أي صف في قاعدة البيانات. أعد المحاولة، ولو تكرر أبلغ الدعم.',
      PurchaseFailureType.invalidStatusTransition =>
        'لا يمكن إجراء هذه العملية على الفاتورة في حالتها الحالية.',
      PurchaseFailureType.emptyPurchase =>
        'لا يمكن تأكيد فاتورة بدون بنود. أضف منتجًا واحدًا على الأقل.',
      PurchaseFailureType.invoiceNumberConflict =>
        'يوجد فاتورة أخرى بنفس الرقم في هذه الشركة.',
      PurchaseFailureType.supplierNotFound =>
        'المورد المختار غير متاح. يرجى إعادة اختياره.',
      PurchaseFailureType.branchNotFound =>
        'الفرع المختار غير متاح. يرجى إعادة اختياره.',
      PurchaseFailureType.productNotFound =>
        'أحد المنتجات المختارة غير متاح. يرجى إعادة اختياره.',
      PurchaseFailureType.unitNotFound =>
        'إحدى الوحدات المختارة غير متاحة. يرجى إعادة اختيارها.',
      PurchaseFailureType.insufficientStock =>
        'لا يمكن عكس الفاتورة؛ بعض الكميات استُهلكت بالفعل.',
      PurchaseFailureType.shiftRequired =>
        'الدفع محتاج وردية مفتوحة. افتح وردية من شاشة الخزنة وأعد المحاولة — مفيش حاجة اتحفظت.',
      PurchaseFailureType.shiftPreviousDayOpen =>
        'فيه وردية مفتوحة من يوم سابق، والدفع لازم يتسجل على وردية النهاردة. '
            'اقفل الوردية القديمة بالمعدود والفرق وبعدين أعد المحاولة — مفيش حاجة اتحفظت.',
      PurchaseFailureType.paidAmountLocked =>
        'المبلغ المدفوع مقفول بعد تأكيد الفاتورة. سجّل دفعة مورد بدل ما تعدّل المبلغ.',
      PurchaseFailureType.paidAmountMismatch =>
        'الفاتورة عليها دفعة مورد مسجلة، والمبلغ المدفوع لازم يطابقها قبل التأكيد.',
      PurchaseFailureType.returnExceedsPurchased =>
        'الكمية المطلوب ترجيعها أكبر من المتبقي من الفاتورة بعد المرتجعات السابقة.',
      PurchaseFailureType.returnWithoutItems =>
        'حدّد كمية في بند واحد على الأقل قبل تسجيل المرتجع.',
      PurchaseFailureType.invalidRefundMethod =>
        'طريقة الاسترداد غير معروفة. اختر «خصم من مستحق المورد» أو استرداد نقدي/بطاقة.',
      PurchaseFailureType.noMainWarehouse =>
        'الفرع مالوش مخزن رئيسي، فمش ممكن ترجيع الكميات.',
      PurchaseFailureType.noCashAccount =>
        'مفيش حساب كاش أو بطاقة افتراضي للشركة، فمش ممكن تسجيل الاسترداد.',
      PurchaseFailureType.purchaseItemNotFound =>
        'بند الفاتورة المطلوب ترجيعه مش موجود. أعد تحميل الفاتورة وحاول تاني.',
      PurchaseFailureType.invalidResponse =>
        'تعذّر قراءة بيانات الفواتير. يرجى المحاولة لاحقًا.',
      PurchaseFailureType.unknown =>
        'تعذّر إتمام العملية. يرجى المحاولة مرة أخرى.',
    };
