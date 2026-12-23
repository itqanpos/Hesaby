// lib/features/sales/presentation/pages/customers_desktop_view.dart
//
// Desktop body of the customers screen: page bar, search, five KPIs, a dense
// table and the selected customer in a side panel. Same data and same actions
// as the phone screen — only the arrangement changes.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../domain/entities/sale_entities.dart';
import '../widgets/customer_credit_filter_chips.dart';
import '../../../../app/theme/app_colors.dart';

class CustomersDesktopView extends ConsumerStatefulWidget {
  const CustomersDesktopView({
    super.key,
    required this.customers,
    required this.allCount,
    required this.searchController,
    required this.onSearchChanged,
    required this.onRefresh,
    required this.onAdd,
    required this.onEdit,
    required this.onStatement,
    required this.onToggleActive,
    required this.onDelete,
    this.onAssign,
    this.creditFilter,
    this.creditFilterCustomers = const <Customer>[],
    this.onCreditFilterChanged,
  });

  /// Rows after the page's own search filter.
  final List<Customer> customers;

  /// Total customers before filtering, for the "x من y" counter.
  final int allCount;

  /// فلتر الائتمان المختار. `null` = الشيبس مش بتظهر.
  final CustomerCreditFilter? creditFilter;

  /// القايمة قبل أي فلتر — منها بتتحسب أعداد الشيبس.
  final List<Customer> creditFilterCustomers;

  final ValueChanged<CustomerCreditFilter>? onCreditFilterChanged;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final Future<void> Function() onRefresh;
  final VoidCallback onAdd;
  final void Function(Customer customer) onEdit;
  final void Function(Customer customer) onStatement;
  final void Function(Customer customer) onToggleActive;
  final void Function(Customer customer) onDelete;

  /// توزيع العملاء على المناديب — بيتبعت من الصفحة لما الدور يسمح.
  /// على الديسكتوب مفيش AppBar، فالإجراء لازم يترسم في شريط الصفحة نفسه.
  final VoidCallback? onAssign;

  @override
  ConsumerState<CustomersDesktopView> createState() => _CustomersDesktopViewState();
}

class _CustomersDesktopViewState extends ConsumerState<CustomersDesktopView> {
  final FocusNode _searchFocus = FocusNode();
  String? _selectedId;

  @override
  void dispose() {
    _searchFocus.dispose();
    super.dispose();
  }

  Customer? get _selected {
    if (widget.customers.isEmpty) return null;
    for (final Customer customer in widget.customers) {
      if (customer.id == _selectedId) return customer;
    }
    return widget.customers.first;
  }

  void _openSelected() {
    final Customer? customer = _selected;
    if (customer != null) widget.onStatement(customer);
  }

  @override
  Widget build(BuildContext context) {
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    final Customer? selected = _selected;

    return DeskShortcuts(
      onSearch: _searchFocus.requestFocus,
      // مفيش فلتر في شاشة العملاء، فـF3 بيعمل نفس البحث بدل ما يبقى مفتاح ميت.
      onFilter: _searchFocus.requestFocus,
      onRefresh: widget.onRefresh,
      onOpen: _openSelected,
      onEscape: () {
        if (widget.searchController.text.isNotEmpty) {
          widget.searchController.clear();
          widget.onSearchChanged('');
        } else {
          setState(() => _selectedId = null);
        }
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Desk.pagePadding,
          Desk.gap,
          Desk.pagePadding,
          AppSpacing.s0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DeskPageBar(
              title: 'العملاء',
              subtitle: '${DeskFormat.count(widget.customers.length)} من '
                  '${DeskFormat.count(widget.allCount)} عميل',
              chips: <Widget>[
                DeskTopChip(
                  icon: Icons.storefront_outlined,
                  label: 'الفرع',
                  value: ctx.currentBranch?.name ?? 'كل الفروع',
                ),
              ],
              actions: <Widget>[
                if (widget.onAssign != null)
                  DeskIconAction(
                    icon: Icons.person_add_alt,
                    tooltip: 'توزيع على مندوب',
                    label: 'توزيع على مندوب',
                    onPressed: widget.onAssign,
                  ),
                DeskIconAction(
                  icon: Icons.receipt_long_outlined,
                  tooltip: 'كشف حساب (Enter)',
                  label: 'كشف حساب',
                  onPressed: selected == null ? null : _openSelected,
                ),
                DeskPrimaryButton(
                  label: 'عميل جديد',
                  icon: Icons.add,
                  onPressed: widget.onAdd,
                ),
              ],
            ),
            const SizedBox(height: Desk.gap),
            DeskFilterBar(
              children: <Widget>[
                DesktopSearchBox(
                  controller: widget.searchController,
                  focusNode: _searchFocus,
                  hint: 'اسم العميل أو الكود أو التليفون',
                  shortcut: 'F2',
                  onChanged: widget.onSearchChanged,
                  onClear: () {
                    widget.searchController.clear();
                    widget.onSearchChanged('');
                  },
                ),
                if (widget.creditFilter != null &&
                    hasAnyCreditLimit(widget.creditFilterCustomers))
                  CustomerCreditFilterChips(
                    selected: widget.creditFilter!,
                    customers: widget.creditFilterCustomers,
                    onSelect: (CustomerCreditFilter value) =>
                        widget.onCreditFilterChanged?.call(value),
                  ),
                const Spacer(),
                DeskIconAction(
                  icon: Icons.refresh,
                  tooltip: 'تحديث (F5)',
                  label: 'تحديث',
                  onPressed: widget.onRefresh,
                ),
              ],
            ),
            const SizedBox(height: Desk.gap),
            _Kpis(customers: widget.customers),
            const SizedBox(height: Desk.gap),
            Expanded(
              child: Container(
                decoration: deskPanelDecoration(context),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: DesktopDataTable<Customer>(
                        rows: widget.customers,
                        columns: _columns,
                        rowKey: (Customer customer) => customer.id,
                        selectedKey: selected?.id,
                        onSelect: (String key) => setState(() => _selectedId = key),
                        onOpen: (String key) {
                          setState(() => _selectedId = key);
                          _openSelected();
                        },
                        onEscape: () => setState(() => _selectedId = null),
                        empty: const DeskErrorState(
                          icon: Icons.people_outline,
                          title: 'لا يوجد عملاء',
                          message: 'مفيش عميل مطابق للبحث.',
                        ),
                      ),
                    ),
                    _details(selected),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Desk.gap),
            const DeskKeyBar(
              hints: <(String, String)>[
                ('F2', 'بحث'),
                ('F5', 'تحديث'),
                ('Enter', 'كشف الحساب'),
                ('Esc', 'إلغاء الاختيار'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<DesktopDataColumn<Customer>> get _columns => <DesktopDataColumn<Customer>>[
        DesktopDataColumn<Customer>(
          label: 'العميل',
          flex: 26,
          sortValue: (Customer c) => c.name,
          cell: (BuildContext context, Customer c) => Row(
            children: <Widget>[
              Icon(
                Icons.person_outline,
                size: 15,
                color: c.isActive
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(width: AppSpacing.s6),
              Flexible(
                child: Text(
                  c.name,
                  overflow: TextOverflow.ellipsis,
                  style: deskText(
                    size: Desk.fontSize,
                    weight: FontWeight.w700,
                    color: c.isActive ? null : DeskColors.neutral,
                  ),
                ),
              ),
            ],
          ),
        ),
        DesktopDataColumn<Customer>(
          label: 'الكود',
          width: 96,
          cell: (BuildContext context, Customer c) => Text(
            c.hasCode ? c.code! : '—',
            style: deskText(size: Desk.fontSize, color: DeskColors.neutral),
          ),
        ),
        DesktopDataColumn<Customer>(
          label: 'التليفون',
          width: 118,
          cell: (BuildContext context, Customer c) => Text(
            c.hasPhone ? c.phone! : '—',
            style: deskText(size: Desk.fontSize, color: DeskColors.neutral),
          ),
        ),
        DesktopDataColumn<Customer>(
          label: 'الحالة',
          width: 74,
          align: TextAlign.center,
          sortValue: (Customer c) => c.isActive ? 1 : 0,
          cell: (BuildContext context, Customer c) => DeskBadge(
            label: c.isActive ? 'نشط' : 'معطّل',
            foreground: c.isActive ? DeskColors.success : DeskColors.neutral,
            background: c.isActive ? DeskColors.successBg : DeskColors.neutralBg,
          ),
        ),
        DesktopDataColumn<Customer>(
          label: 'الرصيد',
          width: 116,
          align: TextAlign.end,
          sortValue: (Customer c) => c.balance,
          cell: (BuildContext context, Customer c) => Text(
            AppFormatters.balanceText(c.balance),
            style: deskText(
              size: Desk.fontSize,
              weight: FontWeight.w700,
              tabular: true,
              color: c.balance > 0.005
                  ? DeskColors.warning
                  : c.balance < -0.005
                      ? DeskColors.success
                      : DeskColors.neutral,
            ),
          ),
        ),
      ];

  Widget _details(Customer? customer) {
    if (customer == null) {
      return const DeskSidePanel(
        title: 'تفاصيل العميل',
        empty: DeskErrorState(
          icon: Icons.touch_app_outlined,
          title: 'اختر عميل',
          message: 'اختار صف من الجدول تشوف بياناته ورصيده.',
        ),
      );
    }

    final double balance = customer.balance;
    final Color balanceColor = balance > 0.005
        ? DeskColors.warning
        : balance < -0.005
            ? DeskColors.success
            : DeskColors.neutral;
    final String balanceKind = balance > 0.005
        ? 'عليه'
        : balance < -0.005
            ? 'له'
            : 'مصفّر';

    return DeskSidePanel(
      title: customer.name,
      subtitle: customer.hasPhone ? customer.phone : 'لا يوجد رقم',
      badges: <Widget>[
        DeskBadge(
          label: customer.isActive ? 'نشط' : 'معطّل',
          foreground: customer.isActive ? DeskColors.success : DeskColors.neutral,
          background: customer.isActive ? DeskColors.successBg : DeskColors.neutralBg,
        ),
        if (customer.hasCode)
          DeskBadge(
            label: customer.code!,
            foreground: DeskColors.neutral,
            background: DeskColors.neutralBg,
            dot: false,
          ),
      ],
      actions: <Widget>[
        DeskIconAction(
          icon: Icons.edit_outlined,
          tooltip: 'تعديل',
          onPressed: () => widget.onEdit(customer),
        ),
        DeskIconAction(
          icon: customer.isActive ? Icons.block : Icons.check_circle_outline,
          tooltip: customer.isActive ? 'تعطيل' : 'تفعيل',
          onPressed: () => widget.onToggleActive(customer),
        ),
        DeskIconAction(
          icon: Icons.delete_outline,
          tooltip: 'حذف',
          onPressed: () => widget.onDelete(customer),
        ),
      ],
      children: <Widget>[
        DeskDetailRow(
          label: 'الرصيد',
          value: '${AppFormatters.balanceWithCurrency(balance)} ($balanceKind)',
          strong: true,
          color: balanceColor,
          divider: true,
        ),
        DeskDetailRow(
          label: 'الكود',
          value: customer.hasCode ? customer.code! : '—',
        ),
        DeskDetailRow(
          label: 'التليفون',
          value: customer.hasPhone ? customer.phone! : '—',
        ),
        DeskDetailRow(
          label: 'البريد',
          value: customer.hasEmail ? customer.email! : '—',
        ),
        DeskDetailRow(
          label: 'العنوان',
          value: customer.hasAddress ? customer.address! : '—',
        ),
        if (customer.hasNotes)
          DeskDetailRow(label: 'ملاحظات', value: customer.notes!),
        DeskDetailRow(
          label: 'عميل من',
          value: AppFormatters.date(customer.createdAt),
          divider: true,
        ),
        DeskDetailRow(
          label: 'آخر تحديث',
          value: AppFormatters.dateTime(customer.updatedAt),
        ),
      ],
    );
  }
}

// ============================================================================
// KPIs
// ============================================================================

class _Kpis extends StatelessWidget {
  const _Kpis({required this.customers});

  final List<Customer> customers;

  @override
  Widget build(BuildContext context) {
    final int active = customers.where((Customer c) => c.isActive).length;
    final int debtors = customers.where((Customer c) => c.balance > 0.005).length;
    final double receivable = customers.fold<double>(
      0,
      (double sum, Customer c) => sum + (c.balance > 0 ? c.balance : 0),
    );
    final double credit = customers.fold<double>(
      0,
      (double sum, Customer c) => sum + (c.balance < 0 ? -c.balance : 0),
    );

    return DesktopKpiStrip(
      items: <DeskKpi>[
        DeskKpi(
          'كل العملاء',
          DeskFormat.count(customers.length),
          icon: Icons.people_outline,
        ),
        DeskKpi(
          'نشط',
          DeskFormat.count(active),
          color: DeskColors.success,
          icon: Icons.check_circle_outline,
        ),
        DeskKpi(
          'عليهم مستحقات',
          DeskFormat.count(debtors),
          color: debtors > 0 ? DeskColors.warning : null,
          icon: Icons.trending_up,
        ),
        DeskKpi(
          'إجمالي المستحق',
          DeskFormat.amount(receivable),
          color: receivable > 0.005 ? DeskColors.warning : null,
        ),
        DeskKpi(
          'أرصدة دائنة',
          DeskFormat.amount(credit),
          color: credit > 0.005 ? DeskColors.success : null,
        ),
      ],
    );
  }
}
