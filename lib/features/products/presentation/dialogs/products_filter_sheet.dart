// lib/features/products/presentation/dialogs/products_filter_sheet.dart

import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_button.dart';
import '../../domain/entities/category.dart';
import '../../domain/repositories/product_repository.dart';
import '../providers/product_providers.dart';

/// شيت فلتر المنتجات: الحالة + التصنيف + الترتيب.
///
/// صف الـchips اللي كان تحت البحث اتشال، وبقى زرار فلتر واحد جنب الخانة
/// بيفتح الشيت ده، وبيبان عليه عدد الفلاتر الشغّالة.
///
/// بيرجّع [ProductsFilter] بعد التطبيق، أو `null` لو المستخدم قفل الشيت.
Future<ProductsFilter?> showProductsFilterSheet({
  required BuildContext context,
  required ProductsFilter current,
  required List<ProductCategory> categories,
}) {
  return showModalBottomSheet<ProductsFilter>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (BuildContext sheetContext) => _ProductsFilterSheet(
      initial: current,
      categories: categories,
    ),
  );
}

class _ProductsFilterSheet extends StatefulWidget {
  const _ProductsFilterSheet({required this.initial, required this.categories});

  final ProductsFilter initial;
  final List<ProductCategory> categories;

  @override
  State<_ProductsFilterSheet> createState() => _ProductsFilterSheetState();
}

class _ProductsFilterSheetState extends State<_ProductsFilterSheet> {
  late ProductsFilter _draft = widget.initial;

  bool get _hasAny =>
      _draft.isActive != null ||
      _draft.categoryId != null ||
      _draft.sortField != ProductSortField.name ||
      !_draft.sortAscending;

  void _clearAll() {
    setState(() => _draft = _draft.copyWith(clearIsActive: true, clearCategory: true));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.filter_alt_outlined, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  'الفلاتر',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                if (_hasAny)
                  TextButton.icon(
                    onPressed: _clearAll,
                    icon: const Icon(Icons.clear_all, size: 18),
                    label: const Text('مسح الكل'),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            _sectionTitle(theme, 'الحالة'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _chip('الكل', _draft.isActive == null, () {
                  setState(() => _draft = _draft.copyWith(clearIsActive: true));
                }),
                _chip('نشط', _draft.isActive == true, () {
                  setState(() => _draft = _draft.copyWith(isActive: true));
                }),
                _chip('معطّل', _draft.isActive == false, () {
                  setState(() => _draft = _draft.copyWith(isActive: false));
                }),
              ],
            ),
            const SizedBox(height: 20),

            if (widget.categories.isNotEmpty) ...<Widget>[
              _sectionTitle(theme, 'التصنيف'),
              DropdownButtonFormField<String>(
                initialValue: _draft.categoryId ?? '',
                isExpanded: true,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: <DropdownMenuItem<String>>[
                  const DropdownMenuItem<String>(
                    value: '',
                    child: Text('كل التصنيفات'),
                  ),
                  for (final ProductCategory category in widget.categories)
                    DropdownMenuItem<String>(
                      value: category.id,
                      child: Text(category.name),
                    ),
                ],
                onChanged: (String? value) {
                  setState(() {
                    _draft = (value == null || value.isEmpty)
                        ? _draft.copyWith(clearCategory: true)
                        : _draft.copyWith(categoryId: value);
                  });
                },
              ),
              const SizedBox(height: 20),
            ],

            _sectionTitle(theme, 'الترتيب'),
            DropdownButtonFormField<ProductSortField>(
              initialValue: _draft.sortField,
              isExpanded: true,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: <DropdownMenuItem<ProductSortField>>[
                for (final ProductSortField field in ProductSortField.values)
                  DropdownMenuItem<ProductSortField>(
                    value: field,
                    child: Text(_sortLabel(field)),
                  ),
              ],
              onChanged: (ProductSortField? value) {
                if (value == null) return;
                setState(() {
                  _draft = _draft.copyWith(sortField: value);
                });
              },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: <Widget>[
                _chip('تصاعدي', _draft.sortAscending, () {
                  setState(() => _draft = _draft.copyWith(sortAscending: true));
                }),
                _chip('تنازلي', !_draft.sortAscending, () {
                  setState(() => _draft = _draft.copyWith(sortAscending: false));
                }),
              ],
            ),
            const SizedBox(height: 20),

            Row(
              children: <Widget>[
                Expanded(
                  child: AppButton(
                    label: 'إلغاء',
                    variant: AppButtonVariant.text,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: AppButton(
                    label: 'تطبيق',
                    icon: Icons.check,
                    onPressed: () => Navigator.of(context).pop(_draft),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        visualDensity: VisualDensity.compact,
      );

  static String _sortLabel(ProductSortField field) {
    switch (field) {
      case ProductSortField.name:
        return 'الاسم';
      case ProductSortField.sellingPrice:
        return 'سعر البيع';
      case ProductSortField.costPrice:
        return 'التكلفة';
      case ProductSortField.createdAt:
        return 'تاريخ الإضافة';
    }
  }
}
