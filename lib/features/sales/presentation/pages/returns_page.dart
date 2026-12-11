// lib/features/sales/presentation/pages/returns_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/invalidation/data_invalidation.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../../../shared/layouts/app_shell.dart';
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
import '../dialogs/return_print_dialog.dart';
import '../dialogs/sales_filter_sheet.dart';
import '../providers/sales_providers.dart';
import 'sale_return_form_page.dart'; // ⬅️ المدخل الجديد
import '../../../../core/utils/formatters.dart';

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

    return AppShell(
      appBar: AppBar(
        title: const Text('المرتجعات'),
        actions: <Widget>[
          // ✅ المدخل الجديد: زر إنشاء مرتجع
          IconButton(
            tooltip: 'مرتجع جديد',
            icon: const Icon(Icons.add),
            onPressed: _openNewReturn,
          ),
        ],
      ),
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

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 8),
                  child: _ReturnsKpiRow(returns: allReturns),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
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
                      const SizedBox(width: 8),
                      _FilterButton(
                        activeCount: _filter.activeCount,
                        onPressed: _openFilterSheet,
                      ),
                    ],
                  ),
                ),
                if (_filter.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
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
                          : Builder(
                              builder: (BuildContext listContext) {
                                // Desktop shows the same returns as a table, one
                                // row each, instead of a card stretched across
                                // the whole window. Mobile and tablet keep the
                                // card.
                                final bool asTable =
                                    listContext.isDesktopOrWider;
                                return ListView.separated(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.only(bottom: 24),
                                  itemCount: filtered.length + (asTable ? 1 : 0),
                                  separatorBuilder: (_, __) =>
                                      SizedBox(height: asTable ? 1 : 8),
                                  itemBuilder:
                                      (BuildContext context, int index) {
                                    if (asTable && index == 0) {
                                      return const _ReturnsTableHeader();
                                    }
                                    final int row = asTable ? index - 1 : index;
                                    final SaleReturn r = filtered[row];
                                    final String? saleId = r.saleId;
                                    final String saleInvoiceLabel =
                                        saleId != null
                                            ? 'فاتورة: ${invoiceBySaleId[saleId] ?? '—'}'
                                            : 'مرتجع مستقل';
                                    final String customerName =
                                        _resolveCustomerName(
                                      customerNames,
                                      r.customerId,
                                    );
                                    if (asTable) {
                                      return _ReturnTableRow(
                                        saleReturn: r,
                                        customerName: customerName,
                                        saleInvoiceLabel: saleInvoiceLabel,
                                        onTap: () => _openDetail(context, r),
                                        onPrint: () =>
                                            _printReturn(context, r),
                                      );
                                    }
                                    return _ReturnCard(
                                      saleReturn: r,
                                      customerName: customerName,
                                      saleInvoiceLabel: saleInvoiceLabel,
                                      onTap: () => _openDetail(context, r),
                                      onPrint: () => _printReturn(context, r),
                                    );
                                  },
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
        refundMethodLabel: _refundMethodLabel(saleReturn.refundMethod),
        saleInvoiceNumber: saleInvoice,
        customerName: customerName,
        footer: ref.read(receiptFooterProvider),
      );

      if (!context.mounted) return;
      await showReturnPrintDialog(context: context, receipt: receipt);
    } on Object {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('تعذّر تجهيز المرتجع للطباعة.'),
          ),
        );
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
      action: AppButton(
        label: 'إنشاء مرتجع جديد',
        icon: Icons.add,
        onPressed: onCreateNew,
      ),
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
    final DateTime now = DateTime.now();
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
      symbol: '${AppFormatters.currencySymbol} ',
      decimalDigits: 2,
    );

    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _KpiCard(
                icon: Icons.assignment_return_outlined,
                iconColor: const Color(0xFF0288D1),
                label: 'قيمة المرتجعات (الشهر)',
                value: money.format(monthTotal),
                subtitle: '$monthCount مرتجع',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiCard(
                icon: Icons.edit_note_outlined,
                iconColor: const Color(0xFFE65100),
                label: 'مسودات',
                value: '$draftCount',
                subtitle: 'بحاجة لتأكيد',
                emphasize: draftCount > 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: _KpiCard(
                icon: Icons.check_circle_outline,
                iconColor: const Color(0xFF0F7B6C),
                label: 'مؤكدة (الشهر)',
                value: '$monthCount',
                subtitle: 'مرتجع',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiCard(
                icon: Icons.cancel_outlined,
                iconColor: const Color(0xFFC62828),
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                const SizedBox(width: 8),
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
            const SizedBox(height: 8),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: emphasize ? iconColor : scheme.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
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

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.activeCount, required this.onPressed});

  final int activeCount;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isActive = activeCount > 0;

    return Material(
      color: isActive ? scheme.primary : scheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isActive ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.tune,
                size: 20,
                color: isActive ? scheme.onPrimary : scheme.onSurface,
              ),
              if (isActive) ...<Widget>[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.onPrimary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$activeCount',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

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
            if (i < chips.length - 1) const SizedBox(width: 6),
          ],
          const SizedBox(width: 6),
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

/// Column header for the desktop returns table. Order matches
/// [_ReturnTableRow]: الحالة | رقم المرتجع | الفاتورة | العميل | المبلغ | طريقة الاسترداد.
class _ReturnsTableHeader extends StatelessWidget {
  const _ReturnsTableHeader();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextStyle? style = theme.textTheme.labelMedium?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    );

    Widget cell(String text, int flex, {bool end = false}) => Expanded(
          flex: flex,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              text,
              style: style,
              textAlign: end ? TextAlign.end : TextAlign.start,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: SizedBox(
        height: 40,
        child: Row(
          children: <Widget>[
            cell('الحالة', 2),
            cell('رقم المرتجع', 3),
            cell('الفاتورة', 3),
            cell('العميل', 3),
            cell('المبلغ', 2, end: true),
            cell('طريقة الاسترداد', 2),
            const SizedBox(width: 56),
          ],
        ),
      ),
    );
  }
}

/// One return as a table row, 52px tall.
class _ReturnTableRow extends StatelessWidget {
  const _ReturnTableRow({
    required this.saleReturn,
    required this.customerName,
    required this.saleInvoiceLabel,
    required this.onTap,
    required this.onPrint,
  });

  final SaleReturn saleReturn;
  final String customerName;
  final String saleInvoiceLabel;
  final VoidCallback onTap;
  final VoidCallback onPrint;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final NumberFormat money = NumberFormat.currency(
      locale: 'en_US',
      symbol: '${AppFormatters.currencySymbol} ',
      decimalDigits: 2,
    );
    final (Color badgeBg, Color badgeFg) =
        _returnStatusColors(scheme, saleReturn.status);
    final String number = saleReturn.returnNumber ?? '';

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Row(
            children: <Widget>[
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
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
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    number.isNotEmpty ? number : 'بدون رقم',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    saleInvoiceLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    customerName,
                    style: theme.textTheme.bodyMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    money.format(saleReturn.total),
                    textAlign: TextAlign.end,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    _refundMethodLabel(saleReturn.refundMethod),
                    style: theme.textTheme.bodySmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              SizedBox(
                width: 56,
                child: IconButton(
                  tooltip: 'طباعة',
                  visualDensity: VisualDensity.compact,
                  onPressed: onPrint,
                  icon: const Icon(Icons.print_outlined, size: 20),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReturnCard extends StatelessWidget {
  const _ReturnCard({
    required this.saleReturn,
    required this.customerName,
    required this.saleInvoiceLabel,
    required this.onTap,
    required this.onPrint,
  });

  final SaleReturn saleReturn;
  final String customerName;
  final String saleInvoiceLabel;
  final VoidCallback onTap;
  final VoidCallback onPrint;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    // ✅ English numerals, Arabic currency symbol preserved
    final NumberFormat money = NumberFormat.currency(
      locale: 'en_US',
      symbol: '${AppFormatters.currencySymbol} ',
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              CircleAvatar(
                backgroundColor: badgeBg,
                foregroundColor: badgeFg,
                child: const Icon(Icons.assignment_return_outlined),
              ),
              const SizedBox(width: 12),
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
                              horizontal: 10,
                              vertical: 2,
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
                    const SizedBox(height: 4),
                    Text(
                      customerName,
                      style: theme.textTheme.bodyMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      saleInvoiceLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        Text(
                          date.format(saleReturn.returnDate.toLocal()),
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          money.format(saleReturn.total),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 8),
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
      symbol: '${AppFormatters.currencySymbol} ',
      decimalDigits: 2,
    );
    final NumberFormat qty = NumberFormat.decimalPattern('en_US');
    final AsyncValue<List<SaleReturnItem>> itemsAsync =
        ref.watch(returnItemsProvider(saleReturn.id));
    final List<Product> products =
        ref.watch(productsProvider).value ?? const <Product>[];
    final List<Unit> units = ref.watch(unitsProvider).value ?? const <Unit>[];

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
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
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
                          const SizedBox(width: 8),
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
                      const SizedBox(height: 12),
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
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 12),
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
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: scheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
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
                                                const SizedBox(height: 2),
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
                                          const SizedBox(width: 8),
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
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 12),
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
                const SizedBox(height: 12),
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('المرتجع المستقل لا يحتاج تأكيدًا.')),
      );
      return;
    }
    try {
      await ref.read(returnsProvider.notifier).confirmReturn(
            returnId: saleReturn.id,
            saleId: saleId,
          );
      // Confirming writes stock movements and touches the customer's balance.
      DataInvalidation.afterSale(ref);
      if (!context.mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تأكيد المرتجع.')),
      );
    } on Object {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر تأكيد المرتجع.')),
      );
    }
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
