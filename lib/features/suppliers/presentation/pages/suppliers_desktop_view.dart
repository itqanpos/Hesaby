// lib/features/suppliers/presentation/pages/suppliers_desktop_view.dart
//
// Desktop body of the suppliers screen: page bar, status chips, sort, a dense
// table with the running balance and the selected supplier in a side panel.
// Same data and same actions as the phone screen.

import '../../domain/supplier_balance_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/desktop/desktop_kit.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../domain/entities/supplier.dart';
import '../providers/supplier_stats_providers.dart';
import '../widgets/supplier_support.dart';
import '../../../../app/theme/app_colors.dart';

class SuppliersDesktopView extends ConsumerStatefulWidget {
  const SuppliersDesktopView({
    super.key,
    required this.suppliers,
    required this.allCount,
    required this.balances,
    required this.counts,
    required this.searchController,
    required this.onSearchChanged,
    required this.statusFilter,
    required this.onStatusChanged,
    required this.sort,
    required this.onSortChanged,
    required this.onRefresh,
    required this.onAdd,
    required this.onEdit,
    required this.onViewStatement,
    required this.onRecordPayment,
    required this.onToggleActive,
    required this.onDelete,
  });

  /// Rows after the page's search + status filter + sort.
  final List<Supplier> suppliers;
  final int allCount;
  final Map<String, SupplierBalance> balances;
  final SupplierCounts counts;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final SupplierStatusFilter statusFilter;
  final ValueChanged<SupplierStatusFilter> onStatusChanged;
  final SupplierSortOption sort;
  final ValueChanged<SupplierSortOption> onSortChanged;
  final Future<void> Function() onRefresh;
  final VoidCallback onAdd;
  final void Function(Supplier supplier) onEdit;
  final void Function(Supplier supplier) onViewStatement;
  final void Function(Supplier supplier) onRecordPayment;
  final void Function(Supplier supplier) onToggleActive;
  final void Function(Supplier supplier) onDelete;

  @override
  ConsumerState<SuppliersDesktopView> createState() => _SuppliersDesktopViewState();
}

class _SuppliersDesktopViewState extends ConsumerState<SuppliersDesktopView> {
  final FocusNode _searchFocus = FocusNode();
  String? _selectedId;

  static const Map<SupplierSortOption, String> _sortLabels =
      <SupplierSortOption, String>{
    SupplierSortOption.nameAsc: 'الاسم أ - ي',
    SupplierSortOption.nameDesc: 'الاسم ي - أ',
    SupplierSortOption.newest: 'الأحدث إضافة',
    SupplierSortOption.oldest: 'الأقدم إضافة',
    SupplierSortOption.balanceDesc: 'الرصيد الأكبر',
    SupplierSortOption.balanceAsc: 'الرصيد الأصغر',
  };

  @override
  void dispose() {
    _searchFocus.dispose();
    super.dispose();
  }

  Supplier? get _selected {
    if (widget.suppliers.isEmpty) return null;
    for (final Supplier supplier in widget.suppliers) {
      if (supplier.id == _selectedId) return supplier;
    }
    return widget.suppliers.first;
  }

  SupplierBalance _balanceOf(Supplier supplier) =>
      widget.balances[supplier.id] ?? SupplierBalance.zero(supplierId: supplier.id);

  void _openSelected() {
    final Supplier? supplier = _selected;
    if (supplier != null) widget.onViewStatement(supplier);
  }

  void _cycleStatus() {
    widget.onStatusChanged(switch (widget.statusFilter) {
      SupplierStatusFilter.all => SupplierStatusFilter.active,
      SupplierStatusFilter.active => SupplierStatusFilter.inactive,
      SupplierStatusFilter.inactive => SupplierStatusFilter.all,
    });
  }

  @override
  Widget build(BuildContext context) {
    final CompanyContextState ctx = ref.watch(companyContextProvider);
    final Supplier? selected = _selected;

    return DeskShortcuts(
      onSearch: _searchFocus.requestFocus,
      onFilter: _cycleStatus,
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
              title: 'الموردون',
              subtitle: '${DeskFormat.count(widget.suppliers.length)} من '
                  '${DeskFormat.count(widget.allCount)} مورد',
              chips: <Widget>[
                DeskTopChip(
                  icon: Icons.storefront_outlined,
                  label: 'الفرع',
                  value: ctx.currentBranch?.name ?? 'كل الفروع',
                ),
              ],
              actions: <Widget>[
                DeskIconAction(
                  icon: Icons.receipt_long_outlined,
                  tooltip: 'كشف حساب (Enter)',
                  label: 'كشف حساب',
                  onPressed: selected == null ? null : _openSelected,
                ),
                DeskPrimaryButton(
                  label: 'مورد جديد',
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
                  hint: 'اسم المورد أو الكود أو التليفون',
                  shortcut: 'F2',
                  width: 240,
                  onChanged: widget.onSearchChanged,
                  onClear: () {
                    widget.searchController.clear();
                    widget.onSearchChanged('');
                  },
                ),
                DeskSegmented<SupplierStatusFilter>(
                  value: widget.statusFilter,
                  onSelected: widget.onStatusChanged,
                  options: const <(SupplierStatusFilter, String)>[
                    (SupplierStatusFilter.all, 'الكل'),
                    (SupplierStatusFilter.active, 'نشط'),
                    (SupplierStatusFilter.inactive, 'معطّل'),
                  ],
                ),
                DeskSelect<SupplierSortOption>(
                  label: 'ترتيب',
                  valueLabel: _sortLabels[widget.sort]!,
                  icon: Icons.swap_vert,
                  options: <(SupplierSortOption, String)>[
                    for (final MapEntry<SupplierSortOption, String> entry
                        in _sortLabels.entries)
                      (entry.key, entry.value),
                  ],
                  onSelected: widget.onSortChanged,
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
            _Kpis(counts: widget.counts, balances: widget.balances),
            const SizedBox(height: Desk.gap),
            Expanded(
              child: Container(
                decoration: deskPanelDecoration(context),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: DesktopDataTable<Supplier>(
                        rows: widget.suppliers,
                        columns: _columns,
                        rowKey: (Supplier supplier) => supplier.id,
                        selectedKey: selected?.id,
                        onSelect: (String key) => setState(() => _selectedId = key),
                        onOpen: (String key) {
                          setState(() => _selectedId = key);
                          _openSelected();
                        },
                        onEscape: () => setState(() => _selectedId = null),
                        empty: const DeskErrorState(
                          icon: Icons.local_shipping_outlined,
                          title: 'لا يوجد موردون',
                          message: 'مفيش مورد مطابق للبحث أو الفلتر.',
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
                ('F3', 'فلتر الحالة'),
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

  List<DesktopDataColumn<Supplier>> get _columns =>
      <DesktopDataColumn<Supplier>>[
        DesktopDataColumn<Supplier>(
          label: 'المورد',
          flex: 26,
          sortValue: (Supplier s) => s.name,
          cell: (BuildContext context, Supplier s) => Row(
            children: <Widget>[
              Icon(
                Icons.local_shipping_outlined,
                size: 15,
                color: s.isActive
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(width: AppSpacing.s6),
              Flexible(
                child: Text(
                  s.name,
                  overflow: TextOverflow.ellipsis,
                  style: deskText(
                    size: Desk.fontSize,
                    weight: FontWeight.w700,
                    color: s.isActive ? null : DeskColors.neutral,
                  ),
                ),
              ),
            ],
          ),
        ),
        DesktopDataColumn<Supplier>(
          label: 'الكود',
          width: 80,
          cell: (BuildContext context, Supplier s) => Text(
            s.code ?? '—',
            style: deskText(size: Desk.fontSize, color: DeskColors.neutral),
          ),
        ),
        DesktopDataColumn<Supplier>(
          label: 'التليفون',
          width: 104,
          cell: (BuildContext context, Supplier s) => Text(
            s.phone ?? '—',
            style: deskText(size: Desk.fontSize, color: DeskColors.neutral),
          ),
        ),
        DesktopDataColumn<Supplier>(
          label: 'المشتريات',
          width: 92,
          align: TextAlign.end,
          sortValue: (Supplier s) => _balanceOf(s).totalPurchased,
          cell: (BuildContext context, Supplier s) {
            final SupplierBalance b = _balanceOf(s);
            return Text(
              b.hasActivity ? DeskFormat.amount(b.totalPurchased) : '—',
              style: deskText(size: Desk.fontSize, tabular: true),
            );
          },
        ),
        DesktopDataColumn<Supplier>(
          label: 'المدفوع',
          width: 84,
          align: TextAlign.end,
          sortValue: (Supplier s) => _balanceOf(s).totalPaid,
          cell: (BuildContext context, Supplier s) {
            final SupplierBalance b = _balanceOf(s);
            return Text(
              b.hasActivity ? DeskFormat.amount(b.totalPaid) : '—',
              style: deskText(size: Desk.fontSize, tabular: true),
            );
          },
        ),
        DesktopDataColumn<Supplier>(
          label: 'الرصيد',
          width: 132,
          align: TextAlign.end,
          sortValue: (Supplier s) => _balanceOf(s).balance,
          cell: (BuildContext context, Supplier s) {
            final SupplierBalance b = _balanceOf(s);
            return Text(
              // «له 580.00» بدل «−580.00»: الرقم السالب في خانة الرصيد بيتقري
              // غلط، ومصدره مرتجعات مش دفعة مقدمة.
              b.hasActivity
                  ? supplierBalanceTextOf(b.balance, DeskFormat.amount)
                  : '—',
              style: deskText(
                size: Desk.fontSize,
                weight: FontWeight.w700,
                tabular: true,
                color: b.isOwedToSupplier
                    ? DeskColors.warning
                    : b.isAdvanceToSupplier
                        ? DeskColors.success
                        : DeskColors.neutral,
              ),
            );
          },
        ),
        DesktopDataColumn<Supplier>(
          label: 'الحالة',
          width: 68,
          align: TextAlign.center,
          sortValue: (Supplier s) => s.isActive ? 1 : 0,
          cell: (BuildContext context, Supplier s) => DeskBadge(
            label: s.isActive ? 'نشط' : 'معطّل',
            foreground: s.isActive ? DeskColors.success : DeskColors.neutral,
            background: s.isActive ? DeskColors.successBg : DeskColors.neutralBg,
          ),
        ),
      ];

  Widget _details(Supplier? supplier) {
    if (supplier == null) {
      return const DeskSidePanel(
        title: 'تفاصيل المورد',
        empty: DeskErrorState(
          icon: Icons.touch_app_outlined,
          title: 'اختر مورداً',
          message: 'اختار صف من الجدول تشوف رصيده وتفاصيله.',
        ),
      );
    }

    final SupplierBalance balance = _balanceOf(supplier);
    final Color balanceColor = balance.isOwedToSupplier
        ? DeskColors.warning
        : balance.isAdvanceToSupplier
            ? DeskColors.success
            : DeskColors.neutral;

    return DeskSidePanel(
      title: supplier.name,
      subtitle: supplier.phone ?? 'لا يوجد رقم',
      badges: <Widget>[
        DeskBadge(
          label: supplier.isActive ? 'نشط' : 'معطّل',
          foreground: supplier.isActive ? DeskColors.success : DeskColors.neutral,
          background: supplier.isActive ? DeskColors.successBg : DeskColors.neutralBg,
        ),
        if (supplier.code != null)
          DeskBadge(
            label: supplier.code!,
            foreground: DeskColors.neutral,
            background: DeskColors.neutralBg,
            dot: false,
          ),
      ],
      actions: <Widget>[
        DeskIconAction(
          icon: Icons.payments_outlined,
          tooltip: 'تسجيل دفعة',
          onPressed: () => widget.onRecordPayment(supplier),
        ),
        DeskIconAction(
          icon: Icons.edit_outlined,
          tooltip: 'تعديل',
          onPressed: () => widget.onEdit(supplier),
        ),
        DeskIconAction(
          icon: supplier.isActive ? Icons.block : Icons.check_circle_outline,
          tooltip: supplier.isActive ? 'تعطيل' : 'تفعيل',
          onPressed: () => widget.onToggleActive(supplier),
        ),
        DeskIconAction(
          icon: Icons.delete_outline,
          tooltip: 'حذف',
          onPressed: () => widget.onDelete(supplier),
        ),
      ],
      children: <Widget>[
        DeskDetailRow(
          label: supplierBalanceLabelOf(balance.balance),
          value: supplierBalanceTextOf(balance.balance, DeskFormat.amount),
          strong: true,
          color: balanceColor,
          divider: true,
        ),
        DeskDetailRow(
          label: 'إجمالي المشتريات',
          value: DeskFormat.amount(balance.totalPurchased),
        ),
        DeskDetailRow(
          label: 'إجمالي المدفوع',
          value: DeskFormat.amount(balance.totalPaid),
          color: DeskColors.success,
        ),
        DeskDetailRow(label: 'الكود', value: supplier.code ?? '—'),
        DeskDetailRow(label: 'التليفون', value: supplier.phone ?? '—'),
        DeskDetailRow(label: 'البريد', value: supplier.email ?? '—'),
        DeskDetailRow(label: 'العنوان', value: supplier.address ?? '—'),
        if (!balance.hasActivity)
          const DeskDetailRow(
            label: 'الحركات',
            value: 'مفيش حركات مسجّلة',
          ),
      ],
    );
  }
}

// ============================================================================
// KPIs
// ============================================================================

class _Kpis extends StatelessWidget {
  const _Kpis({required this.counts, required this.balances});

  final SupplierCounts counts;
  final Map<String, SupplierBalance> balances;

  @override
  Widget build(BuildContext context) {
    final double payable = balances.values.fold<double>(
      0,
      (double sum, SupplierBalance b) => sum + (b.balance > 0 ? b.balance : 0),
    );
    final double advance = balances.values.fold<double>(
      0,
      (double sum, SupplierBalance b) => sum + (b.balance < 0 ? -b.balance : 0),
    );

    return DesktopKpiStrip(
      items: <DeskKpi>[
        DeskKpi(
          'كل الموردين',
          DeskFormat.count(counts.total),
          icon: Icons.local_shipping_outlined,
        ),
        DeskKpi(
          'نشط',
          DeskFormat.count(counts.active),
          color: DeskColors.success,
          icon: Icons.check_circle_outline,
        ),
        DeskKpi(
          'معطّل',
          DeskFormat.count(counts.inactive),
          color: DeskColors.neutral,
          icon: Icons.block,
        ),
        DeskKpi(
          'علينا للموردين',
          DeskFormat.amount(payable),
          color: payable > 0.005 ? DeskColors.warning : null,
        ),
        DeskKpi(
          'لينا عنده (مرتجعات)',
          DeskFormat.amount(advance),
          color: advance > 0.005 ? DeskColors.success : null,
        ),
      ],
    );
  }
}
