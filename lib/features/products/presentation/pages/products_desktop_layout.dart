// lib/features/products/presentation/pages/products_desktop_layout.dart

import 'package:flutter/material.dart';

import '../../../../shared/desktop/desktop_kit.dart';

import '../../../../core/utils/formatters.dart';
import '../../domain/entities/product.dart';
import '../../domain/repositories/product_repository.dart';
import '../providers/product_providers.dart';
import '../../../../app/theme/app_colors.dart';

/// المنتجات على الديسكتوب: جدول كثيف بالكتالوج ولوحة تفاصيل فيها كل
/// الإجراءات (تعديل، وحدات، تعطيل/تفعيل، حذف).
///
/// الترتيب والبحث والفلاتر على السيرفر زي الشاشة القديمة بالظبط.
class ProductsDesktopLayout extends StatefulWidget {
  const ProductsDesktopLayout({
    super.key,
    required this.products,
    required this.counts,
    required this.filter,
    required this.categories,
    required this.unitNames,
    required this.hasMore,
    required this.isLoadingMore,
    required this.onSearch,
    required this.onCategory,
    required this.onStatus,
    required this.onSort,
    required this.onRefresh,
    required this.onLoadMore,
    required this.onAdd,
    required this.onEdit,
    required this.onUnits,
    required this.onToggleActive,
    required this.onDelete,
    this.canWrite = true,
  });

  final List<Product> products;
  final ProductCounts counts;
  final ProductsFilter filter;
  final List<({String id, String name})> categories;
  final Map<String, String> unitNames;
  final bool hasMore;
  final bool isLoadingMore;
  final ValueChanged<String> onSearch;
  final ValueChanged<String?> onCategory;
  final ValueChanged<bool?> onStatus;
  final void Function(ProductSortField field, bool ascending) onSort;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onLoadMore;
  final VoidCallback onAdd;
  final ValueChanged<Product> onEdit;
  final ValueChanged<Product> onUnits;
  final ValueChanged<Product> onToggleActive;
  final ValueChanged<Product> onDelete;
  final bool canWrite;

  @override
  State<ProductsDesktopLayout> createState() => _ProductsDesktopLayoutState();
}

class _ProductsDesktopLayoutState extends State<ProductsDesktopLayout> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    _search.text = widget.filter.searchQuery;
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Product? get _selected {
    if (widget.products.isEmpty) return null;
    for (final Product product in widget.products) {
      if (product.id == _selectedId) return product;
    }
    return widget.products.first;
  }

  static const List<(ProductSortField, String)> _sortFields =
      <(ProductSortField, String)>[
    (ProductSortField.name, 'الاسم'),
    (ProductSortField.sellingPrice, 'سعر البيع'),
    (ProductSortField.createdAt, 'تاريخ الإضافة'),
  ];

  int get _sortColumn {
    final int index =
        _sortFields.indexWhere((f) => f.$1 == widget.filter.sortField);
    return index < 0 ? 0 : index;
  }

  DeskBadge _statusBadge(Product product) => product.isActive
      ? const DeskBadge(
          label: 'مفعّل',
          foreground: DeskColors.success,
          background: DeskColors.successBg,
        )
      : const DeskBadge(
          label: 'موقوف',
          foreground: DeskColors.neutral,
          background: Color(0xFFF3F6F5),
        );

  List<DesktopDataColumn<Product>> get _columns => <DesktopDataColumn<Product>>[
        DesktopDataColumn<Product>(
          label: 'الصنف',
          flex: 6,
          sortValue: (Product p) => p.name,
          cell: (BuildContext context, Product p) => Row(
            children: <Widget>[
              Flexible(
                child: Text(
                  p.name,
                  style: deskText(size: Desk.fontSize, weight: FontWeight.w700, tabular: true),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (p.hasSku) ...<Widget>[
                const SizedBox(width: AppSpacing.s6),
                Text(p.sku!, style: deskText(size: Desk.smallFontSize, color: DeskColors.neutral)),
              ],
            ],
          ),
        ),
        DesktopDataColumn<Product>(
          label: 'الفئة',
          flex: 3,
          cell: (BuildContext context, Product p) {
            final String? name = _categoryName(p.categoryId);
            return Text(
              name ?? '—',
              style: name == null ? deskText(size: Desk.fontSize, color: DeskColors.neutral) : deskText(size: Desk.fontSize, tabular: true),
              overflow: TextOverflow.ellipsis,
            );
          },
        ),
        DesktopDataColumn<Product>(
          label: 'الوحدة',
          width: 84,
          cell: (BuildContext context, Product p) => Text(
            widget.unitNames[p.defaultUnitId] ?? '—',
            style: deskText(size: Desk.fontSize, color: DeskColors.neutral),
          ),
        ),
        DesktopDataColumn<Product>(
          label: 'سعر البيع',
          width: 92,
          align: TextAlign.end,
          sortValue: (Product p) => p.sellingPrice,
          cell: (BuildContext context, Product p) => Text(
            AppFormatters.money(p.sellingPrice),
            style: deskText(size: Desk.fontSize, weight: FontWeight.w700, tabular: true),
          ),
        ),
        DesktopDataColumn<Product>(
          label: 'سعر الشراء',
          width: 92,
          align: TextAlign.end,
          sortValue: (Product p) => p.costPrice,
          cell: (BuildContext context, Product p) => Text(
            AppFormatters.money(p.costPrice),
            style: deskText(size: Desk.fontSize, tabular: true),
          ),
        ),
        DesktopDataColumn<Product>(
          label: 'الباركود',
          width: 116,
          cell: (BuildContext context, Product p) => Text(
            p.hasBarcode ? p.barcode! : '—',
            style: deskText(size: Desk.fontSize, color: DeskColors.neutral),
          ),
        ),
        DesktopDataColumn<Product>(
          label: 'الحالة',
          width: 74,
          cell: (BuildContext context, Product p) => _statusBadge(p),
        ),
      ];

  String? _categoryName(String? id) {
    if (id == null) return null;
    for (final ({String id, String name}) category in widget.categories) {
      if (category.id == id) return category.name;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final Product? selected = _selected;

    return DeskShortcuts(
      onSearch: _searchFocus.requestFocus,
      onFilter: () => widget.onStatus(switch (widget.filter.isActive) {
        null => true,
        true => false,
        _ => null,
      }),
      onRefresh: widget.onRefresh,
      onOpen: () {
        if (selected != null) widget.onEdit(selected);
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
              title: 'المنتجات',
              subtitle: '${widget.products.length} من ${widget.counts.total} صنف',
              actions: <Widget>[
                if (widget.canWrite)
                  DeskPrimaryButton(
                    label: 'صنف جديد',
                    icon: Icons.add,
                    onPressed: widget.onAdd,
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
                  width: 280,
                  onChanged: widget.onSearch,
                ),
                DeskSegmented<String>(
                  value: switch (widget.filter.isActive) {
                    null => 'all',
                    true => 'active',
                    _ => 'inactive',
                  },
                  onSelected: (String value) => widget.onStatus(switch (value) {
                    'active' => true,
                    'inactive' => false,
                    _ => null,
                  }),
                  options: const <(String, String)>[
                    ('all', 'الكل'),
                    ('active', 'مفعّل'),
                    ('inactive', 'موقوف'),
                  ],
                ),
                DeskSelect<String>(
                  label: 'الفئة',
                  valueLabel:
                      _categoryName(widget.filter.categoryId) ?? 'الكل',
                  icon: Icons.category_outlined,
                  options: <(String, String)>[
                    const ('', 'كل الفئات'),
                    for (final ({String id, String name}) category
                        in widget.categories)
                      (category.id, category.name),
                  ],
                  onSelected: (String value) =>
                      widget.onCategory(value.isEmpty ? null : value),
                ),
                const Spacer(),
                if (widget.hasMore)
                  DeskIconAction(
                    icon: Icons.expand_more,
                    tooltip: 'تحميل المزيد',
                    label: widget.isLoadingMore ? 'بيحمّل...' : 'المزيد',
                    onPressed: widget.isLoadingMore ? null : widget.onLoadMore,
                  ),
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
                DeskKpi('أصناف', AppFormatters.integer(widget.counts.total),
                  icon: Icons.inventory_2_outlined,
                ),
                DeskKpi('مفعّل', AppFormatters.integer(widget.counts.active),
                  color: DeskColors.success,
                  icon: Icons.check_circle_outline,
                ),
                DeskKpi('موقوف', AppFormatters.integer(widget.counts.inactive),
                  color: DeskColors.neutral,
                  icon: Icons.pause_circle_outline,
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
                      child: DesktopDataTable<Product>(
                        rows: widget.products,
                        columns: _columns,
                        rowKey: (Product p) => p.id,
                        selectedKey: selected?.id,
                        onSelect: (String key) =>
                            setState(() => _selectedId = key),
                        onOpen: (String key) {
                          for (final Product product in widget.products) {
                            if (product.id == key) {
                              widget.onEdit(product);
                              break;
                            }
                          }
                        },
                        onEscape: () => setState(() => _selectedId = null),
                        sortKey: _sortFields[_sortColumn].$1.name,
                        sortAscending: widget.filter.sortAscending,
                        onSort: (String key, bool ascending) {
                          for (final (ProductSortField field, String _)
                              in _sortFields) {
                            if (field.name == key) {
                              widget.onSort(field, ascending);
                              return;
                            }
                          }
                        },
                        empty: const DeskErrorState(
                          icon: Icons.search_off_outlined,
                          title: 'لا نتائج',
                          message: 'مفيش صنف مطابق للبحث أو الفلتر.',
                        ),
                      ),
                    ),
                    _detail(selected),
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
                ('Enter', 'تعديل الصنف'),
                ('Esc', 'رجوع'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail(Product? product) {
    if (product == null) {
      return const DeskSidePanel(
        title: 'تفاصيل الصنف',
        empty: DeskErrorState(
          icon: Icons.touch_app_outlined,
          title: 'اختر صنف',
          message: 'اختار صف من الجدول تشوف تفاصيله وإجراءاته.',
        ),
      );
    }

    return DeskSidePanel(
      title: product.name,
      subtitle: <String?>[
        if (product.hasSku) 'SKU ${product.sku}',
        if (product.hasBarcode) product.barcode,
      ].whereType<String>().join(' · '),
      badges: <Widget>[
        _statusBadge(product),
        if (_categoryName(product.categoryId) != null)
          DeskBadge(
            label: _categoryName(product.categoryId)!,
            foreground: DeskColors.invoice,
            background: DeskColors.invoiceBg,
          ),
      ],
      actions: <Widget>[
        if (widget.canWrite)
          DeskIconAction(
            icon: Icons.edit_outlined,
            tooltip: 'تعديل الصنف',
            onPressed: () => widget.onEdit(product),
          ),
        if (widget.canWrite)
          DeskIconAction(
            icon: Icons.straighten,
            tooltip: 'وحدات الصنف',
            onPressed: () => widget.onUnits(product),
          ),
        if (widget.canWrite)
          DeskIconAction(
            icon: product.isActive
                ? Icons.pause_circle_outline
                : Icons.play_circle_outline,
            tooltip: product.isActive ? 'إيقاف الصنف' : 'تفعيل الصنف',
            onPressed: () => widget.onToggleActive(product),
          ),
        if (widget.canWrite)
          DeskIconAction(
            icon: Icons.delete_outline,
            tooltip: 'حذف الصنف',
            onPressed: () => widget.onDelete(product),
          ),
      ],
      children: <Widget>[
        DeskDetailRow(
          label: 'سعر البيع',
          value: AppFormatters.money(product.sellingPrice),
          strong: true,
          divider: true,
        ),
        DeskDetailRow(
          label: 'سعر الشراء',
          value: AppFormatters.money(product.costPrice),
          divider: true,
        ),
        if (product.hasMinSellingPrice)
          DeskDetailRow(
            label: 'أقل سعر بيع',
            value: AppFormatters.money(product.minSellingPrice!),
            divider: true,
          ),
        if (product.hasMaxSellingPrice)
          DeskDetailRow(
            label: 'أعلى سعر بيع',
            value: AppFormatters.money(product.maxSellingPrice!),
            divider: true,
          ),
        if (product.hasTaxRate)
          DeskDetailRow(
            label: 'الضريبة',
            value: AppFormatters.percent(product.taxRate!),
            divider: true,
          ),
        DeskDetailRow(
          label: 'الوحدة',
          value: widget.unitNames[product.defaultUnitId] ?? '—',
          divider: true,
        ),
        DeskDetailRow(
          label: 'تاريخ الإضافة',
          value: AppFormatters.date(product.createdAt),
          divider: true,
        ),
        if (product.hasDescription)
          DeskDetailRow(label: 'الوصف', value: product.description!),
      ],
    );
  }
}
