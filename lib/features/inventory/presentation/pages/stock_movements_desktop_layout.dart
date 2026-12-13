// lib/features/inventory/presentation/pages/stock_movements_desktop_layout.dart

import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_chrome.dart';
import '../../../../shared/desktop/desktop_controls.dart';
import '../../../../shared/desktop/desktop_table.dart';
import '../../../../shared/desktop/desktop_tokens.dart';
import '../../../products/domain/entities/product.dart';
import '../../domain/entities/stock_movement.dart';

/// سجل الحركات على الديسكتوب: جدول كثيف بالحركات ولوحة تفاصيل جنبه.
///
/// مفيش طباعة هنا — الطباعة هتتضاف بعد ما الشكل يخلص.
class StockMovementsDesktopLayout extends StatefulWidget {
  const StockMovementsDesktopLayout({
    super.key,
    required this.branchName,
    required this.movements,
    required this.productsById,
    required this.onRefresh,
    this.productFilterName,
  });

  final String branchName;
  final List<StockMovement> movements;
  final Map<String, Product> productsById;
  final Future<void> Function() onRefresh;
  final String? productFilterName;

  @override
  State<StockMovementsDesktopLayout> createState() =>
      _StockMovementsDesktopLayoutState();
}

class _StockMovementsDesktopLayoutState
    extends State<StockMovementsDesktopLayout> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';
  String _direction = 'all';
  String? _selectedId;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  static String _typeLabel(String type) => switch (type) {
        StockMovementType.adjustmentIn => 'تسوية إدخال',
        StockMovementType.adjustmentOut => 'تسوية إخراج',
        StockMovementType.purchaseIn => 'شراء',
        StockMovementType.saleOut => 'بيع',
        StockMovementType.transferIn => 'تحويل وارد',
        StockMovementType.transferOut => 'تحويل صادر',
        StockMovementType.returnIn => 'مرتجع وارد',
        StockMovementType.returnOut => 'مرتجع صادر',
        StockMovementType.openingBalance => 'رصيد افتتاحي',
        _ => 'حركة',
      };

  List<StockMovement> get _filtered {
    final String query = _query.trim().toLowerCase();
    final List<StockMovement> rows = widget.movements
        .where((StockMovement movement) {
      if (_direction == 'in' && !movement.isIncrease) return false;
      if (_direction == 'out' && !movement.isDecrease) return false;
      if (query.isEmpty) return true;
      final String name =
          widget.productsById[movement.productId]?.name.toLowerCase() ?? '';
      final String type = _typeLabel(movement.movementType).toLowerCase();
      final String notes = (movement.notes ?? '').toLowerCase();
      return name.contains(query) ||
          type.contains(query) ||
          notes.contains(query);
    }).toList(growable: true);
    rows.sort((StockMovement a, StockMovement b) =>
        b.createdAt.compareTo(a.createdAt));
    return rows;
  }

  StockMovement? get _selected {
    final List<StockMovement> rows = _filtered;
    if (rows.isEmpty) return null;
    for (final StockMovement row in rows) {
      if (row.id == _selectedId) return row;
    }
    return rows.first;
  }

  List<DeskColumn<StockMovement>> get _columns =>
      <DeskColumn<StockMovement>>[
        DeskColumn<StockMovement>(
          label: 'التاريخ',
          width: 150,
          align: AlignmentDirectional.centerEnd,
          sortValue: (StockMovement m) => m.createdAt,
          cell: (BuildContext context, StockMovement m) => Text(
            AppFormatters.dateTime(m.createdAt),
            style: DeskTokens.cell,
          ),
        ),
        DeskColumn<StockMovement>(
          label: 'الصنف',
          flex: 5,
          sortValue: (StockMovement m) =>
              widget.productsById[m.productId]?.name ?? '',
          cell: (BuildContext context, StockMovement m) => Text(
            widget.productsById[m.productId]?.name ?? 'منتج محذوف',
            style: DeskTokens.cellStrong,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DeskColumn<StockMovement>(
          label: 'النوع',
          width: 96,
          sortValue: (StockMovement m) => m.movementType,
          cell: (BuildContext context, StockMovement m) => DeskBadge(
            label: _typeLabel(m.movementType),
            color: m.isIncrease ? DeskTokens.green : DeskTokens.red,
            background:
                m.isIncrease ? DeskTokens.greenSoft : DeskTokens.redSoft,
          ),
        ),
        DeskColumn<StockMovement>(
          label: 'الكمية',
          width: 82,
          align: AlignmentDirectional.centerEnd,
          sortValue: (StockMovement m) => m.quantity,
          cell: (BuildContext context, StockMovement m) => Text(
            '${m.isIncrease ? '+' : '−'}${AppFormatters.quantity(m.absoluteQuantity)}',
            style: DeskTokens.cellStrong.copyWith(
              color: m.isIncrease ? DeskTokens.green : DeskTokens.red,
            ),
          ),
        ),
        DeskColumn<StockMovement>(
          label: 'تكلفة الوحدة',
          width: 96,
          align: AlignmentDirectional.centerEnd,
          sortValue: (StockMovement m) => m.unitCost ?? 0,
          cell: (BuildContext context, StockMovement m) => Text(
            m.hasUnitCost ? AppFormatters.money(m.unitCost!) : '—',
            style: DeskTokens.cell,
          ),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final List<StockMovement> rows = _filtered;
    double inQty = 0;
    double outQty = 0;
    for (final StockMovement movement in widget.movements) {
      if (movement.isIncrease) {
        inQty += movement.absoluteQuantity;
      } else {
        outQty += movement.absoluteQuantity;
      }
    }

    return DeskShortcuts(
      onSearch: _searchFocus.requestFocus,
      onFilter: () => setState(() {
        _direction = switch (_direction) {
          'all' => 'in',
          'in' => 'out',
          _ => 'all',
        };
      }),
      onRefresh: widget.onRefresh,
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
          DeskTokens.pagePadding,
          DeskTokens.gap,
          DeskTokens.pagePadding,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DeskTopBar(
              title: 'سجل الحركات',
              subtitle: '${rows.length} من ${widget.movements.length} حركة',
              chips: <Widget>[
                DeskTopChip(
                  icon: Icons.storefront_outlined,
                  label: 'الفرع',
                  value: widget.branchName,
                ),
                if (widget.productFilterName != null)
                  DeskTopChip(
                    icon: Icons.inventory_2_outlined,
                    label: 'صنف',
                    value: widget.productFilterName,
                    color: DeskTokens.brand,
                  ),
              ],
            ),
            const SizedBox(height: DeskTokens.gap),
            DeskFilterBar(
              children: <Widget>[
                DeskSearchField(
                  controller: _search,
                  focusNode: _searchFocus,
                  hint: 'ابحث بالصنف أو النوع أو الملاحظات',
                  width: 280,
                  onChanged: (String value) => setState(() => _query = value),
                ),
                DeskSegmented<String>(
                  value: _direction,
                  onSelected: (String value) =>
                      setState(() => _direction = value),
                  options: const <DeskOption<String>>[
                    DeskOption<String>(value: 'all', label: 'الكل'),
                    DeskOption<String>(value: 'in', label: 'وارد'),
                    DeskOption<String>(value: 'out', label: 'صادر'),
                  ],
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
                  label: 'حركات',
                  value: AppFormatters.integer(widget.movements.length),
                  icon: Icons.history,
                ),
                DeskKpi(
                  label: 'وارد',
                  value: AppFormatters.quantity(inQty),
                  color: DeskTokens.green,
                  icon: Icons.south_west,
                ),
                DeskKpi(
                  label: 'صادر',
                  value: AppFormatters.quantity(outQty),
                  color: DeskTokens.red,
                  icon: Icons.north_east,
                ),
                DeskKpi(
                  label: 'الصافي',
                  value: AppFormatters.quantity(inQty - outQty),
                  color: DeskTokens.blue,
                  icon: Icons.balance,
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
                      child: DeskTable<StockMovement>(
                        rows: rows,
                        columns: _columns,
                        rowKey: (StockMovement m) => m.id,
                        selectedKey: _selected?.id,
                        onSelect: (String key) =>
                            setState(() => _selectedId = key),
                        onOpen: (String key) =>
                            setState(() => _selectedId = key),
                        onEscape: () => setState(() => _selectedId = null),
                        initialSortColumn: 0,
                        initialSortAscending: false,
                        empty: const DeskMessage(
                          icon: Icons.history,
                          title: 'لا توجد حركات',
                          message: 'مفيش حركة مخزون مطابقة للبحث أو الفلتر.',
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
                DeskKeyHint('F3', 'فلتر وارد/صادر'),
                DeskKeyHint('F5', 'تحديث'),
                DeskKeyHint('↑↓', 'تنقّل'),
                DeskKeyHint('Esc', 'رجوع'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail() {
    final StockMovement? movement = _selected;
    if (movement == null) {
      return const DeskDetailPanel(
        title: 'تفاصيل الحركة',
        empty: DeskMessage(
          icon: Icons.touch_app_outlined,
          title: 'اختر حركة',
          message: 'اختار صف من الجدول تشوف تفاصيله.',
        ),
      );
    }
    final Product? product = widget.productsById[movement.productId];

    return DeskDetailPanel(
      title: _typeLabel(movement.movementType),
      subtitle: AppFormatters.dateTime(movement.createdAt),
      badges: <Widget>[
        DeskBadge(
          label: movement.isIncrease ? 'وارد' : 'صادر',
          color: movement.isIncrease ? DeskTokens.green : DeskTokens.red,
          background:
              movement.isIncrease ? DeskTokens.greenSoft : DeskTokens.redSoft,
        ),
      ],
      children: <Widget>[
        DeskDetailRow(
          label: 'الصنف',
          value: product?.name ?? 'منتج محذوف',
          strong: true,
          divider: true,
        ),
        DeskDetailRow(
          label: 'الكمية',
          value:
              '${movement.isIncrease ? '+' : '−'}${AppFormatters.quantity(movement.absoluteQuantity)}',
          strong: true,
          color: movement.isIncrease ? DeskTokens.green : DeskTokens.red,
          divider: true,
        ),
        if (movement.hasUnitCost)
          DeskDetailRow(
            label: 'تكلفة الوحدة',
            value: AppFormatters.money(movement.unitCost!),
            divider: true,
          ),
        if (movement.hasUnitCost)
          DeskDetailRow(
            label: 'إجمالي التكلفة',
            value: AppFormatters.money(
              movement.unitCost! * movement.absoluteQuantity,
            ),
            strong: true,
            divider: true,
          ),
        if (movement.hasReference)
          DeskDetailRow(
            label: 'المرجع',
            value: '${movement.referenceType} · ${movement.referenceId}',
            divider: true,
          ),
        DeskDetailRow(
          label: 'ملاحظات',
          value: movement.hasNotes ? movement.notes!.trim() : '—',
        ),
      ],
    );
  }
}
