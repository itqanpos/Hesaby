// lib/features/sales/presentation/pages/returns_page.dart

import '../../../../core/time/app_clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/invalidation/data_invalidation.dart';
import '../../../../core/utils/logger.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../domain/entities/return_receipt.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/sale_return.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../dialogs/return_print_dialog.dart';
import '../dialogs/sales_filter_sheet.dart';
import '../providers/sales_providers.dart';
import '../widgets/return_failure_text.dart';
import 'sale_return_form_page.dart'; // ⬅️ المدخل الجديد
import '../seller_names.dart';
import 'returns_desktop_view.dart';
import '../../../../core/utils/formatters.dart';
import '../widgets/cancelled_by_row.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/app_search_field.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../widgets/return_support.dart';
import '../../../../shared/utils/server_error_message.dart';
import '../../../../core/utils/post_commit.dart';

/// Returns list page.
class ReturnsPage extends ConsumerStatefulWidget {
  const ReturnsPage({super.key});

  @override
  ConsumerState<ReturnsPage> createState() => _ReturnsPageState();
}

class _ReturnsPageState extends ConsumerState<ReturnsPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  SalesFilter _filter = const SalesFilter();

  /// المرتجع المفتوح في لوحة التفاصيل على الديسكتوب.
  String? _selectedReturnId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _filter.isNotEmpty || _searchQuery.trim().isNotEmpty;

  Future<void> _openFilterSheet() async {
    final SalesFilter? result = await showSalesFilterSheet(
      context: context,
      current: _filter,
    );
    if (result == null || !mounted) return;
    setState(() => _filter = result);
  }

  void _clearAllFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _filter = const SalesFilter();
    });
  }

  // ⬇️ المدخل الجديد: فتح شاشة المرتجع المستقل
  Future<void> _openNewReturn() async {
    final bool? created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const SaleReturnFormPage(),
      ),
    );
    if (created == true && mounted) {
      // تحديث القائمة + أرصدة العملاء (قد تتأثر بالاسترداد كرصيد)
      ref.invalidate(returnsProvider);
      ref.invalidate(customersProvider);
    }
  }

  bool _matches(
    SaleReturn r,
    Map<String, String> customerNames,
    Map<String, String> invoiceBySaleId,
  ) {
    if (_filter.status != null && r.status != _filter.status) {
      return false;
    }

    final DateTime localDate = r.returnDate.toLocal();
    final DateTime? from = _filter.fromDate;
    final DateTime? to = _filter.toDate;
    if (from != null && localDate.isBefore(from)) {
      return false;
    }
    if (to != null && localDate.isAfter(to)) {
      return false;
    }

    final String trimmed = _searchQuery.trim().toLowerCase();
    if (trimmed.isEmpty) {
      return true;
    }

    final String rn = (r.returnNumber ?? '').toLowerCase();
    if (rn.contains(trimmed)) {
      return true;
    }

    // ✅ safe lookup — saleId قد يكون null
    final String? saleId = r.saleId;
    final String saleInv =
        saleId != null ? (invoiceBySaleId[saleId] ?? '').toLowerCase() : '';
    if (saleInv.contains(trimmed)) {
      return true;
    }

    final String? customerId = r.customerId;
    if (customerId != null) {
      final String name = (customerNames[customerId] ?? '').toLowerCase();
      if (name.contains(trimmed)) {
        return true;
      }
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<SaleReturn>> returnsAsync =
        ref.watch(returnsProvider);
    final AsyncValue<List<Customer>> customersAsync =
        ref.watch(customersProvider);
    final AsyncValue<List<Sale>> salesAsync = ref.watch(salesProvider);

    final bool anyLoading = returnsAsync.isLoading ||
        customersAsync.isLoading ||
        salesAsync.isLoading;
    final Object? firstError =
        returnsAsync.error ?? customersAsync.error ?? salesAsync.error;

    final bool isDesktopLayout =
        ResponsiveHelper.deviceTypeOfContext(context) == DeviceType.desktop ||
        ResponsiveHelper.deviceTypeOfContext(context) == DeviceType.wideDesktop;
    // على الديسكتوب الجدول بيمتد على العرض كله.
    return AppShell(
      constrainContentWidth: !isDesktopLayout,
      appBar: AppBar(
        title: const Text('المرتجعات'),
      ),
      pageActions: const <PageAction>[],
      body: PullToRefresh(
        onRefresh: () async {
          ref.invalidate(returnsProvider);
          ref.invalidate(customersProvider);
          ref.invalidate(salesProvider);
        },
        child: Builder(
          builder: (BuildContext context) {
            if (anyLoading) {
              return const AppLoader();
            }

            if (firstError != null) {
              return AppErrorView(
                title: 'تعذّر تحميل المرتجعات',
                message: _errorMessage(firstError),
                retryLabel: 'إعادة المحاولة',
                onRetry: () {
                  ref.invalidate(returnsProvider);
                  ref.invalidate(customersProvider);
                  ref.invalidate(salesProvider);
                },
              );
            }

            final List<SaleReturn> allReturns =
                returnsAsync.value ?? const <SaleReturn>[];
            final List<Customer> customers =
                customersAsync.value ?? const <Customer>[];
            final List<Sale> sales = salesAsync.value ?? const <Sale>[];

            final Map<String, String> customerNames = <String, String>{
              for (final Customer c in customers) c.id: c.name,
            };
            final Map<String, String> invoiceBySaleId = <String, String>{
              for (final Sale s in sales)
                if (s.invoiceNumber != null) s.id: s.invoiceNumber!,
            };

            final List<SaleReturn> filtered = allReturns
                .where((SaleReturn r) =>
                    _matches(r, customerNames, invoiceBySaleId))
                .toList(growable: false);

            // الديسكتوب: نفس الفلاتر والبحث، بجدول كثيف ولوحة تفاصيل جنبه.
            if (ResponsiveHelper.deviceTypeOfContext(context) ==
                    DeviceType.desktop ||
                ResponsiveHelper.deviceTypeOfContext(context) ==
                    DeviceType.wideDesktop) {
              return ReturnsDesktopView(
                returns: filtered,
                allReturns: allReturns,
                customerNames: customerNames,
                invoiceBySaleId: invoiceBySaleId,
                filter: _filter,
                searchController: _searchController,
                onSearchChanged: (String value) =>
                    setState(() => _searchQuery = value),
                onFilterChanged: (SalesFilter value) =>
                    setState(() => _filter = value),
                onOpenFilterSheet: _openFilterSheet,
                onClearAllFilters: _clearAllFilters,
                onRefresh: () async {
                  ref.invalidate(returnsProvider);
                  ref.invalidate(customersProvider);
                  ref.invalidate(salesProvider);
                },
                onNewReturn: _openNewReturn,
                onPrint: (SaleReturn r) => _printReturn(context, r),
                onCancel: (SaleReturn r) => _confirmCancel(context, r),
                onDeleteDraft: (SaleReturn r) =>
                    _confirmDeleteDraft(context, r),
                selectedReturnId: _selectedReturnId,
                onSelect: (String id) =>
                    setState(() => _selectedReturnId = id),
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.s8, bottom: AppSpacing.s8),
                  child: _ReturnsKpiRow(returns: allReturns),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: AppTextField(
                          controller: _searchController,
                          hint: 'ابحث برقم المرتجع أو الفاتورة أو العميل',
                          prefixIcon: Icons.search,
                          suffixIcon: _searchQuery.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'مسح البحث',
                                  icon: const Icon(Icons.close),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                ),
                          onChanged: (String v) =>
                              setState(() => _searchQuery = v),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s8),
                      AppFilterButton(
                        count: _filter.activeCount,
                        onPressed: _openFilterSheet,
                      ),
                    ],
                  ),
                ),
                // الإجراء الأساسي في صف لوحده فوق القايمة مباشرة — مش في
                // الهيدر ومش جوّه صف البحث/الفلتر. ظاهر حتى لما القايمة فاضية.
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.icon(
                    onPressed: _openNewReturn,
                    icon: const Icon(Icons.add, size: AppSpacing.s18),
                    label: const Text('مرتجع جديد'),
                  ),
                ),
                if (_filter.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                    child: _ActiveChips(
                      filter: _filter,
                      onClearAll: _clearAllFilters,
                    ),
                  ),
                Expanded(
                  child: allReturns.isEmpty
                      ? _EmptyReturns(onCreateNew: _openNewReturn)
                      : filtered.isEmpty
                          ? AppEmptyView(
                              icon: Icons.search_off_outlined,
                              title: 'لا نتائج',
                              message: 'لم يُطابق أي مرتجع الفلاتر المحددة.',
                              action: _hasActiveFilters
                                  ? AppButton(
                                      label: 'مسح الفلاتر',
                                      icon: Icons.filter_alt_off_outlined,
                                      variant: AppButtonVariant.secondary,
                                      onPressed: _clearAllFilters,
                                    )
                                  : null,
                            )
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.only(bottom: AppSpacing.s24),
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: AppSpacing.s8),
                              itemBuilder: (BuildContext context, int index) {
                                final SaleReturn r = filtered[index];
                                final String? saleId = r.saleId;
                                final String saleInvoiceLabel = saleId != null
                                    ? 'فاتورة: ${invoiceBySaleId[saleId] ?? '—'}'
                                    : 'مرتجع مستقل';
                                return _ReturnCard(
                                  saleReturn: r,
                                  customerName: _resolveCustomerName(
                                    customerNames,
                                    r.customerId,
                                  ),
                                  saleInvoiceLabel: saleInvoiceLabel,
                                  onTap: () => _openDetail(context, r),
                                  onPrint: () => _printReturn(context, r),
                                  onDelete: r.isDraft
                                      ? () => _confirmDeleteDraft(context, r)
                                      : null,
                                  onCancel: r.isConfirmed
                                      ? () => _confirmCancel(context, r)
                                      : null,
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

  Future<void> _openDetail(BuildContext context, SaleReturn r) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) => _ReturnDetailSheet(saleReturn: r),
    );
  }

  /// حذف مسودة مرتجع نهائيًا. المؤكد بيتلغي (وبيرجّع الكميات) مش بيتحذف.
  /// الغاء مرتجع مؤكد من قايمة المرتجعات - نفس مسار شاشة الفاتورة.
  Future<void> _confirmCancel(
    BuildContext context,
    SaleReturn saleReturn,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(L10n.current.cancelReturn),
        content: Text(
          L10n.current.theReturnWillBeCancelledAndTheQuantitiesPutBackI2,
        ),
        actions: <Widget>[
          AppButton(
            label: L10n.current.back2,
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            label: L10n.current.cancelReturn,
            variant: AppButtonVariant.danger,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      await ref.read(returnsProvider.notifier).cancelReturn(
            returnId: saleReturn.id,
            saleId: saleReturn.saleId,
          );
    } on ReturnException catch (error) {
      if (!context.mounted) return;
      showAppMessage(context, returnFailureMessage(error.type), kind: AppMessageKind.error);
      return;
    }
    // الإلغاء اتسجل: رسالة النجاح بره الـtry، مش جزء من العملية.
    if (!context.mounted) return;
    showAppMessage(context, L10n.current.returnCancelled);
  }

  Future<void> _confirmDeleteDraft(
    BuildContext context,
    SaleReturn saleReturn,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('حذف المسودة'),
        content: const Text(
          'المسودة هتتحذف نهائيًا ومش هتظهر في القائمة تاني. '
          'المرتجع المؤكد بيتلغي بدل ما يتحذف.',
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
      await ref
          .read(returnsProvider.notifier)
          .deleteDraftReturn(saleReturn.id);
    } on ReturnException catch (error) {
      if (!context.mounted) return;
      showAppError(context, _failureMessage(error.type));
      return;
    }
    // المسودة اتحذفت: الرسالة بره الـtry.
    if (!context.mounted) return;
    showAppMessage(context, 'المسودة اتحذفت');
  }

  Future<void> _printReturn(
    BuildContext context,
    SaleReturn saleReturn,
  ) async {
    try {
      final List<SaleReturnItem> items =
          await ref.read(returnsRepositoryProvider).listReturnItems(
                saleReturn.id,
              );

      final List<Product> products =
          ref.read(productsProvider).value ?? const <Product>[];
      final List<Unit> units = ref.read(unitsProvider).value ?? const <Unit>[];
      final List<Customer> customers =
          ref.read(customersProvider).value ?? const <Customer>[];
      final List<Sale> sales = ref.read(salesProvider).value ?? const <Sale>[];

      final Map<String, String> productNames = <String, String>{
        for (final Product p in products) p.id: p.name,
      };
      final Map<String, String> unitNames = <String, String>{
        for (final Unit u in units) u.id: u.name,
      };

      String? customerName;
      if (saleReturn.customerId != null) {
        for (final Customer c in customers) {
          if (c.id == saleReturn.customerId) {
            customerName = c.name;
            break;
          }
        }
      }

      String? saleInvoice;
      final String? saleId = saleReturn.saleId;
      if (saleId != null) {
        for (final Sale s in sales) {
          if (s.id == saleId) {
            saleInvoice = s.invoiceNumber;
            break;
          }
        }
      }

      final CompanyContextState contextState = ref.read(companyContextProvider);

      final ReturnReceipt receipt = ReturnReceipt(
        returnId: saleReturn.id,
        returnNumber: saleReturn.returnNumber,
        dateTime: saleReturn.returnDate,
        companyName: contextState.currentCompany?.name ?? '—',
        branchName: contextState.currentBranch?.name ?? '—',
        lines: <ReturnReceiptLine>[
          for (final SaleReturnItem it in items)
            ReturnReceiptLine(
              productName: productNames[it.productId] ?? 'منتج محذوف',
              unitName: unitNames[it.unitId] ?? 'وحدة',
              quantity: it.quantity,
              unitPrice: it.unitPrice,
              lineTotal: it.lineTotal,
            ),
        ],
        total: saleReturn.total,
        netAmount: saleReturn.subtotal - saleReturn.discount,
        taxAmount: saleReturn.taxAmount,
        cashRefundAmount: saleReturn.cashRefundAmount,
        creditAmount: saleReturn.creditAmount,
        refundMethodLabel: _refundMethodLabel(saleReturn.refundMethod),
        saleInvoiceNumber: saleInvoice,
        customerName: customerName,
        footer: ref.read(receiptFooterProvider),
      );

      if (!context.mounted) return;
      await showReturnPrintDialog(context: context, receipt: receipt);
    } on Object {
      if (!context.mounted) return;
      showAppError(context, 'تعذّر تجهيز المرتجع للطباعة.');
    }
  }

  static String _resolveCustomerName(
    Map<String, String> customerNames,
    String? customerId,
  ) {
    if (customerId == null) {
      return 'بدون عميل';
    }
    return customerNames[customerId] ?? 'عميل محذوف';
  }
}

// ============================================================================
// Empty state with prominent create button
// ============================================================================

class _EmptyReturns extends StatelessWidget {
  const _EmptyReturns({required this.onCreateNew});

  final VoidCallback onCreateNew;

  @override
  Widget build(BuildContext context) {
    return AppEmptyView(
      icon: Icons.assignment_return_outlined,
      title: 'لا توجد مرتجعات',
      message: 'لم يتم تسجيل أي مرتجع حتى الآن.',
      // الزرار فوق القايمة في كل الحالات — مفيش نسخة تانية هنا.
    );
  }
}

// ============================================================================
// KPI row — English numbers
// ============================================================================

class _ReturnsKpiRow extends StatelessWidget {
  const _ReturnsKpiRow({required this.returns});

  final List<SaleReturn> returns;

  @override
  Widget build(BuildContext context) {
    final DateTime now = AppClock.now();
    double monthTotal = 0;
    int monthCount = 0;
    int draftCount = 0;
    int cancelledThisMonth = 0;

    for (final SaleReturn r in returns) {
      final DateTime d = r.returnDate.toLocal();
      final bool sameMonth = d.year == now.year && d.month == now.month;
      if (r.isConfirmed && sameMonth) {
        monthTotal += r.total;
        monthCount++;
      }
      if (r.isDraft) {
        draftCount++;
      }
      if (r.isCancelled && sameMonth) {
        cancelledThisMonth++;
      }
    }

    // ✅ English numerals, Arabic currency symbol preserved
    final NumberFormat money = NumberFormat.currency(
      locale: 'en_US',
      symbol: AppFormatters.amountPrefix,
      decimalDigits: 2,
    );

    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _KpiCard(
                icon: Icons.assignment_return_outlined,
                iconColor: AppColors.info,
                label: 'قيمة المرتجعات (الشهر)',
                value: money.format(monthTotal),
                subtitle: '$monthCount مرتجع',
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: _KpiCard(
                icon: Icons.edit_note_outlined,
                iconColor: AppColors.warning,
                label: 'مسودات',
                value: '$draftCount',
                subtitle: 'بحاجة لتأكيد',
                emphasize: draftCount > 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s8),
        Row(
          children: <Widget>[
            Expanded(
              child: _KpiCard(
                icon: Icons.check_circle_outline,
                iconColor: AppColors.accent,
                label: 'مؤكدة (الشهر)',
                value: '$monthCount',
                subtitle: 'مرتجع',
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: _KpiCard(
                icon: Icons.cancel_outlined,
                iconColor: AppColors.danger,
                label: 'ملغاة (الشهر)',
                value: '$cancelledThisMonth',
                subtitle: 'مرتجع',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.subtitle,
    this.emphasize = false,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String subtitle;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: emphasize
              ? iconColor.withValues(alpha: 0.5)
              : scheme.outlineVariant,
          width: emphasize ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 15, color: iconColor),
                ),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: emphasize ? iconColor : scheme.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AppSpacing.s2),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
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
// Filter button (unchanged)
// ============================================================================


// ============================================================================
// Active chips — English date numerals
// ============================================================================

class _ActiveChips extends StatelessWidget {
  const _ActiveChips({
    required this.filter,
    required this.onClearAll,
  });

  final SalesFilter filter;
  final VoidCallback onClearAll;

  @override
  Widget build(BuildContext context) {
    final List<Widget> chips = <Widget>[];

    if (filter.dateFilter != SalesDateFilter.all) {
      chips.add(Chip(
        label: Text(_dateLabel()),
        visualDensity: VisualDensity.compact,
      ));
    }
    if (filter.status != null) {
      chips.add(Chip(
        label: Text(_statusLabel(filter.status!)),
        visualDensity: VisualDensity.compact,
      ));
    }

    if (chips.isEmpty) {
      return const SizedBox.shrink();
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          for (int i = 0; i < chips.length; i++) ...<Widget>[
            chips[i],
            if (i < chips.length - 1) const SizedBox(width: AppSpacing.s6),
          ],
          const SizedBox(width: AppSpacing.s6),
          ActionChip(
            avatar: const Icon(Icons.filter_alt_off_outlined, size: 16),
            label: const Text('مسح'),
            onPressed: onClearAll,
          ),
        ],
      ),
    );
  }

  String _dateLabel() {
    switch (filter.dateFilter) {
      case SalesDateFilter.all:
        return 'الكل';
      case SalesDateFilter.today:
        return 'اليوم';
      case SalesDateFilter.thisWeek:
        return 'هذا الأسبوع';
      case SalesDateFilter.thisMonth:
        return 'هذا الشهر';
      case SalesDateFilter.thisYear:
        return 'هذا العام';
      case SalesDateFilter.custom:
        if (filter.customRange != null) {
          // ✅ English numerals for the date range
          final DateFormat fmt = DateFormat('yy/MM/dd', 'en');
          return '${fmt.format(filter.customRange!.start)} → '
              '${fmt.format(filter.customRange!.end)}';
        }
        return 'نطاق مخصص';
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case ReturnStatus.draft:
        return 'مسودة';
      case ReturnStatus.confirmed:
        return 'مؤكد';
      case ReturnStatus.cancelled:
        return 'ملغى';
      default:
        return status;
    }
  }
}

// ============================================================================
// Return card — English numbers & date
// ============================================================================

class _ReturnCard extends StatelessWidget {
  const _ReturnCard({
    required this.saleReturn,
    required this.customerName,
    required this.saleInvoiceLabel,
    required this.onTap,
    required this.onPrint,
    this.onDelete,
    this.onCancel,
  });

  final SaleReturn saleReturn;
  final String customerName;
  final String saleInvoiceLabel;
  final VoidCallback onTap;
  final VoidCallback onPrint;
  final VoidCallback? onDelete;

  /// الغاء مرتجع مؤكد. null على المرتجع الملغي أو المسودة.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    // ✅ English numerals, Arabic currency symbol preserved
    final NumberFormat money = NumberFormat.currency(
      locale: 'en_US',
      symbol: AppFormatters.amountPrefix,
      decimalDigits: 2,
    );
    // ✅ English date format (e.g., 11/14/2026)
    final DateFormat date = DateFormat.yMd('en_US');

    final (Color badgeBg, Color badgeFg) =
        _returnStatusColors(scheme, saleReturn.status);

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16, vertical: AppSpacing.s12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              CircleAvatar(
                backgroundColor: badgeBg,
                foregroundColor: badgeFg,
                child: const Icon(Icons.assignment_return_outlined),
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
                            saleReturn.returnNumber ?? 'بدون رقم',
                            style: theme.textTheme.titleMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.s10,
                              vertical: AppSpacing.s2,
                            ),
                            child: Text(
                              _returnStatusLabel(saleReturn.status),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: badgeFg,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s4),
                    Text(
                      customerName,
                      style: theme.textTheme.bodyMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppSpacing.s2),
                    Text(
                      saleInvoiceLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppSpacing.s4),
                    // Wrap مش Row: مع اجراء زيادة في الصف المساحة ضاقت
                    // والسطر كان بيفيض 10px على 390.
                    Wrap(
                      spacing: AppSpacing.s8,
                      runSpacing: AppSpacing.s2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          date.format(saleReturn.returnDate.toLocal()),
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          money.format(saleReturn.total),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '· ${_refundMethodLabel(saleReturn.refundMethod)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'طباعة',
                icon: const Icon(Icons.print_outlined),
                color: scheme.primary,
                onPressed: onPrint,
              ),
              // اجراءات ثانوية في قائمة: الالغاء والحذف مش لازم ياخدوا
              // ايقونة في الصف - الصف ضاق على 390 لما زادوا.
              if (onCancel != null || onDelete != null)
                PopupMenuButton<String>(
                  tooltip: 'المزيد',
                  icon: Icon(Icons.more_vert, color: scheme.onSurfaceVariant),
                  onSelected: (String value) {
                    if (value == 'cancel') onCancel?.call();
                    if (value == 'delete') onDelete?.call();
                  },
                  itemBuilder: (BuildContext _) => <PopupMenuEntry<String>>[
                    if (onCancel != null)
                      PopupMenuItem<String>(
                        value: 'cancel',
                        child: Text(L10n.current.cancelReturn),
                      ),
                    if (onDelete != null)
                      const PopupMenuItem<String>(
                        value: 'delete',
                        child: Text('حذف المسودة'),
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

// ============================================================================
// Return detail sheet — English numbers
// ============================================================================

class _ReturnDetailSheet extends ConsumerWidget {
  const _ReturnDetailSheet({required this.saleReturn});

  final SaleReturn saleReturn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    // ✅ English numerals
    final NumberFormat money = NumberFormat.currency(
      locale: 'en_US',
      symbol: AppFormatters.amountPrefix,
      decimalDigits: 2,
    );
    final NumberFormat qty = NumberFormat.decimalPattern('en_US');
    final AsyncValue<List<SaleReturnItem>> itemsAsync =
        ref.watch(returnItemsProvider(saleReturn.id));
    final List<Product> products =
        ref.watch(productsProvider).value ?? const <Product>[];
    final List<Unit> units = ref.watch(unitsProvider).value ?? const <Unit>[];
    final Map<String, String> sellerNames = ref.watch(saleSellerNamesProvider);
    final String? currentUserId = ref.watch(
      authProvider.select((AuthState state) => state.session?.userId),
    );

    final Map<String, String> productNames = <String, String>{
      for (final Product p in products) p.id: p.name,
    };
    final Map<String, String> unitNames = <String, String>{
      for (final Unit u in units) u.id: u.name,
    };

    return SafeArea(
      top: false,
      // A sheet taller than the screen used to be clipped: the totals and the
      // buttons fell off the bottom and nothing scrolled. Cap the height and
      // scroll the details, keeping the action pinned under them.
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s4, AppSpacing.s16, AppSpacing.s16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Icon(
                            Icons.assignment_return_outlined,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: AppSpacing.s8),
                          Expanded(
                            child: Text(
                              saleReturn.returnNumber ?? 'تفاصيل المرتجع',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.s12),
                      Row(
                        children: <Widget>[
                          Text(
                            _returnStatusLabel(saleReturn.status),
                            style: theme.textTheme.bodyMedium,
                          ),
                          const Spacer(),
                          Text(
                            _refundMethodLabel(saleReturn.refundMethod),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      if (saleReturn.isCancelled &&
                          saleReturn.cancelledBy != null) ...<Widget>[
                        const SizedBox(height: AppSpacing.s6),
                        CancelledByRow(
                          label: saleSellerLabel(
                            createdBy: saleReturn.cancelledBy,
                            names: sellerNames,
                            currentUserId: currentUserId,
                          ),
                          at: saleReturn.cancelledAt,
                        ),
                      ],
                      const SizedBox(height: AppSpacing.s12),
                      const Divider(height: 1),
                      const SizedBox(height: AppSpacing.s12),
                      itemsAsync.when(
                        loading: () => const SizedBox(
                          height: 100,
                          child: AppLoader(),
                        ),
                        error: (Object error, StackTrace _) => Text(
                          'تعذّر تحميل بنود المرتجع.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.error,
                          ),
                        ),
                        data: (List<SaleReturnItem> items) {
                          if (items.isEmpty) {
                            return Text(
                              'لا توجد بنود.',
                              style: theme.textTheme.bodySmall,
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              for (final SaleReturnItem it in items)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: AppSpacing.s6),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: scheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.s12,
                                        vertical: AppSpacing.s8,
                                      ),
                                      child: Row(
                                        children: <Widget>[
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: <Widget>[
                                                Text(
                                                  productNames[it.productId] ??
                                                      'منتج محذوف',
                                                  style: theme
                                                      .textTheme.bodyMedium,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                const SizedBox(height: AppSpacing.s2),
                                                Text(
                                                  '${qty.format(it.quantity)} '
                                                  '${unitNames[it.unitId] ?? 'وحدة'} × '
                                                  '${money.format(it.unitPrice)}',
                                                  style: theme
                                                      .textTheme.bodySmall
                                                      ?.copyWith(
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.s8),
                                          Text(
                                            money.format(it.lineTotal),
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                              color: scheme.primary,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: AppSpacing.s12),
                      const Divider(height: 1),
                      const SizedBox(height: AppSpacing.s12),
                      Row(
                        children: <Widget>[
                          Text(
                            'إجمالي المرتجع',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            money.format(saleReturn.total),
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              // A draft had no way to be confirmed after the creation sheet was
              // closed; this is that way.
              if (saleReturn.status == ReturnStatus.draft) ...<Widget>[
                const SizedBox(height: AppSpacing.s12),
                AppButton(
                  label: 'تأكيد المرتجع',
                  icon: Icons.check_circle_outline,
                  expanded: true,
                  size: AppButtonSize.large,
                  onPressed: () => _confirm(context, ref),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirm(BuildContext context, WidgetRef ref) async {
    final String? saleId = saleReturn.saleId;
    if (saleId == null) {
      showAppMessage(context, 'المرتجع المستقل لا يحتاج تأكيدًا.');
      return;
    }
    try {
      await ref.read(returnsProvider.notifier).confirmReturn(
            returnId: saleReturn.id,
            saleId: saleId,
          );
    } on Object catch (error, stackTrace) {
      // مسار فلوس: السبب لازم يتسجل ويتقال، مش يتشال بنص عام.
      AppLogger.error(
        'confirmReturn failed: ${serverDetail(error) ?? error}',
        error,
        stackTrace,
      );
      if (!context.mounted) return;
      showAppError(context, returnFailureText(error));
      return;
    }

    // المرتجع اتأكد في القاعدة (حركات مخزون + رصيد العميل + الخزنة). أي حاجة
    // بعد كده بتتسجل في اللوج وبس: تحديث الشاشة مش جزء من العملية، والقفل
    // بياخد الـmessenger قبله عشان الرسالة تظهر بعد ما الصفحة تقفل.
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    PostCommit.runSync(
      'تحديث شاشة المرتجعات بعد التأكيد',
      () => DataInvalidation.afterSale(ref),
    );
    if (!context.mounted) {
      showAppMessageWith(messenger, scheme, 'تم تأكيد المرتجع.');
      return;
    }
    Navigator.of(context).pop();
    showAppMessageWith(messenger, scheme, 'تم تأكيد المرتجع.');
  }
}

// ============================================================================
// Localization helpers
// ============================================================================

String _returnStatusLabel(String status) {
  switch (status) {
    case ReturnStatus.draft:
      return 'مسودة';
    case ReturnStatus.confirmed:
      return 'مؤكد';
    case ReturnStatus.cancelled:
      return 'ملغى';
    default:
      return 'غير معروف';
  }
}

(Color background, Color foreground) _returnStatusColors(
  ColorScheme scheme,
  String status,
) {
  switch (status) {
    case ReturnStatus.draft:
      return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
    case ReturnStatus.confirmed:
      return (scheme.primaryContainer, scheme.onPrimaryContainer);
    case ReturnStatus.cancelled:
      return (scheme.errorContainer, scheme.onErrorContainer);
    default:
      return (scheme.surfaceContainerHighest, scheme.onSurfaceVariant);
  }
}

String _refundMethodLabel(String method) {
  switch (method) {
    case RefundMethod.cash:
      return 'نقدي';
    case RefundMethod.card:
      return 'بطاقة';
    case RefundMethod.creditNote:
      return 'رصيد';
    case RefundMethod.none:
      return 'بدون استرداد';
    default:
      return method;
  }
}

String _errorMessage(Object error) {
  // رسالة السيرفر الحقيقية الأول (حد الباقة، قيود البيانات…)
  final String? server = serverMessageOf(error);
  if (server != null) return server;
  if (error is ReturnException) {
    return _failureMessage(error.type);
  }
  return 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.';
}

String _failureMessage(ReturnFailureType type) {
  switch (type) {
    case ReturnFailureType.network:
      return 'تعذّر الاتصال بالخادم.';
    case ReturnFailureType.unauthorized:
      return 'انتهت صلاحية الجلسة.';
    case ReturnFailureType.notFound:
      return 'المرتجع غير موجود.';
    case ReturnFailureType.saleNotConfirmed:
      return 'الفاتورة الأصلية غير مؤكدة.';
    case ReturnFailureType.emptyReturn:
      return 'المرتجع بدون بنود.';
    case ReturnFailureType.excessiveQuantity:
      return 'الكمية تتجاوز المتاح.';
    case ReturnFailureType.standaloneReturnRequiresCustomer:
      return 'اختر عميلًا للمرتجع المستقل.';
    case ReturnFailureType.refundExceedsCollected:
      return 'قيمة المرتجع أكبر من المدفوع على الفاتورة، ومفيش عميل يتقيّد على رصيده.';
    case ReturnFailureType.creditNoteRequiresCustomer:
      return 'استرداد الرصيد يتطلب عميلًا.';
    case ReturnFailureType.invalidStatusTransition:
      return 'لا يمكن التعديل في الحالة الحالية.';
    case ReturnFailureType.immutableConfirmedReturn:
      return 'المرتجع المؤكد غير قابل للتعديل.';
    case ReturnFailureType.referenceNotFound:
      return 'أحد المراجع غير موجود.';
    case ReturnFailureType.shiftRequired:
      return 'لا يمكن تسجيل حركة كاش بدون وردية مفتوحة. افتح وردية وكمّل.';
    case ReturnFailureType.shiftPreviousDayOpen:
      return 'فيه وردية مفتوحة من يوم سابق. اقفلها الأول (المعدود والفرق).';
    case ReturnFailureType.invalidResponse:
      return 'تعذّر قراءة البيانات.';
    case ReturnFailureType.unknown:
      return 'تعذّر إتمام العملية.';
  }
}
