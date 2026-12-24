// lib/features/inventory/presentation/pages/inventory_desktop_layout.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../shared/desktop/desktop_kit.dart';

import '../../../../core/utils/formatters.dart';
import '../../../products/domain/entities/product.dart';
import '../../../reports/domain/entities/inventory_reports.dart';
import '../../../reports/presentation/providers/reports_providers.dart';
import '../../domain/entities/inventory_balance.dart';

/// المخزون على الديسكتوب: شريط فلتر واحد + أرقام مضغوطة + جدول كثيف
/// ولوحة تفاصيل جنبه. نفس بيانات شاشة الموبايل بالظبط، شكل مختلف.
class InventoryDesktopLayout extends StatefulWidget {
  const InventoryDesktopLayout({
    super.key,
    required this.branchName,
    required this.balances,
    required this.productsById,
    required this.unitNames,
    required this.categoryNames,
    required this.canAdjust,
    required this.onRefresh,
    required this.onMovements,
    required this.onTransfer,
    required this.onQuote,
    required this.onStockCount,
    this.splitById = const <String, StockValuationItem>{},
  });

  final String branchName;
  final List<InventoryBalance> balances;
  final Map<String, Product> productsById;
  final Map<String, String> unitNames;
  final Map<String, String> categoryNames;

  /// تقسيم رصيد كل صنف (مخزن / عهدة مناديب / إجمالي) من تقرير تقييم المخزون.
  final Map<String, StockValuationItem> splitById;
  final bool canAdjust;
  final Future<void> Function() onRefresh;
  final void Function(String? productId) onMovements;
  final VoidCallback onTransfer;
  final VoidCallback onQuote;
  final VoidCallback onStockCount;

  @override
  State<InventoryDesktopLayout> createState() => _InventoryDesktopLayoutState();
}

class _InventoryDesktopLayoutState extends State<InventoryDesktopLayout> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';
  String _status = 'all';
  String? _selectedId;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  List<InventoryBalance> get _filtered {
    final String query = _query.trim().toLowerCase();
    final List<InventoryBalance> rows = widget.balances
        .where((InventoryBalance balance) {
      final Product? product = widget.productsById[balance.productId];
      if (_status == 'out' && balance.quantityOnHand > 0) return false;
      if (_status == 'low' && !_isLowStock(balance, product?.minStock)) {
        return false;
      }
      if (query.isEmpty) return true;
      final String name = (product?.name ?? '').toLowerCase();
      final String sku = (product?.sku ?? '').toLowerCase();
      final String barcode = (product?.barcode ?? '').toLowerCase();
      return name.contains(query) ||
          sku.contains(query) ||
          barcode.contains(query);
    }).toList(growable: true);
    // نفس ترتيب الجدول الافتراضي (اسم الصنف تصاعدي) عشان أول صف هو اللي
    // بيتحدد افتراضيًا وتظهر تفاصيله في اللوحة.
    rows.sort((InventoryBalance a, InventoryBalance b) {
      final String left = widget.productsById[a.productId]?.name ?? '';
      final String right = widget.productsById[b.productId]?.name ?? '';
      return left.compareTo(right);
    });
    return rows;
  }

  InventoryBalance? get _selected {
    final List<InventoryBalance> rows = _filtered;
    if (rows.isEmpty) return null;
    for (final InventoryBalance row in rows) {
      if (row.id == _selectedId) return row;
    }
    return rows.first;
  }

  String get _selectedKey {
    final InventoryBalance? row = _selected;
    return row?.id ?? '';
  }

  List<DesktopDataColumn<InventoryBalance>> get _columns => <DesktopDataColumn<InventoryBalance>>[
        DesktopDataColumn<InventoryBalance>(
          label: 'الصنف',
          flex: 5,
          sortValue: (InventoryBalance b) =>
              widget.productsById[b.productId]?.name ?? '',
          cell: (BuildContext context, InventoryBalance b) {
            final Product? product = widget.productsById[b.productId];
            return Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    product?.name ?? 'منتج محذوف',
                    style: deskText(size: Desk.fontSize, weight: FontWeight.w700, tabular: true),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (product != null && product.hasSku) ...<Widget>[
                  const SizedBox(width: AppSpacing.s6),
                  Text(product.sku!, style: deskText(size: Desk.smallFontSize, color: DeskColors.neutral)),
                ],
              ],
            );
          },
        ),
        DesktopDataColumn<InventoryBalance>(
          label: 'في المخزن',
          width: 78,
          align: TextAlign.end,
          sortValue: (InventoryBalance b) =>
              widget.splitById[b.productId]?.warehouseQty ?? 0,
          cell: (BuildContext context, InventoryBalance b) {
            final StockValuationItem? split = widget.splitById[b.productId];
            return Text(
              split == null ? '—' : AppFormatters.quantity(split.warehouseQty),
              style: deskText(size: Desk.fontSize, tabular: true),
            );
          },
        ),
        DesktopDataColumn<InventoryBalance>(
          label: 'مع المناديب',
          width: 88,
          align: TextAlign.end,
          sortValue: (InventoryBalance b) =>
              widget.splitById[b.productId]?.custodyQty ?? 0,
          cell: (BuildContext context, InventoryBalance b) {
            final StockValuationItem? split = widget.splitById[b.productId];
            return Text(
              split == null ? '—' : AppFormatters.quantity(split.custodyQty),
              style: deskText(size: Desk.fontSize, tabular: true),
            );
          },
        ),
        DesktopDataColumn<InventoryBalance>(
          label: 'الإجمالي',
          width: 78,
          align: TextAlign.end,
          // الإجمالي = المخزن + المناديب، زي جدول الموبايل بالحرف — مش رصيد
          // الفرع المفرد، عشان الأعمدة التلاتة تتجمع قدام المستخدم.
          sortValue: (InventoryBalance b) {
            final StockValuationItem? split = widget.splitById[b.productId];
            return split == null
                ? b.quantityOnHand
                : split.warehouseQty + split.custodyQty;
          },
          cell: (BuildContext context, InventoryBalance b) {
            final StockValuationItem? split = widget.splitById[b.productId];
            return Text(
              AppFormatters.quantity(split == null
                  ? b.quantityOnHand
                  : split.warehouseQty + split.custodyQty),
              style: deskText(size: Desk.fontSize, weight: FontWeight.w700, tabular: true),
            );
          },
        ),
        DesktopDataColumn<InventoryBalance>(
          label: 'التكلفة',
          width: 92,
          align: TextAlign.end,
          sortValue: (InventoryBalance b) => b.averageCost,
          cell: (BuildContext context, InventoryBalance b) => Text(
            AppFormatters.money(b.averageCost),
            style: deskText(size: Desk.fontSize, tabular: true),
          ),
        ),
        DesktopDataColumn<InventoryBalance>(
          label: 'قيمة المخزون',
          width: 100,
          align: TextAlign.end,
          sortValue: (InventoryBalance b) =>
              b.quantityOnHand * b.averageCost,
          cell: (BuildContext context, InventoryBalance b) => DeskMoneyText(
            AppFormatters.money(b.quantityOnHand * b.averageCost),
          ),
        ),
        DesktopDataColumn<InventoryBalance>(
          label: 'آخر حركة',
          width: 92,
          align: TextAlign.end,
          sortValue: (InventoryBalance b) =>
              b.lastMovementAt ?? b.updatedAt,
          cell: (BuildContext context, InventoryBalance b) {
            final DateTime? at = b.lastMovementAt;
            return Text(
              at == null ? '—' : AppFormatters.date(at),
              style: deskText(size: Desk.smallFontSize, color: DeskColors.neutral),
            );
          },
        ),
        DesktopDataColumn<InventoryBalance>(
          label: 'الحالة',
          width: 74,
          align: TextAlign.end,
          sortValue: (InventoryBalance b) => b.quantityOnHand,
          cell: (BuildContext context, InventoryBalance b) =>
              _statusBadge(b),
        ),
      ];

  Widget _statusBadge(InventoryBalance balance) {
    final double quantity = balance.quantityOnHand;
    if (quantity <= 0) {
      return const DeskBadge(
        label: 'نفد',
        foreground: DeskColors.danger,
        background: DeskColors.dangerBg,
      );
    }
    if (_isLowStock(
      balance,
      widget.productsById[balance.productId]?.minStock,
    )) {
      return const DeskBadge(
        label: 'نواقص',
        foreground: DeskColors.warning,
        background: DeskColors.warningBg,
      );
    }
    return const DeskBadge(
      label: 'متاح',
      foreground: DeskColors.success,
      background: DeskColors.successBg,
    );
  }

  Future<void> _refresh() async {
    await widget.onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    final List<InventoryBalance> rows = _filtered;
    double value = 0;
    for (final InventoryBalance balance in widget.balances) {
      value += balance.quantityOnHand * balance.averageCost;
    }

    return DeskShortcuts(
      onSearch: _searchFocus.requestFocus,
      onFilter: () => setState(() {
        _status = switch (_status) {
          'all' => 'low',
          'low' => 'out',
          _ => 'all',
        };
      }),
      onRefresh: _refresh,
      onOpen: () {
        final InventoryBalance? row = _selected;
        if (row != null) widget.onMovements(row.productId);
      },
      onEscape: () {
        if (_search.text.isNotEmpty) {
          _search.clear();
          setState(() => _query = '');
        } else {
          setState(() => _selectedId = null);
        }
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Desk.pagePadding,
          Desk.gap,
          Desk.pagePadding,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DeskPageBar(
              title: 'مخزون الفرع',
              subtitle: '${rows.length} من ${widget.balances.length} صنف',
              chips: <Widget>[
                DeskTopChip(
                  icon: Icons.storefront_outlined,
                  label: 'الفرع',
                  value: widget.branchName,
                ),
              ],
              actions: <Widget>[
                DeskIconAction(
                  icon: Icons.request_quote_outlined,
                  tooltip: 'عرض أسعار',
                  label: 'عرض أسعار',
                  onPressed: widget.onQuote,
                ),
                DeskIconAction(
                  icon: Icons.fact_check_outlined,
                  tooltip: 'جلسات الجرد',
                  label: 'الجرد',
                  onPressed: widget.onStockCount,
                ),
                if (widget.canAdjust)
                  DeskIconAction(
                    icon: Icons.swap_horiz,
                    tooltip: 'تحويل بين المخازن',
                    label: 'تحويل',
                    onPressed: widget.onTransfer,
                  ),
              ],
            ),
            const SizedBox(height: Desk.gap),
            DeskFilterBar(
              children: <Widget>[
                DesktopSearchBox(
                  controller: _search,
                  focusNode: _searchFocus,
                  hint: 'ابحث بالاسم أو SKU أو الباركود',
                  width: 260,
                  onChanged: (String value) => setState(() => _query = value),
                ),
                DeskSegmented<String>(
                  value: _status,
                  onSelected: (String value) => setState(() => _status = value),
                  options: const <(String, String)>[
                    ('all', 'الكل'),
                    ('low', 'نواقص'),
                    ('out', 'نفد'),
                  ],
                ),
                const Spacer(),
                DeskIconAction(
                  icon: Icons.refresh,
                  tooltip: 'تحديث (F5)',
                  label: 'تحديث',
                  onPressed: _refresh,
                ),
              ],
            ),
            const SizedBox(height: Desk.gap),
            // «نواقص» و«نفد» من نفس مصدر تقرير المخزون المنخفض (`min_stock`
            // بتاع كل صنف) — مش من رقم ثابت في الشاشة، عشان الأرقام هنا
            // تطابق التقرير وكارت الداشبورد.
            Consumer(
              builder: (BuildContext context, WidgetRef ref, Widget? _) {
                final AsyncValue<List<LowStockItem>> lowAsync =
                    ref.watch(lowStockProvider);
                final List<LowStockItem> lowItems =
                    lowAsync.valueOrNull ?? const <LowStockItem>[];
                // «نفد» من القايمة الكاملة اللي الجدول بيعرضها، مش من
                // التقرير: التقرير بيرجّع الأصناف اللي تحت حد أدنى مسجّل بس،
                // فكان بيقول 0 والصفوف بتقول «نفد».
                final int out = widget.balances
                    .where((InventoryBalance b) => b.quantityOnHand <= 0)
                    .length;
                final int low = lowItems
                    .where((LowStockItem i) => !i.isOutOfStock)
                    .length;
                // «مش معروف» مش صفر: التقرير لو لسه بيحمّل أو فشل، الشريط
                // بيعرض «—» بدل ما يقول صفر ويبقى كدّاب.
                final bool known = lowAsync.hasValue;
                return DesktopKpiStrip(
                  items: <DeskKpi>[
                    DeskKpi('أصناف',
                      AppFormatters.integer(widget.balances.length),
                      icon: Icons.inventory_2_outlined,
                    ),
                    DeskKpi('قيمة المخزون', AppFormatters.money(value),
                      icon: Icons.payments_outlined,
                    ),
                    DeskKpi('نواقص', known ? AppFormatters.integer(low) : '—',
                      color: DeskColors.warning,
                      icon: Icons.trending_down,
                    ),
                    DeskKpi('نفد', AppFormatters.integer(out),
                      color: DeskColors.danger,
                      icon: Icons.block,
                    ),
                  ],
                );
              },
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
                      child: DesktopDataTable<InventoryBalance>(
                        rows: rows,
                        columns: _columns,
                        rowKey: (InventoryBalance b) => b.id,
                        selectedKey: _selectedKey,
                        onSelect: (String key) =>
                            setState(() => _selectedId = key),
                        onOpen: (String key) {
                          setState(() => _selectedId = key);
                          for (final InventoryBalance row in rows) {
                            if (row.id == key) {
                              widget.onMovements(row.productId);
                              break;
                            }
                          }
                        },
                        onEscape: () => setState(() => _selectedId = null),
                        empty: const DeskErrorState(
                          icon: Icons.search_off_outlined,
                          title: 'لا نتائج',
                          message: 'مفيش صنف مطابق للبحث أو الفلتر.',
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
                ('F3', 'فلتر'),
                ('F5', 'تحديث'),
                ('↑↓', 'تنقّل'),
                ('Enter', 'حركات الصنف'),
                ('Esc', 'رجوع'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail() {
    final InventoryBalance? balance = _selected;
    if (balance == null) {
      return const DeskSidePanel(
        title: 'تفاصيل الصنف',
        empty: DeskErrorState(
          icon: Icons.touch_app_outlined,
          title: 'اختر صنف',
          message: 'اختار صف من الجدول تشوف رصيده وحركاته.',
        ),
      );
    }
    final Product? product = widget.productsById[balance.productId];
    final String? unitName = product == null
        ? null
        : widget.unitNames[product.defaultUnitId];
    final String? categoryName = product?.categoryId == null
        ? null
        : widget.categoryNames[product!.categoryId];

    return DeskSidePanel(
      title: product?.name ?? 'منتج محذوف',
      subtitle: <String?>[
        if (product != null && product.hasSku) 'SKU ${product.sku}',
        if (product != null && product.hasBarcode) product.barcode,
      ].whereType<String>().join(' · '),
      badges: <Widget>[_statusBadge(balance)],
      actions: <Widget>[
        DeskIconAction(
          icon: Icons.history,
          tooltip: 'حركات الصنف',
          onPressed: () => widget.onMovements(balance.productId),
        ),
      ],
      children: <Widget>[
        DeskDetailRow(
          label: 'الرصيد الحالي',
          value: '${AppFormatters.quantity(balance.quantityOnHand)} '
              '${unitName ?? ''}',
          strong: true,
          divider: true,
        ),
        DeskDetailRow(
          label: 'متوسط التكلفة',
          value: AppFormatters.money(balance.averageCost),
          divider: true,
        ),
        DeskDetailRow(
          label: 'قيمة المخزون',
          value:
              AppFormatters.money(balance.quantityOnHand * balance.averageCost),
          strong: true,
          divider: true,
        ),
        if (product != null)
          DeskDetailRow(
            label: 'سعر البيع',
            value: AppFormatters.money(product.sellingPrice),
            divider: true,
          ),
        if (categoryName != null)
          DeskDetailRow(label: 'الفئة', value: categoryName, divider: true),
        if (unitName != null)
          DeskDetailRow(label: 'الوحدة', value: unitName, divider: true),
        DeskDetailRow(
          label: 'آخر حركة',
          value: balance.lastMovementAt == null
              ? '—'
              : AppFormatters.dateTime(balance.lastMovementAt!),
        ),
      ],
    );
  }
}

/// «نواقص» = صنف له حد أدنى متسجل (أكبر من صفر)، ورصيده أكبر من صفر
/// وأقل من أو يساوي الحد الأدنى.
bool _isLowStock(InventoryBalance balance, double? minStock) =>
    minStock != null &&
    minStock > 0 &&
    balance.quantityOnHand > 0 &&
    balance.quantityOnHand <= minStock;
