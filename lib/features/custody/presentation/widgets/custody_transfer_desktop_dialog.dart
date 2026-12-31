// lib/features/custody/presentation/widgets/custody_transfer_desktop_dialog.dart
//
// تحويل عهدة على الديسكتوب: نافذة واحدة بدل 3 خطوات (اختيار مندوب ← اتجاه ←
// صفحة تسليم). المندوبين على اليمين، وجدول أصناف المخزن بالكميات جنبهم،
// والاتجاه (تسليم/استرجاع) فوق في نفس النافذة.
//
// نفس المنطق المستخدم في مسار الموبايل: التسليم بيمشي من مخزن الفرع الرئيسي،
// والاسترجاع من مخزن المندوب نفسه، والحركة بتتسجل بـ`transferStock`.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/widgets/quantity_field.dart';
import '../../domain/entities/custody_dashboard.dart';
import '../../domain/entities/stock_item.dart';
import '../providers/custody_providers.dart';

/// بيفتح نافذة تحويل العهدة على الديسكتوب. بترجع `true` لو اتحوّل حاجة.
Future<bool?> showCustodyTransferDesktopDialog({
  required BuildContext context,
  required List<CustodyRepSummary> reps,
  required String mainWarehouseId,
  String? initialRepId,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext dialogContext) => CustodyTransferDesktopDialog(
      reps: reps,
      mainWarehouseId: mainWarehouseId,
      initialRepId: initialRepId,
    ),
  );
}

class CustodyTransferDesktopDialog extends ConsumerStatefulWidget {
  const CustodyTransferDesktopDialog({
    super.key,
    required this.reps,
    required this.mainWarehouseId,
    this.initialRepId,
  });

  final List<CustodyRepSummary> reps;
  final String mainWarehouseId;
  final String? initialRepId;

  @override
  ConsumerState<CustodyTransferDesktopDialog> createState() =>
      _CustodyTransferDesktopDialogState();
}

class _CustodyTransferDesktopDialogState
    extends ConsumerState<CustodyTransferDesktopDialog> {
  // مقاسات النافذة — أرقام في مكان واحد بدل ما تتكرر في الشجرة.
  static const double _maxWidth = 1040;
  static const double _maxHeight = 700;
  static const double _repsPaneWidth = 300;
  static const double _rowHeight = 38;
  static const double _headerHeight = 30;

  final TextEditingController _repSearch = TextEditingController();
  final TextEditingController _itemSearch = TextEditingController();

  String? _repId;
  String _direction = 'assign';
  String _repQuery = '';
  String _itemQuery = '';
  bool _submitting = false;
  final Map<String, double> _quantities = <String, double>{};

  @override
  void initState() {
    super.initState();
    _repId = widget.initialRepId;
  }

  @override
  void dispose() {
    _repSearch.dispose();
    _itemSearch.dispose();
    super.dispose();
  }

  bool get _isAssign => _direction == 'assign';

  CustodyRepSummary? get _rep {
    for (final CustodyRepSummary r in widget.reps) {
      if (r.salesRepId == _repId) return r;
    }
    return null;
  }

  /// مخزن المصدر: الفرع الرئيسي عند التسليم، ومخزن المندوب عند الاسترجاع.
  String? get _sourceWarehouseId =>
      _isAssign ? widget.mainWarehouseId : _rep?.warehouseId;

  int get _lines => _quantities.length;

  double get _units =>
      _quantities.values.fold<double>(0, (double s, double q) => s + q);

  void _selectRep(String id) {
    if (_repId == id) return;
    setState(() {
      _repId = id;
      _quantities.clear();
      _itemQuery = '';
      _itemSearch.clear();
    });
  }

  void _setDirection(String value) {
    if (_direction == value) return;
    setState(() {
      _direction = value;
      _quantities.clear();
    });
  }

  void _setQuantity(WarehouseStockItem item, double value) {
    if (value > item.quantityOnHand) {
      value = item.quantityOnHand;
    }
    setState(() {
      if (value <= 0) {
        _quantities.remove(item.productId);
      } else {
        _quantities[item.productId] = value;
      }
    });
  }

  Future<void> _submit() async {
    final String? repId = _repId;
    if (repId == null || _quantities.isEmpty || _submitting) return;
    setState(() => _submitting = true);
    try {
      await ref.read(custodyRepsProvider.notifier).transferStock(
            repId: repId,
            direction: _direction,
            items: _quantities.entries
                .map((MapEntry<String, double> e) => <String, Object?>{
                      'product_id': e.key,
                      'quantity': e.value,
                    })
                .toList(),
          );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذّر التحويل: $error')),
      );
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String? warehouseId = _sourceWarehouseId;

    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s32,
        vertical: AppSpacing.s24,
      ),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: _maxWidth,
          maxHeight: _maxHeight,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _header(theme),
            Divider(height: 1, color: theme.colorScheme.outlineVariant),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SizedBox(width: _repsPaneWidth, child: _repsPane(theme)),
                  VerticalDivider(
                    width: 1,
                    color: theme.colorScheme.outlineVariant,
                  ),
                  Expanded(child: _itemsPane(theme, warehouseId)),
                ],
              ),
            ),
            Divider(height: 1, color: theme.colorScheme.outlineVariant),
            _footer(theme),
          ],
        ),
      ),
    );
  }

  // ───────────────────────────── الهيدر ─────────────────────────────

  Widget _header(ThemeData theme) {
    final CustodyRepSummary? rep = _rep;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Desk.pagePadding,
        vertical: Desk.gap,
      ),
      child: Row(
        children: <Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'تحويل عهدة',
                style: deskText(
                  size: Desk.titleFontSize,
                  weight: FontWeight.w800,
                ),
              ),
              if (rep != null)
                Text(
                  '${rep.fullName} · عهدته ${AppFormatters.money(rep.stockValueCost)}'
                  ' · نقدية ${AppFormatters.money(rep.cashBalance)}',
                  style: deskText(
                    size: Desk.smallFontSize,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const Spacer(),
          DeskSegmented<String>(
            value: _direction,
            onSelected: _setDirection,
            options: const <(String, String)>[
              ('assign', 'تسليم للمندوب'),
              ('return', 'استرجاع من المندوب'),
            ],
          ),
          const SizedBox(width: Desk.gap),
          DeskIconButton(
            icon: Icons.close,
            tooltip: 'إغلاق',
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────── المندوبين ───────────────────────────

  Widget _repsPane(ThemeData theme) {
    final String needle = _repQuery.trim();
    final List<CustodyRepSummary> visible = needle.isEmpty
        ? widget.reps
        : widget.reps
            .where((CustodyRepSummary r) => r.fullName.contains(needle))
            .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Desk.pagePadding,
            Desk.gap,
            Desk.pagePadding,
            0,
          ),
          child: TextField(
            controller: _repSearch,
            onChanged: (String v) => setState(() => _repQuery = v),
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'ابحث باسم المندوب',
              prefixIcon: Icon(Icons.search, size: Desk.iconSizeSmall),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Desk.pagePadding,
            Desk.gap,
            Desk.pagePadding,
            Desk.gap,
          ),
          child: Text(
            'المندوبين · ${AppFormatters.integer(visible.length)}',
            style: deskText(
              size: Desk.smallFontSize,
              weight: FontWeight.w700,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: visible.length,
            itemBuilder: (BuildContext context, int index) {
              final CustodyRepSummary rep = visible[index];
              final bool selected = rep.salesRepId == _repId;
              return InkWell(
                onTap: () => _selectRep(rep.salesRepId),
                child: Container(
                  height: _rowHeight + Desk.gap,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Desk.pagePadding,
                  ),
                  color: selected
                      ? theme.colorScheme.primary.withValues(alpha: 0.08)
                      : null,
                  child: Row(
                    children: <Widget>[
                      Icon(
                        selected
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        size: Desk.iconSizeSmall,
                        color: selected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: Desk.gap),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              rep.fullName,
                              overflow: TextOverflow.ellipsis,
                              style: deskText(
                                size: Desk.fontSize,
                                weight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${AppFormatters.money(rep.stockValueCost)} عهدة'
                              ' · ${AppFormatters.money(rep.cashBalance)} نقدية',
                              overflow: TextOverflow.ellipsis,
                              style: deskText(
                                size: Desk.smallFontSize,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ──────────────────────────── الأصناف ────────────────────────────

  Widget _itemsPane(ThemeData theme, String? warehouseId) {
    if (_repId == null) {
      return Center(
        child: Text(
          'اختار مندوب من القايمة',
          style: deskText(
            size: Desk.fontSize,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    if (warehouseId == null) {
      return Center(
        child: Text(
          'المندوب مش مربوط بمخزن عهدة.',
          style: deskText(
            size: Desk.fontSize,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    final AsyncValue<List<WarehouseStockItem>> async =
        ref.watch(warehouseStockProvider(warehouseId));

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object e, StackTrace _) => Center(
        child: Text(
          'تعذّر تحميل أصناف المخزن.',
          style: deskText(size: Desk.fontSize),
        ),
      ),
      data: (List<WarehouseStockItem> all) {
        final String q = _itemQuery.trim().toLowerCase();
        final List<WarehouseStockItem> visible = q.isEmpty
            ? all
            : all
                .where((WarehouseStockItem i) =>
                    i.productName.toLowerCase().contains(q) ||
                    (i.sku ?? '').toLowerCase().contains(q))
                .toList(growable: false);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Desk.pagePadding,
                Desk.gap,
                Desk.pagePadding,
                Desk.gap,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _itemSearch,
                      onChanged: (String v) => setState(() => _itemQuery = v),
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: 'ابحث باسم الصنف أو الباركود',
                        prefixIcon:
                            Icon(Icons.search, size: Desk.iconSizeSmall),
                      ),
                    ),
                  ),
                  const SizedBox(width: Desk.gap),
                  DeskChip(
                    label: _isAssign
                        ? 'من مخزن الفرع'
                        : 'من مخزن ${_rep?.fullName ?? 'المندوب'}',
                    icon: Icons.warehouse_outlined,
                  ),
                ],
              ),
            ),
            Container(
              height: _headerHeight,
              padding: const EdgeInsets.symmetric(
                horizontal: Desk.pagePadding,
              ),
              color: theme.colorScheme.surfaceContainerHighest,
              child: Row(
                children: <Widget>[
                  Expanded(
                    flex: 5,
                    child: Text(
                      'الصنف',
                      style: deskText(
                        size: Desk.smallFontSize,
                        weight: FontWeight.w700,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'المتاح',
                      textAlign: TextAlign.end,
                      style: deskText(
                        size: Desk.smallFontSize,
                        weight: FontWeight.w700,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'الكمية',
                      textAlign: TextAlign.end,
                      style: deskText(
                        size: Desk.smallFontSize,
                        weight: FontWeight.w700,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: visible.isEmpty
                  ? Center(
                      child: Text(
                        'مفيش صنف بالاسم ده في المخزن.',
                        style: deskText(
                          size: Desk.fontSize,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: visible.length,
                      itemBuilder: (BuildContext context, int index) {
                        final WarehouseStockItem item = visible[index];
                        final double qty =
                            _quantities[item.productId] ?? 0;
                        return Container(
                          height: _rowHeight,
                          padding: const EdgeInsets.symmetric(
                            horizontal: Desk.pagePadding,
                          ),
                          decoration: BoxDecoration(
                            color: qty > 0
                                ? theme.colorScheme.primary
                                    .withValues(alpha: 0.06)
                                : null,
                            border: Border(
                              bottom: BorderSide(
                                color: theme.colorScheme.outlineVariant
                                    .withValues(alpha: 0.5),
                              ),
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                flex: 5,
                                child: Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        item.productName,
                                        overflow: TextOverflow.ellipsis,
                                        style: deskText(
                                          size: Desk.fontSize,
                                          weight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    if ((item.sku ?? '').isNotEmpty)
                                      Text(
                                        item.sku!,
                                        style: deskText(
                                          size: Desk.smallFontSize,
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  '${AppFormatters.quantity(item.quantityOnHand)}'
                                  ' ${item.unitName ?? ''}',
                                  textAlign: TextAlign.end,
                                  style: deskText(
                                    size: Desk.fontSize,
                                    tabular: true,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: QuantityField(
                                    value: qty,
                                    width: Desk.colQty - Desk.cellPadding,
                                    onChanged: (double v) =>
                                        _setQuantity(item, v),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  // ───────────────────────────── الفوتر ─────────────────────────────

  Widget _footer(ThemeData theme) {
    final CustodyRepSummary? rep = _rep;
    final bool canSubmit =
        !_submitting && rep != null && _lines > 0 && _sourceWarehouseId != null;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Desk.pagePadding,
        vertical: Desk.gap,
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.inventory_2_outlined,
            size: Desk.iconSizeSmall,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: Desk.hairGap + Desk.hairGap),
          Text(
            '${AppFormatters.integer(_lines)} صنف · '
            '${AppFormatters.quantity(_units)} وحدة',
            style: deskText(
              size: Desk.fontSize,
              weight: FontWeight.w700,
              tabular: true,
            ),
          ),
          const Spacer(),
          TextButton(
            onPressed: _submitting
                ? null
                : () => Navigator.of(context).pop(false),
            child: Text(
              'إلغاء',
              style: deskText(size: Desk.fontSize, weight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: Desk.gap),
          DeskPrimaryButton(
            label: _submitting
                ? 'جاري التحويل…'
                : (_isAssign ? 'تسليم العهدة' : 'استرجاع العهدة'),
            icon: _isAssign ? Icons.assignment_turned_in_outlined : Icons.undo,
            onPressed: canSubmit ? _submit : null,
          ),
        ],
      ),
    );
  }
}
