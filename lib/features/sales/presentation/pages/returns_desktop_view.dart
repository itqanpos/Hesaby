// lib/features/sales/presentation/pages/returns_desktop_view.dart
//
// Desktop body of the returns screen: one filter bar, a KPI strip, a dense
// returns table and the selected return in a side panel. Mirrors the invoices
// screen so the two read as one product. The phone layout is untouched.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/invalidation/data_invalidation.dart';
import '../../../../core/utils/logger.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/widgets/desktop/desktop_bars.dart' show DesktopBarButton;
import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../products/presentation/providers/unit_providers.dart';
import '../../domain/entities/sale_return.dart';
import '../dialogs/sales_filter_sheet.dart';
import '../providers/sales_providers.dart';
import '../widgets/return_failure_text.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../core/utils/post_commit.dart';

class ReturnsDesktopView extends StatelessWidget {
  const ReturnsDesktopView({
    super.key,
    required this.returns,
    required this.allReturns,
    required this.customerNames,
    required this.invoiceBySaleId,
    required this.filter,
    required this.searchController,
    required this.onSearchChanged,
    required this.onFilterChanged,
    required this.onOpenFilterSheet,
    required this.onClearAllFilters,
    required this.onRefresh,
    required this.onNewReturn,
    required this.onPrint,
    required this.onCancel,
    required this.onDeleteDraft,
    required this.selectedReturnId,
    required this.onSelect,
  });

  final List<SaleReturn> returns;
  final List<SaleReturn> allReturns;
  final Map<String, String> customerNames;
  final Map<String, String> invoiceBySaleId;
  final SalesFilter filter;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<SalesFilter> onFilterChanged;
  final VoidCallback onOpenFilterSheet;
  final VoidCallback onClearAllFilters;
  final Future<void> Function() onRefresh;
  final VoidCallback onNewReturn;
  final void Function(SaleReturn saleReturn) onPrint;

  /// الغاء مرتجع مؤكد - نفس مسار شاشة الفاتورة.
  final void Function(SaleReturn saleReturn) onCancel;

  /// حذف مسودة مرتجع.
  final void Function(SaleReturn saleReturn) onDeleteDraft;
  final String? selectedReturnId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String? selected = selectedReturnId ??
        (returns.isNotEmpty ? returns.first.id : null);
    final SaleReturn? selectedReturn = selected == null
        ? null
        : returns.where((SaleReturn r) => r.id == selected).cast<SaleReturn?>().firstWhere(
              (SaleReturn? r) => r != null,
              orElse: () => null,
            );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: AppSpacing.s8),
        _FilterBar(
          filter: filter,
          searchController: searchController,
          onSearchChanged: onSearchChanged,
          onFilterChanged: onFilterChanged,
          onOpenFilterSheet: onOpenFilterSheet,
          onClearAllFilters: onClearAllFilters,
          onRefresh: onRefresh,
          onNewReturn: onNewReturn,
        ),
        const SizedBox(height: AppSpacing.s8),
        _KpiRow(returns: returns),
        const SizedBox(height: AppSpacing.s8),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: DesktopPanel(
                  title: 'المرتجعات',
                  subtitle: '${DeskFormat.count(returns.length)} مرتجع',
                  child: _ReturnsTable(
                    returns: returns,
                    customerNames: customerNames,
                    invoiceBySaleId: invoiceBySaleId,
                    selectedReturnId: selected,
                    onSelect: onSelect,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              SizedBox(
                width: 382,
                child: Container(
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(Desk.radius),
                    border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: selectedReturn == null
                      ? const DeskEmpty(
                          icon: Icons.assignment_return_outlined,
                          message: 'اختر مرتجعاً من القائمة لعرض تفاصيله',
                        )
                      : _ReturnPanel(
                          saleReturn: selectedReturn,
                          customerName: selectedReturn.customerId == null
                              ? 'بدون عميل'
                              : (customerNames[selectedReturn.customerId] ?? 'عميل محذوف'),
                          invoiceNumber: selectedReturn.saleId == null
                              ? null
                              : invoiceBySaleId[selectedReturn.saleId],
                          onPrint: () => onPrint(selectedReturn),
                          onCancel: () => onCancel(selectedReturn),
                          onDeleteDraft: () => onDeleteDraft(selectedReturn),
                        ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s6),
        DesktopShortcutBar(
          items: const <(String, String)>[
            ('F2', 'بحث'),
            ('F3', 'فلاتر'),
            ('F5', 'تحديث'),
            ('F7', 'طباعة'),
            ('Esc', 'رجوع'),
          ],
        ),
      ],
    );
  }
}

// ============================================================================
// Filter bar
// ============================================================================

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.filter,
    required this.searchController,
    required this.onSearchChanged,
    required this.onFilterChanged,
    required this.onOpenFilterSheet,
    required this.onClearAllFilters,
    required this.onRefresh,
    required this.onNewReturn,
  });

  final SalesFilter filter;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<SalesFilter> onFilterChanged;
  final VoidCallback onOpenFilterSheet;
  final VoidCallback onClearAllFilters;
  final Future<void> Function() onRefresh;
  final VoidCallback onNewReturn;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        DeskChip(
          label: 'اليوم',
          selected: filter.dateFilter == SalesDateFilter.today,
          onTap: () => onFilterChanged(SalesFilter(
            dateFilter: SalesDateFilter.today,
            status: filter.status,
            payment: filter.payment,
          )),
        ),
        const SizedBox(width: AppSpacing.s4),
        DeskChip(
          label: 'هذا الأسبوع',
          selected: filter.dateFilter == SalesDateFilter.thisWeek,
          onTap: () => onFilterChanged(SalesFilter(
            dateFilter: SalesDateFilter.thisWeek,
            status: filter.status,
            payment: filter.payment,
          )),
        ),
        const SizedBox(width: AppSpacing.s4),
        DeskChip(
          label: 'هذا الشهر',
          selected: filter.dateFilter == SalesDateFilter.thisMonth,
          onTap: () => onFilterChanged(SalesFilter(
            dateFilter: SalesDateFilter.thisMonth,
            status: filter.status,
            payment: filter.payment,
          )),
        ),
        const SizedBox(width: AppSpacing.s4),
        DeskChip(
          label: 'كل الفترات',
          selected: filter.dateFilter == SalesDateFilter.all,
          onTap: () => onFilterChanged(SalesFilter(status: filter.status, payment: filter.payment)),
        ),
        Container(
          width: 1,
          height: 18,
          margin: const EdgeInsets.symmetric(horizontal: AppSpacing.s10),
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
        DeskChip(
          label: 'الكل',
          selected: filter.status == null,
          onTap: () => onFilterChanged(SalesFilter(
            dateFilter: filter.dateFilter,
            customRange: filter.customRange,
            payment: filter.payment,
          )),
        ),
        const SizedBox(width: AppSpacing.s4),
        DeskChip(
          label: 'مؤكد',
          selected: filter.status == ReturnStatus.confirmed,
          onTap: () => onFilterChanged(SalesFilter(
            dateFilter: filter.dateFilter,
            customRange: filter.customRange,
            payment: filter.payment,
            status: ReturnStatus.confirmed,
          )),
        ),
        const SizedBox(width: AppSpacing.s4),
        DeskChip(
          label: 'مسودة',
          selected: filter.status == ReturnStatus.draft,
          onTap: () => onFilterChanged(SalesFilter(
            dateFilter: filter.dateFilter,
            customRange: filter.customRange,
            payment: filter.payment,
            status: ReturnStatus.draft,
          )),
        ),
        const SizedBox(width: AppSpacing.s4),
        DeskChip(
          label: 'ملغى',
          selected: filter.status == ReturnStatus.cancelled,
          onTap: () => onFilterChanged(SalesFilter(
            dateFilter: filter.dateFilter,
            customRange: filter.customRange,
            payment: filter.payment,
            status: ReturnStatus.cancelled,
          )),
        ),
        const Spacer(),
        SizedBox(
          width: 260,
          child: DesktopSearchBox(
            controller: searchController,
            hint: 'رقم المرتجع أو الفاتورة أو العميل',
            shortcut: 'F2',
            onChanged: onSearchChanged,
            onClear: () {
              searchController.clear();
              onSearchChanged('');
            },
          ),
        ),
        const SizedBox(width: AppSpacing.s6),
        DeskIconButton(icon: Icons.filter_alt_outlined, tooltip: 'كل الفلاتر', onPressed: onOpenFilterSheet),
        const SizedBox(width: AppSpacing.s6),
        DeskIconButton(icon: Icons.refresh, tooltip: 'تحديث', onPressed: () => onRefresh()),
        if (filter.isNotEmpty) ...<Widget>[
          const SizedBox(width: AppSpacing.s6),
          DeskIconButton(icon: Icons.filter_alt_off_outlined, tooltip: 'مسح الفلاتر', onPressed: onClearAllFilters),
        ],
        const SizedBox(width: AppSpacing.s8),
        SizedBox(
          height: 30,
          child: FilledButton.icon(
            onPressed: onNewReturn,
            icon: const Icon(Icons.add, size: 16),
            label: const Text('مرتجع جديد', style: TextStyle(fontSize: AppFontSize.f12)),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
              visualDensity: VisualDensity.compact,
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// KPI strip
// ============================================================================

class _KpiRow extends StatelessWidget {
  const _KpiRow({required this.returns});

  final List<SaleReturn> returns;

  @override
  Widget build(BuildContext context) {
    double total = 0;
    double cash = 0;
    double credit = 0;
    int drafts = 0;
    for (final SaleReturn r in returns) {
      if (r.status == ReturnStatus.cancelled) continue;
      total += r.total;
      cash += r.cashRefundAmount;
      credit += r.creditAmount;
      if (r.status == ReturnStatus.draft) drafts++;
    }

    return DesktopKpiStrip(
      items: <DeskKpi>[
        DeskKpi('مرتجعات معروضة', DeskFormat.count(returns.length), icon: Icons.assignment_return_outlined),
        DeskKpi('إجمالي قيمة المرتجعات', DeskFormat.money(total), color: DeskColors.invoice),
        DeskKpi('استرداد نقدي', DeskFormat.money(cash), color: DeskColors.warning),
        DeskKpi('استرداد رصيد', DeskFormat.money(credit), color: DeskColors.info),
        DeskKpi('مسودات', DeskFormat.count(drafts), color: drafts > 0 ? DeskColors.danger : null),
      ],
      trailing: <Widget>[
        Text(
          'الأرقام من القائمة المعروضة',
          style: deskText(size: Desk.smallFontSize, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

// ============================================================================
// Returns table
// ============================================================================

class _ReturnsTable extends StatelessWidget {
  const _ReturnsTable({
    required this.returns,
    required this.customerNames,
    required this.invoiceBySaleId,
    required this.selectedReturnId,
    required this.onSelect,
  });

  final List<SaleReturn> returns;
  final Map<String, String> customerNames;
  final Map<String, String> invoiceBySaleId;
  final String? selectedReturnId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const DesktopTableHeader(
          columns: <DesktopColumn>[
            DesktopColumn('رقم المرتجع', width: 106),
            DesktopColumn('الفاتورة', width: 104),
            DesktopColumn('العميل', flex: 3),
            DesktopColumn('التاريخ', width: 96),
            DesktopColumn('الاسترداد', width: 86),
            DesktopColumn('الإجمالي', width: 82, align: TextAlign.end),
            DesktopColumn('الحالة', width: 72),
          ],
        ),
        Expanded(
          child: returns.isEmpty
              ? const DeskEmpty(icon: Icons.assignment_return_outlined, message: 'لا توجد مرتجعات في الفترة المحددة')
              : ListView.builder(
                  itemExtent: Desk.rowHeight,
                  itemCount: returns.length,
                  itemBuilder: (BuildContext context, int index) {
                    final SaleReturn r = returns[index];
                    final String customer = r.customerId == null
                        ? 'بدون عميل'
                        : (customerNames[r.customerId] ?? 'عميل محذوف');
                    final String invoice = r.saleId == null
                        ? 'مرتجع مستقل'
                        : (invoiceBySaleId[r.saleId] ?? '—');
                    return DesktopTableRow(
                      selected: r.id == selectedReturnId,
                      onTap: () => onSelect(r.id),
                      cells: <Widget>[
                        DeskCell(
                          Text(
                            r.returnNumber ?? '—',
                            style: deskText(size: 11.5, weight: FontWeight.w700, tabular: true),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          width: 106,
                        ),
                        DeskCell(
                          Text(
                            invoice,
                            style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant, tabular: true),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          width: 104,
                        ),
                        DeskCell(
                          Text(customer, style: deskText(), maxLines: 1, overflow: TextOverflow.ellipsis),
                          flex: 3,
                        ),
                        DeskCell(
                          Text(
                            DateFormat('dd/MM HH:mm', 'en_US').format(r.createdAt.toLocal()),
                            style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant, tabular: true),
                            maxLines: 1,
                          ),
                          width: 96,
                        ),
                        DeskCell(
                          Text(
                            _refundMethodLabel(r.refundMethod),
                            style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant),
                          ),
                          width: 86,
                        ),
                        DeskCell(
                          Text(
                            DeskFormat.amount(r.total),
                            style: deskText(weight: FontWeight.w700, tabular: true),
                          ),
                          width: 82,
                          align: TextAlign.end,
                        ),
                        DeskCell(_statusBadge(r), width: 72),
                      ],
                    );
                  },
                ),
        ),
        Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10),
          decoration: BoxDecoration(
            color: DeskColors.headerBg,
            border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6))),
          ),
          child: Row(
            children: <Widget>[
              Text(
                '${DeskFormat.count(returns.length)} مرتجع معروض',
                style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant, tabular: true),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statusBadge(SaleReturn r) {
    switch (r.status) {
      case ReturnStatus.confirmed:
        return const DeskBadge(label: 'مؤكد', foreground: DeskColors.success, background: DeskColors.successBg);
      case ReturnStatus.cancelled:
        return const DeskBadge(label: 'ملغى', foreground: DeskColors.danger, background: DeskColors.dangerBg);
      case ReturnStatus.draft:
        return const DeskBadge(label: 'مسودة', foreground: DeskColors.warning, background: DeskColors.warningBg);
      default:
        return const DeskBadge(label: '—', foreground: DeskColors.neutral, background: DeskColors.neutralBg);
    }
  }
}

// ============================================================================
// Detail panel
// ============================================================================

class _ReturnPanel extends ConsumerWidget {
  const _ReturnPanel({
    required this.saleReturn,
    required this.customerName,
    required this.invoiceNumber,
    required this.onPrint,
    required this.onCancel,
    required this.onDeleteDraft,
  });

  final SaleReturn saleReturn;
  final String customerName;
  final String? invoiceNumber;
  final VoidCallback onPrint;
  final VoidCallback onCancel;
  final VoidCallback onDeleteDraft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AsyncValue<List<SaleReturnItem>> itemsAsync = ref.watch(returnItemsProvider(saleReturn.id));
    final Map<String, String> productNames = <String, String>{
      for (final Product p in ref.watch(productsProvider).valueOrNull ?? const <Product>[]) p.id: p.name,
    };
    final Map<String, String> unitNames = <String, String>{
      for (final Unit u in ref.watch(unitsProvider).valueOrNull ?? const <Unit>[]) u.id: u.name,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          height: Desk.stripHeight,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10),
          decoration: BoxDecoration(
            color: DeskColors.headerBg,
            border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7))),
          ),
          child: Row(
            children: <Widget>[
              Text(
                saleReturn.returnNumber ?? 'تفاصيل المرتجع',
                style: deskText(size: Desk.titleFontSize, weight: FontWeight.w700),
              ),
              const SizedBox(width: AppSpacing.s8),
              _statusChip(saleReturn.status),
              const Spacer(),
              DeskIconButton(icon: Icons.print_outlined, tooltip: 'طباعة', onPressed: onPrint),
              // اجراءات المستند على الديسكتوب: اللوحة هي مكان الاجراءات.
              // اجراء بيلمس مخزون ورصيد لازم يبقى مكتوب، مش ايقونة في كورنر.
              if (saleReturn.isConfirmed) ...<Widget>[
                const SizedBox(width: AppSpacing.s6),
                DesktopBarButton(
                  icon: Icons.undo,
                  label: L10n.current.cancelReturn,
                  onPressed: onCancel,
                ),
              ],
              if (saleReturn.isDraft) ...<Widget>[
                const SizedBox(width: AppSpacing.s6),
                DesktopBarButton(
                  icon: Icons.delete_outline,
                  label: 'حذف المسودة',
                  onPressed: onDeleteDraft,
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppSpacing.s10, AppSpacing.s8, AppSpacing.s10, AppSpacing.s12),
            children: <Widget>[
              _row('العميل', customerName),
              _row('الفاتورة', invoiceNumber ?? 'مرتجع مستقل'),
              _row('التاريخ', DateFormat('dd/MM/yyyy HH:mm', 'en_US').format(saleReturn.createdAt.toLocal())),
              _row('طريقة الاسترداد', _refundMethodLabel(saleReturn.refundMethod)),
              const Divider(height: 16),
              Text('الأصناف', style: deskText(size: Desk.smallFontSize, weight: FontWeight.w700, color: scheme.onSurfaceVariant)),
              const SizedBox(height: AppSpacing.s4),
              itemsAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(AppSpacing.s12),
                  child: Center(child: SizedBox(width: AppSpacing.s18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
                ),
                error: (Object _, StackTrace __) => Text(
                  'تعذّر تحميل بنود المرتجع',
                  style: deskText(size: Desk.smallFontSize, color: scheme.error),
                ),
                data: (List<SaleReturnItem> items) => Column(
                  children: <Widget>[
                    for (final SaleReturnItem item in items)
                      Container(
                        height: 26,
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4))),
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                productNames[item.productId] ?? 'منتج محذوف',
                                style: deskText(size: Desk.smallFontSize),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            SizedBox(
                              width: 88,
                              child: Text(
                                '${DeskFormat.quantity(item.quantity)} ${unitNames[item.unitId] ?? ''}',
                                style: deskText(size: Desk.smallFontSize, color: scheme.onSurfaceVariant, tabular: true),
                                textAlign: TextAlign.end,
                              ),
                            ),
                            SizedBox(
                              width: 84,
                              child: Text(
                                DeskFormat.amount(item.lineTotal),
                                style: deskText(size: Desk.smallFontSize, weight: FontWeight.w600, tabular: true),
                                textAlign: TextAlign.end,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 16),
              _total('المجموع', saleReturn.subtotal),
              if (saleReturn.discount > 0) _total('الخصم', -saleReturn.discount),
              if (saleReturn.taxAmount > 0) _total('الضريبة', saleReturn.taxAmount),
              const SizedBox(height: AppSpacing.s6),
              Row(
                children: <Widget>[
                  Text('إجمالي المرتجع', style: deskText(size: Desk.fontSize, weight: FontWeight.w700)),
                  const Spacer(),
                  Text(
                    DeskFormat.money(saleReturn.total),
                    style: deskText(size: 15, weight: FontWeight.w800, color: scheme.primary, tabular: true),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s8),
              if (saleReturn.cashRefundAmount > 0) _row('استرداد نقدي', DeskFormat.money(saleReturn.cashRefundAmount)),
              if (saleReturn.creditAmount > 0) _row('استرداد رصيد', DeskFormat.money(saleReturn.creditAmount)),
              // المرتجع المسودة مالوش طريق للتأكيد من اللوحة، وكان لازم يتفتح
              // الشيت القديم. الزر ده بيكمّل نفس اللي الشيت بيعمله.
              if (saleReturn.status == ReturnStatus.draft) ...<Widget>[
                const SizedBox(height: AppSpacing.s10),
                SizedBox(
                  height: AppSpacing.s32,
                  child: FilledButton.icon(
                    onPressed: () => _confirmDraft(context, ref),
                    icon: const Icon(Icons.check_circle_outline, size: 16),
                    label: const Text('تأكيد المرتجع', style: TextStyle(fontSize: AppFontSize.f12)),
                    style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDraft(BuildContext context, WidgetRef ref) async {
    final String? saleId = saleReturn.saleId;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    if (saleId == null) {
      showAppMessageWith(messenger, scheme, 'المرتجع المستقل لا يحتاج تأكيدًا.');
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
      showAppErrorWith(messenger, scheme, returnFailureText(error));
      return;
    }
    // التأكيد اتسجل (حركات مخزون + رصيد العميل + الخزنة). تحديث الشاشة
    // والرسالة بعد الـtry: مفيش بانر فشل على عملية نجحت.
    PostCommit.runSync(
      'تحديث الشاشة بعد تأكيد المرتجع',
      () => DataInvalidation.afterSale(ref),
    );
    showAppMessageWith(messenger, scheme, 'تم تأكيد المرتجع.');
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
      child: Row(
        children: <Widget>[
          Text(label, style: deskText(size: Desk.smallFontSize, color: DeskColors.neutral)),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              style: deskText(size: Desk.smallFontSize, weight: FontWeight.w600),
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _total(String label, double value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: <Widget>[
          Text(label, style: deskText(size: Desk.smallFontSize, color: DeskColors.neutral)),
          const Spacer(),
          Text(DeskFormat.amount(value), style: deskText(size: Desk.smallFontSize, tabular: true)),
        ],
      ),
    );
  }

  Widget _statusChip(String status) {
    switch (status) {
      case ReturnStatus.confirmed:
        return const DeskBadge(label: 'مؤكد', foreground: DeskColors.success, background: DeskColors.successBg);
      case ReturnStatus.cancelled:
        return const DeskBadge(label: 'ملغى', foreground: DeskColors.danger, background: DeskColors.dangerBg);
      case ReturnStatus.draft:
        return const DeskBadge(label: 'مسودة', foreground: DeskColors.warning, background: DeskColors.warningBg);
      default:
        return const DeskBadge(label: '—', foreground: DeskColors.neutral, background: DeskColors.neutralBg);
    }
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
      return 'بدون';
    default:
      return method;
  }
}
