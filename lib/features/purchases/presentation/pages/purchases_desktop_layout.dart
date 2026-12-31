// lib/features/purchases/presentation/pages/purchases_desktop_layout.dart

import 'package:flutter/material.dart';

import '../../../../shared/desktop/desktop_kit.dart';

import '../../../../core/utils/formatters.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/purchase_status_labels.dart';
import '../../domain/purchase_paid_totals.dart';
import '../../../../app/theme/app_colors.dart';

/// فواتير الشراء على الديسكتوب: شريط فلتر واحد + أرقام مضغوطة + جدول
/// كثيف ولوحة تفاصيل فيها إجراءات الفاتورة.
class PurchasesDesktopLayout extends StatefulWidget {
  const PurchasesDesktopLayout({
    super.key,
    required this.branchName,
    required this.purchases,
    required this.supplierNames,
    this.paidByPurchase = const <String, double>{},
    this.returnsByPurchase = const <String, double>{},
    required this.onRefresh,
    required this.onOpen,
    required this.onEdit,
    required this.onConfirm,
    required this.onCancel,
    this.onReturn,
    this.onScan,
    required this.onNew,
  });

  final String branchName;
  final List<Purchase> purchases;
  final Map<String, String> supplierNames;

  /// المدفوع على كل فاتورة (`paid_amount` + الدفعات المسجلة)، مفتاحه رقم
  /// الفاتورة. جاي من نفس الدالة اللي شاشة الموردين بتستخدمها.
  final Map<String, double> paidByPurchase;

  /// مرتجعات الشراء المؤكدة على كل فاتورة، مفتاحه رقم الفاتورة.
  final Map<String, double> returnsByPurchase;

  final Future<void> Function() onRefresh;
  final ValueChanged<Purchase> onOpen;
  final ValueChanged<Purchase> onEdit;
  final ValueChanged<Purchase> onConfirm;
  final ValueChanged<Purchase> onCancel;

  /// تسجيل مرتجع شراء على الفاتورة المؤكدة.
  ///
  /// اختياري: الإجراء بيظهر بس لما الشاشة اللي بتبني الجدول توصلها. كده أي
  /// استخدام للجدول من غير مرتجع (اختبار، ريندر، شاشة تانية) ما بيكسرش.
  final ValueChanged<Purchase>? onReturn;

  final VoidCallback onNew;

  /// «صوّر فاتورة»: قراءة فاتورة المورد من صورة → مسودة → فورم الشراء.
  ///
  /// اختياري زي [onReturn]: الجدول بيفضل يشتغل من غيرها (اختبار، ريندر).
  final VoidCallback? onScan;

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
            foreground: DeskColors.warning,
            background: DeskColors.warningBg,
          ),
        PurchaseStatus.confirmed => DeskBadge(
            // نفس كلمة الشاشة والورق: «مؤكدة» من [purchaseStatusLabel].
            label: purchaseStatusLabel(PurchaseStatus.confirmed),
            foreground: DeskColors.success,
            background: DeskColors.successBg,
          ),
        PurchaseStatus.cancelled => const DeskBadge(
            label: 'ملغاة',
            foreground: DeskColors.danger,
            background: DeskColors.dangerBg,
          ),
        _ => const DeskBadge(
            label: 'غير معروفة',
            foreground: DeskColors.neutral,
            background: AppColors.line,
          ),
      };

  /// المدفوع على الفاتورة من الخريطة المجمّعة.
  ///
  /// لو الخريطة لسه ما وصلتش بنرجع للمبلغ المسجل على الفاتورة نفسها، مش صفر،
  /// عشان ما نعرضش «متبقي = الإجمالي» لدقيقة قبل ما الأرقام توصل.
  double _paid(Purchase purchase) =>
      widget.paidByPurchase[purchase.id] ?? purchase.paidAmount;

  /// المتبقي = الإجمالي − المدفوع − مرتجعات الفاتورة المؤكدة.
  double _remaining(Purchase purchase) => remainingForPurchase(
        total: purchase.total,
        paidAmount: _paid(purchase),
        payments: 0,
        returns: widget.returnsByPurchase[purchase.id] ?? 0,
      );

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

  List<DesktopDataColumn<Purchase>> get _columns => <DesktopDataColumn<Purchase>>[
        DesktopDataColumn<Purchase>(
          label: 'رقم الفاتورة',
          width: 110,
          sortValue: (Purchase p) => p.invoiceNumber ?? '',
          cell: (BuildContext context, Purchase p) => Text(
            p.hasInvoiceNumber ? p.invoiceNumber! : '—',
            style: deskText(size: Desk.fontSize, weight: FontWeight.w700, tabular: true),
          ),
        ),
        DesktopDataColumn<Purchase>(
          label: 'المورد',
          flex: 6,
          cell: (BuildContext context, Purchase p) => Text(
            widget.supplierNames[p.supplierId] ?? 'مورد محذوف',
            style: deskText(size: Desk.fontSize, tabular: true),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DesktopDataColumn<Purchase>(
          label: 'التاريخ',
          width: 100,
          align: TextAlign.end,
          sortValue: (Purchase p) => p.purchaseDate,
          cell: (BuildContext context, Purchase p) => Text(
            AppFormatters.date(p.purchaseDate),
            style: deskText(size: Desk.fontSize, tabular: true),
          ),
        ),
        DesktopDataColumn<Purchase>(
          label: 'الإجمالي',
          width: 92,
          align: TextAlign.end,
          sortValue: (Purchase p) => p.total,
          cell: (BuildContext context, Purchase p) => Text(
            AppFormatters.money(p.total),
            style: deskText(size: Desk.fontSize, weight: FontWeight.w700, tabular: true),
          ),
        ),
        DesktopDataColumn<Purchase>(
          label: 'المتبقي',
          // 88 كانت بتكفي الشرطة «—»، لكن الرقم الكامل (مثال 1,000.00)
          // محتاج عرض أكبر شوية عشان ما يتقصّش.
          width: 104,
          align: TextAlign.end,
          sortValue: (Purchase p) => _remaining(p),
          cell: (BuildContext context, Purchase p) {
            final double remaining = _remaining(p);
            // الرقم بيظهر دايمًا، حتى لو صفر: الشرطة كانت بتخلّي المستخدم
            // مش عارف إذا كان المتبقي صفر ولا الشاشة مش عارفة تحسبه.
            return Text(
              AppFormatters.money(remaining),
              style: deskText(size: Desk.fontSize, weight: FontWeight.w700, tabular: true).copyWith(
                color: remaining > 0
                    ? DeskColors.warning
                    : remaining < 0
                        ? DeskColors.danger
                        : DeskColors.neutral,
              ),
            );
          },
        ),
        DesktopDataColumn<Purchase>(
          label: 'الحالة',
          // 74 كانت بتقصّ شارة الحالة بفرق بكسلين، فكان بيظهر شريط
          // overflow أصفر على صف الفاتورة.
          width: 90,
          cell: (BuildContext context, Purchase p) => _statusBadge(p.status),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final List<Purchase> rows = _visible;
    double total = 0;
    double paid = 0;
    double returns = 0;
    int drafts = 0;
    for (final Purchase purchase in widget.purchases) {
      if (purchase.isCancelled) continue;
      total += purchase.total;
      paid += _paid(purchase);
      returns += widget.returnsByPurchase[purchase.id] ?? 0;
      if (purchase.isDraft) drafts++;
    }
    // المتبقي على مستوى الشاشة = الإجمالي − المدفوع − المرتجعات المؤكدة،
    // **بحد أدنى صفر** — نفس دالة الصف بالظبط (`remainingFromPaidTotals`).
    // الجمع الخام كان بينزل تحت الصفر لما المرتجعات تعدّي المتبقي، فالشاشة
    // قالت «متبقي −601.00» بأيقونة تأخير على فواتير مدفوعة بالكامل، والـ601
    // دي مرتجعات. أثر المرتجع مكانه رصيد المورد، مش خانة المتبقي.
    final double remainingTotal = remainingFromPaidTotals(
      total: total,
      paidTotal: paid,
      returns: returns,
    );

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
          Desk.pagePadding,
          Desk.gap,
          Desk.pagePadding,
          AppSpacing.s0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DeskPageBar(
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
                if (widget.onScan != null) ...<Widget>[
                  DeskActionButton(
                    label: 'صوّر فاتورة',
                    icon: Icons.document_scanner_outlined,
                    onPressed: widget.onScan,
                  ),
                  const SizedBox(width: AppSpacing.s8),
                ],
                DeskPrimaryButton(
                  label: 'فاتورة شراء',
                  icon: Icons.add,
                  onPressed: widget.onNew,
                ),
              ],
            ),
            const SizedBox(height: Desk.gap),
            DeskFilterBar(
              children: <Widget>[
                DesktopSearchBox(
                  controller: _search,
                  focusNode: _searchFocus,
                  hint: 'ابحث برقم الفاتورة أو اسم المورد',
                  width: 280,
                  onChanged: (String value) => setState(() => _query = value),
                ),
                DeskSegmented<String>(
                  value: _status,
                  onSelected: (String value) => setState(() => _status = value),
                  options: purchaseStatusFilterOptions(),
                ),
                DeskSelect<String>(
                  label: 'الترتيب',
                  valueLabel: switch (_sort) {
                    'dateAsc' => 'الأقدم',
                    'totalDesc' => 'الأعلى قيمة',
                    'totalAsc' => 'الأقل قيمة',
                    _ => 'الأحدث',
                  },
                  icon: Icons.sort,
                  options: const <(String, String)>[
                    ('dateDesc', 'الأحدث'),
                    ('dateAsc', 'الأقدم'),
                    ('totalDesc', 'الأعلى قيمة'),
                    ('totalAsc', 'الأقل قيمة'),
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
            const SizedBox(height: Desk.gap),
            DesktopKpiStrip(
              items: <DeskKpi>[
                DeskKpi('فواتير', AppFormatters.integer(widget.purchases.length),
                  icon: Icons.receipt_long_outlined,
                ),
                DeskKpi('إجمالي', AppFormatters.money(total),
                  icon: Icons.payments_outlined,
                ),
                DeskKpi('مدفوع', AppFormatters.money(paid),
                  color: DeskColors.success,
                  icon: Icons.check_circle_outline,
                ),
                DeskKpi('متبقي', AppFormatters.money(remainingTotal),
                  color: DeskColors.warning,
                  icon: Icons.schedule,
                ),
                DeskKpi('مسودات', AppFormatters.integer(drafts),
                  color: DeskColors.info,
                  icon: Icons.edit_note,
                ),
              ],
            ),
            const SizedBox(height: Desk.gap),
            Expanded(
              child: Container(
                decoration: deskPanelDecoration(context),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: DesktopDataTable<Purchase>(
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
                        sortAscending: false,
                        empty: const DeskErrorState(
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
            const SizedBox(height: Desk.gap),
            const DeskKeyBar(
              hints: <(String, String)>[
                ('F2', 'بحث'),
                ('F3', 'فلتر الحالة'),
                ('F5', 'تحديث'),
                ('↑↓', 'تنقّل'),
                ('Enter', 'فتح الفاتورة'),
                ('Esc', 'رجوع'),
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
      return const DeskSidePanel(
        title: 'تفاصيل الفاتورة',
        empty: DeskErrorState(
          icon: Icons.touch_app_outlined,
          title: 'اختر فاتورة',
          message: 'اختار صف من الجدول تشوف تفاصيله.',
        ),
      );
    }
    final double remaining = _remaining(purchase);

    return DeskSidePanel(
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
        if (purchase.isConfirmed && widget.onReturn != null)
          DeskIconAction(
            icon: Icons.keyboard_return_outlined,
            tooltip: 'تسجيل مرتجع شراء',
            onPressed: () => widget.onReturn!(purchase),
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
          value: AppFormatters.money(_paid(purchase)),
          color: DeskColors.success,
          divider: true,
        ),
        DeskDetailRow(
          label: 'المتبقي',
          value: AppFormatters.money(remaining),
          strong: true,
          color: remaining > 0 ? DeskColors.warning : null,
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
