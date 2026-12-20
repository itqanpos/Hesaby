// lib/features/custody/presentation/widgets/custody_delivery_summary.dart

import 'package:flutter/material.dart';

import '../../../../core/utils/arabic_count.dart';
import '../../domain/entities/stock_item.dart';
import '../../../../shared/widgets/quantity_field.dart';

abstract final class _D {
  static const Color primary = Color(0xFF0B6B5C);
  static const Color border = Color(0xFFE3E6EC);
  static const Color text = Color(0xFF1A1D23);
  static const Color textSecondary = Color(0xFF6B7280);
}

/// شريط الملخص المقفول: سطر واحد ثابت تحت اللستة.
///
/// الملخص القديم كان بيكبر مع كل صنف لحد ما ياكل الشاشة (19 صنف = قايمة
/// أصناف في شريط صغير). الشريط ده ارتفاعه ثابت مهما كان عدد الأصناف،
/// والملخص الكامل بقى في شيت بيتفتح بالضغط عليه.
class CustodyDeliverySummaryBar extends StatelessWidget {
  const CustodyDeliverySummaryBar({
    super.key,
    required this.lines,
    required this.units,
    this.onTap,
  });

  final int lines;
  final double units;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool hasLines = lines > 0;
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: hasLines ? onTap : null,
        child: Container(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: _D.border)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(
                children: <Widget>[
                  if (hasLines)
                    const Icon(Icons.keyboard_arrow_up,
                        size: 20, color: _D.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      hasLines
                          ? '${arabicCount(lines, ArabicNoun.product)} · '
                              '${arabicQuantity(units, ArabicNoun.unit)}'
                          : 'لسه مفيش أصناف متحددة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: hasLines ? FontWeight.w800 : FontWeight.w500,
                        color: hasLines ? _D.text : _D.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// الملخص الكامل: بيتفتح كشيت من الشريط، وبيتحط كمان كبانل جانبي في
/// الويندوز ([embedded] = true).
///
/// اللستة هي اللي بتسكرول، والملاحظات وزرار التسليم ثابتين تحت جوه الشيت —
/// مش عايمين فوق اللستة.
class CustodyDeliverySummarySheet extends StatelessWidget {
  const CustodyDeliverySummarySheet({
    super.key,
    required this.chosen,
    required this.quantities,
    required this.onQuantityChanged,
    required this.onRemove,
    required this.notesController,
    required this.submitting,
    required this.isAssign,
    required this.onSubmit,
    this.embedded = false,
  });

  final List<WarehouseStockItem> chosen;
  final Map<String, double> quantities;
  final void Function(WarehouseStockItem item, double value) onQuantityChanged;
  final void Function(WarehouseStockItem item) onRemove;
  final TextEditingController notesController;
  final bool submitting;
  final bool isAssign;
  final VoidCallback onSubmit;

  /// في الويندوز: بيملا البانل الجانبي من غير مقبض ولا زرار قفل.
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final double units = chosen.fold<double>(
        0, (double s, WarehouseStockItem i) => s + (quantities[i.productId] ?? 0));
    final Widget list = chosen.isEmpty
        ? const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text(
              'لسه مفيش أصناف متحددة',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: _D.textSecondary),
            ),
          )
        : ListView.separated(
            shrinkWrap: !embedded,
            padding: EdgeInsets.zero,
            itemCount: chosen.length,
            separatorBuilder: (_, __) => const Divider(height: 1, color: _D.border),
            itemBuilder: (BuildContext _, int i) {
              final WarehouseStockItem item = chosen[i];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        item.productName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    if ((item.unitName ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: Text(
                          item.unitName!,
                          style: const TextStyle(
                              fontSize: 11, color: _D.textSecondary),
                        ),
                      ),
                    QuantityField(
                      value: quantities[item.productId] ?? 0,
                      onChanged: (double v) => onQuantityChanged(item, v),
                    ),
                    IconButton(
                      tooltip: 'حذف',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onRemove(item),
                      icon: const Icon(Icons.delete_outline,
                          size: 18, color: _D.textSecondary),
                    ),
                  ],
                ),
              );
            },
          );

    return Column(
      mainAxisSize: embedded ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (!embedded) const SizedBox(height: 8),
        if (!embedded)
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _D.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  'ملخص التسليم',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${arabicCount(chosen.length, ArabicNoun.product)} · '
                '${arabicQuantity(units, ArabicNoun.unit)}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _D.textSecondary,
                ),
              ),
              if (!embedded)
                IconButton(
                  tooltip: 'قفل',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.keyboard_arrow_down, size: 20),
                ),
            ],
          ),
        ),
        const Divider(height: 1, color: _D.border),
        if (embedded)
          Expanded(child: list)
        else
          Flexible(child: list),
        const Divider(height: 1, color: _D.border),
        Padding(
          padding: EdgeInsets.fromLTRB(
              14, 10, 14, 10 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                controller: notesController,
                enabled: !submitting,
                decoration: InputDecoration(
                  labelText: 'ملاحظات للمندوب (اختياري)',
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: chosen.isEmpty || submitting ? null : onSubmit,
                icon: submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.local_shipping_outlined, size: 18),
                label: Text(
                  isAssign
                      ? 'تسليم ${arabicCount(chosen.length, ArabicNoun.product)} للمندوب'
                      : 'استرجاع ${arabicCount(chosen.length, ArabicNoun.product)} من المندوب',
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: _D.primary,
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
