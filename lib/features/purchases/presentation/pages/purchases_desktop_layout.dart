// lib/features/purchases/presentation/pages/purchases_desktop_layout.dart

import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_chrome.dart';
import '../../../../shared/desktop/desktop_controls.dart';
import '../../../../shared/desktop/desktop_table.dart';
import '../../../../shared/desktop/desktop_tokens.dart';
import '../../domain/entities/purchase.dart';

/// فواتير الشراء على الديسكتوب: شريط فلتر واحد + أرقام مضغوطة + جدول
/// كثيف ولوحة تفاصيل فيها إجراءات الفاتورة.
class PurchasesDesktopLayout extends StatefulWidget {
  const PurchasesDesktopLayout({
    super.key,
    required this.branchName,
    required this.purchases,
    required this.supplierNames,
    required this.onRefresh,
    required this.onOpen,
    required this.onEdit,
    required this.onConfirm,
    required this.onCancel,
    required this.onNew,
  });

  final String branchName;
  final List<Purchase> purchases;
  final Map<String, String> supplierNames;
  final Future<void> Function() onRefresh;
  final ValueChanged<Purchase> onOpen;
  final ValueChanged<Purchase> onEdit;
  final ValueChanged<Purchase> onConfirm;
  final ValueChanged<Purchase> onCancel;
  final VoidCallback onNew;

  @override
  State<PurchasesDesktopLayout> createState() => _PurchasesDesktopLayoutState();
}

class _PurchasesDesktopLayoutState extends State<PurchasesDesktopLayout> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';
  String _status = 'all';
  String _sort = 'dateDesc';
  String? _selectedId;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  static DeskBadge _statusBadge(String status) => switch (status) {
        PurchaseStatus.draft => const DeskBadge(
            label: 'مسودة',
            color: DeskTokens.amber,
            background: DeskTokens.amberSoft,
          ),
        PurchaseStatus.confirmed => const DeskBadge(
            label: 'معتمدة',
            color: DeskTokens.green,
            background: DeskTokens.greenSoft,
          ),
        PurchaseStatus.cancelled => const DeskBadge(
            label: 'ملغاة',
            color: DeskTokens.red,
            background: DeskTokens.redSoft,
          ),
        _ => const DeskBadge(
            label: 'غير معروفة',
            color: DeskTokens.muted,
            background: Color(0xFFF3F6F5),
          ),
      };

  double _remaining(Purchase purchase) =>
      purchase.total - purchase.paidAmount;

  List<Purchase> get _visible {
    final String query = _query.trim().toLowerCase();
    final List<Purchase> rows = widget.purchases
        .where((Purchase purchase) {
      if (_status != 'all' && purchase.status != _status) return false;
      if (query.isEmpty) return true;
      final String supplier =
          (widget.supplierNames[purchase.supplierId] ?? '').toLowerCase();
      final String number = (purchase.invoiceNumber ?? '').toLowerCase();
      return supplier.contains(query) || number.contains(query);
    }).toList(growable: true);

    int compare(Purchase a, Purchase b) {
      switch (_sort) {
        case 'dateAsc':
          return a.purchaseDate.compareTo(b.purchaseDate);
        case 'totalDesc':
          return b.total.compareTo(a.total);
        case 'totalAsc':
          return a.total.compareTo(b.total);
        default:
          return b.purchaseDate.compareTo(a.purchaseDate);
      }
    }

    rows.sort(compare);
    return rows;
  }

  Purchase? get _selected {
    final List<Purchase> rows = _visible;
    if (rows.isEmpty) return null;
    for (final Purchase row in rows) {
      if (row.id == _selectedId) return row;
    }
    return rows.first;
  }

  List<DeskColumn<Purchase>> get _columns => <DeskColumn<Purchase>>[
        DeskColumn<Purchase>(
          label: 'رقم الفاتورة',
          width: 110,
          sortValue: (Purchase p) => p.invoiceNumber ?? '',
          cell: (BuildContext context, Purchase p) => Text(
            p.hasInvoiceNumber ? p.invoiceNumber! : '—',
            style: DeskTokens.cellStrong,
          ),
        ),
        DeskColumn<Purchase>(
          label: 'المورد',
          flex: 6,
          sortable: false,
          cell: (BuildContext context, Purchase p) => Text(
            widget.supplierNames[p.supplierId] ?? 'مورد محذوف',
            style: DeskTokens.cell,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DeskColumn<Purchase>(
          label: 'التاريخ',
          width: 100,
          align: AlignmentDirectional.centerEnd,
          sortValue: (Purchase p) => p.purchaseDate,
          cell: (BuildContext context, Purchase p) => Text(
            AppFormatters.date(p.purchaseDate),
            style: DeskTokens.cell,
          ),
        ),
        DeskColumn<Purchase>(
          label: 'الإجمالي',
          width: 92,
          align: AlignmentDirectional.centerEnd,
          sortValue: (Purchase p) => p.total,
          cell: (BuildContext context, Purchase p) => Text(
            AppFormatters.money(p.total),
            style: DeskTokens.cellStrong,
          ),
        ),
        DeskColumn<Purchase>(
          label: 'المتبقي',
          width: 88,
          align: AlignmentDirectional.centerEnd,
          sortValue: (Purchase p) => _remaining(p),
          cell: (BuildContext context, Purchase p) {
            final double remaining = _remaining(p);
            return Text(
              remaining <= 0 ? '—' : AppFormatters.money(remaining),
              style: DeskTokens.cellStrong.copyWith(
                color: remaining > 0 ? DeskTokens.amber : DeskTokens.muted,
              ),
            );
          },
        ),
        DeskColumn<Purchase>(
          label: 'الحالة',
          width: 74,
          sortable: false,
          cell: (BuildContext context, Purchase p) => _statusBadge(p.status),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final List<Purchase> rows = _visible;
    double total = 0;
    double paid = 0;
    int drafts = 0;
    for (final Purchase purchase in widget.purchases) {
      if (purchase.isCancelled) continue;
      total += purchase.total;
      paid += purchase.paidAmount;
      if (purchase.isDraft) drafts++;
    }

    return DeskShortcuts(
      onSearch: _searchFocus.requestFocus,
      onFilter: () => setState(() {
        _status = switch (_status) {
          'all' => PurchaseStatus.draft,
          PurchaseStatus.draft => PurchaseStatus.confirmed,
          PurchaseStatus.confirmed => PurchaseStatus.cancelled,
          _ => 'all',
        };
      }),
      onRefresh: widget.onRefresh,
      onOpen: () {
        final Purchase? purchase = _selected;
        if (purchase != null) widget.onOpen(purchase);
      },
      onEscape: () => setState(() => _selectedId = null),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          DeskTokens.pagePadding,
          DeskTokens.gap,
          DeskTokens.pagePadding,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DeskTopBar(
              title: 'فواتير الشراء',
              subtitle: '${rows.length} من ${widget.purchases.length} فاتورة',
              chips: <Widget>[
                DeskTopChip(
                  icon: Icons.storefront_outlined,
                  label: 'الفرع',
                  value: widget.branchName,
                ),
              ],
              actions: <Widget>[
                DeskPrimaryButton(
                  label: 'فاتورة شراء',
                  icon: Icons.add,
                  onPressed: widget.onNew,
                ),
              ],
            ),
            const SizedBox(height: DeskTokens.gap),
            DeskFilterBar(
              children: <Widget>[
                DeskSearchField(
                  controller: _search,
                  focusNode: _searchFocus,
                  hint: 'ابحث برقم الفاتورة أو اسم المورد',
                  width: 280,
                  onChanged: (String value) => setState(() => _query = value),
                ),
                DeskSegmented<String>(
                  value: _status,
                  onSelected: (String value) => setState(() => _status = value),
                  options: const <DeskOption<String>>[
                    DeskOption<String>(value: 'all', label: 'الكل'),
                    DeskOption<String>(
                      value: PurchaseStatus.draft,
                      label: 'مسودة',
                    ),
                    DeskOption<String>(
                      value: PurchaseStatus.confirmed,
                      label: 'معتمدة',
                    ),
                    DeskOption<String>(
                      value: PurchaseStatus.cancelled,
                      label: 'ملغاة',
                    ),
                  ],
                ),
                DeskDropdown<String>(
                  label: 'الترتيب',
                  valueLabel: switch (_sort) {
                    'dateAsc' => 'الأقدم',
                    'totalDesc' => 'الأعلى قيمة',
                    'totalAsc' => 'الأقل قيمة',
                    _ => 'الأحدث',
                  },
                  icon: Icons.sort,
                  options: const <DeskOption<String>>[
                    DeskOption<String>(value: 'dateDesc', label: 'الأحدث'),
                    DeskOption<String>(value: 'dateAsc', label: 'الأقدم'),
                    DeskOption<String>(
                      value: 'totalDesc',
                      label: 'الأعلى قيمة',
                    ),
                    DeskOption<String>(
                      value: 'totalAsc',
                      label: 'الأقل قيمة',
                    ),
                  ],
                  onSelected: (String value) => setState(() => _sort = value),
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
            const SizedBox(height: DeskTokens.gap),
            DeskKpiStrip(
              items: <DeskKpi>[
                DeskKpi(
                  label: 'فواتير',
                  value: AppFormatters.integer(widget.purchases.length),
                  icon: Icons.receipt_long_outlined,
                ),
                DeskKpi(
                  label: 'إجمالي',
                  value: AppFormatters.money(total),
                  icon: Icons.payments_outlined,
                ),
                DeskKpi(
                  label: 'مدفوع',
                  value: AppFormatters.money(paid),
                  color: DeskTokens.green,
                  icon: Icons.check_circle_outline,
                ),
                DeskKpi(
                  label: 'متبقي',
                  value: AppFormatters.money(total - paid),
                  color: DeskTokens.amber,
                  icon: Icons.schedule,
                ),
                DeskKpi(
                  label: 'مسودات',
                  value: AppFormatters.integer(drafts),
                  color: DeskTokens.blue,
                  icon: Icons.edit_note,
                ),
              ],
            ),
            const SizedBox(height: DeskTokens.gap),
            Expanded(
              child: Container(
                decoration: DeskTokens.card(),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: DeskTable<Purchase>(
                        rows: rows,
                        columns: _columns,
                        rowKey: (Purchase p) => p.id,
                        selectedKey: _selected?.id,
                        onSelect: (String key) =>
                            setState(() => _selectedId = key),
                        onOpen: (String key) {
                          for (final Purchase purchase in rows) {
                            if (purchase.id == key) {
                              widget.onOpen(purchase);
                              break;
                            }
                          }
                        },
                        onEscape: () => setState(() => _selectedId = null),
                        initialSortColumn: 2,
                        initialSortAscending: false,
                        empty: const DeskMessage(
                          icon: Icons.search_off_outlined,
                          title: 'لا توجد فواتير',
                          message: 'مفيش فاتورة شراء مطابقة للبحث أو الفلتر.',
                        ),
                      ),
                    ),
                    _detail(),
                  ],
                ),
              ),
            ),
            const SizedBox(height: DeskTokens.gap),
            const DeskKeyBar(
              hints: <DeskKeyHint>[
                DeskKeyHint('F2', 'بحث'),
                DeskKeyHint('F3', 'فلتر الحالة'),
                DeskKeyHint('F5', 'تحديث'),
                DeskKeyHint('↑↓', 'تنقّل'),
                DeskKeyHint('Enter', 'فتح الفاتورة'),
                DeskKeyHint('Esc', 'رجوع'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail() {
    final Purchase? purchase = _selected;
    if (purchase == null) {
      return const DeskDetailPanel(
        title: 'تفاصيل الفاتورة',
        empty: DeskMessage(
          icon: Icons.touch_app_outlined,
          title: 'اختر فاتورة',
          message: 'اختار صف من الجدول تشوف تفاصيله.',
        ),
      );
    }
    final double remaining = _remaining(purchase);

    return DeskDetailPanel(
      title: purchase.hasInvoiceNumber
          ? 'فاتورة ${purchase.invoiceNumber}'
          : 'فاتورة شراء',
      subtitle: AppFormatters.date(purchase.purchaseDate),
      badges: <Widget>[_statusBadge(purchase.status)],
      actions: <Widget>[
        DeskIconAction(
          icon: Icons.open_in_new,
          tooltip: 'فتح الفاتورة',
          onPressed: () => widget.onOpen(purchase),
        ),
        if (purchase.canEdit)
          DeskIconAction(
            icon: Icons.edit_outlined,
            tooltip: 'تعديل الفاتورة',
            onPressed: () => widget.onEdit(purchase),
          ),
        if (purchase.isDraft)
          DeskIconAction(
            icon: Icons.check_circle_outline,
            tooltip: 'اعتماد الفاتورة',
            onPressed: () => widget.onConfirm(purchase),
          ),
        if (purchase.canTransition)
          DeskIconAction(
            icon: Icons.cancel_outlined,
            tooltip: 'إلغاء الفاتورة',
            onPressed: () => widget.onCancel(purchase),
          ),
      ],
      children: <Widget>[
        DeskDetailRow(
          label: 'المورد',
          value: widget.supplierNames[purchase.supplierId] ?? 'مورد محذوف',
          strong: true,
          divider: true,
        ),
        DeskDetailRow(
          label: 'الإجمالي',
          value: AppFormatters.money(purchase.total),
          strong: true,
          divider: true,
        ),
        DeskDetailRow(
          label: 'المدفوع',
          value: AppFormatters.money(purchase.paidAmount),
          color: DeskTokens.green,
          divider: true,
        ),
        DeskDetailRow(
          label: 'المتبقي',
          value: AppFormatters.money(remaining),
          strong: true,
          color: remaining > 0 ? DeskTokens.amber : null,
          divider: true,
        ),
        DeskDetailRow(
          label: 'الخصم',
          value: AppFormatters.money(purchase.discount),
          divider: true,
        ),
        DeskDetailRow(
          label: 'الضريبة',
          value: AppFormatters.money(purchase.taxAmount),
          divider: true,
        ),
        if (purchase.wasConfirmed)
          DeskDetailRow(
            label: 'اتعمدت في',
            value: AppFormatters.dateTime(purchase.confirmedAt!),
            divider: true,
          ),
        if (purchase.wasCancelled)
          DeskDetailRow(
            label: 'اتلغت في',
            value: AppFormatters.dateTime(purchase.cancelledAt!),
            divider: true,
          ),
        if (purchase.hasNotes)
          DeskDetailRow(label: 'ملاحظات', value: purchase.notes!.trim()),
      ],
    );
  }
}
