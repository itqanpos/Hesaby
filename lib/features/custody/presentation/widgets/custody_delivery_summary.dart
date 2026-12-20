// lib/features/custody/presentation/widgets/custody_delivery_summary.dart

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/arabic_count.dart';
import '../../domain/entities/stock_item.dart';
import '../../../../shared/widgets/quantity_field.dart';

/// شريط الملخص المقفول: سطر واحد ثابت تحت اللستة.
///
/// الملخص القديم كان بيكبر مع كل صنف لحد ما ياكل الشاشة (19 صنف = قايمة
/// أصناف في شريط صغير). الشريط ده ارتفاعه ثابت مهما كان عدد الأصناف،
/// والملخص الكامل بقى في شيت بيتفتح بالضغط عليه.
///
/// كل لون ومقاس هنا من توكنز `AppColors`/`TextTheme` — مفيش رقم مكتوب
/// بالإيد (بوابة التصميم في الـCI بتمنع ده).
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
    final ThemeData theme = Theme.of(context);
    final bool hasLines = lines > 0;
    return Material(
      color: AppColors.surface,
      child: InkWell(
        onTap: hasLines ? onTap : null,
        child: Container(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.cardBorder)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.s12,
                AppSpacing.s12,
                AppSpacing.s8,
                AppSpacing.s12,
              ),
              child: Row(
                children: <Widget>[
                  if (hasLines)
                    const Icon(
                      Icons.keyboard_arrow_up,
                      size: AppSpacing.s20,
                      color: AppColors.tealAction,
                    ),
                  const SizedBox(width: AppSpacing.s4),
                  Expanded(
                    child: Text(
                      '${arabicCount(lines, ArabicNoun.product)} · '
                      '${arabicQuantity(units, ArabicNoun.unit)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight:
                            hasLines ? FontWeight.w800 : FontWeight.w500,
                        color: hasLines ? AppColors.ink : AppColors.meta,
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
    final ThemeData theme = Theme.of(context);
    final double units = chosen.fold<double>(
        0, (double s, WarehouseStockItem i) => s + (quantities[i.productId] ?? 0));

    final Widget list = chosen.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s16),
            child: Text(
              'لسه مفيش أصناف متحددة',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.meta),
            ),
          )
        : ListView.separated(
            shrinkWrap: !embedded,
            padding: EdgeInsets.zero,
            itemCount: chosen.length,
            separatorBuilder: (_, __) =>
                const Divider(height: 1, color: AppColors.cardBorder),
            itemBuilder: (BuildContext _, int i) {
              final WarehouseStockItem item = chosen[i];
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s4,
                  vertical: AppSpacing.s4,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        item.productName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    if ((item.unitName ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: AppSpacing.s8,
                        ),
                        child: Text(
                          item.unitName!,
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: AppColors.meta),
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
                      icon: const Icon(
                        Icons.delete_outline,
                        color: AppColors.meta,
                      ),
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
        if (!embedded)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s8),
            child: Center(
              child: Container(
                width: AppColors.sizeActionButton,
                height: AppSpacing.s4,
                decoration: BoxDecoration(
                  color: AppColors.cardBorder,
                  borderRadius: BorderRadius.circular(AppSpacing.s2),
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.s12,
            AppSpacing.s8,
            AppSpacing.s12,
            AppSpacing.s4,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'ملخص التسليم',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${arabicCount(chosen.length, ArabicNoun.product)} · '
                '${arabicQuantity(units, ArabicNoun.unit)}',
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: AppColors.meta),
              ),
              if (!embedded)
                IconButton(
                  tooltip: 'قفل',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.keyboard_arrow_down),
                ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.cardBorder),
        if (embedded)
          Expanded(child: list)
        else
          Flexible(child: list),
        const Divider(height: 1, color: AppColors.cardBorder),
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.s12,
            AppSpacing.s8,
            AppSpacing.s12,
            AppSpacing.s8 + MediaQuery.viewInsetsOf(context).bottom,
          ),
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
                    borderRadius: BorderRadius.circular(AppColors.radiusIconBox),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.s8),
              FilledButton.icon(
                onPressed: chosen.isEmpty || submitting ? null : onSubmit,
                icon: submitting
                    ? const SizedBox(
                        width: AppSpacing.s16,
                        height: AppSpacing.s16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.local_shipping_outlined,
                        size: AppSpacing.s18),
                label: Text(
                  isAssign
                      ? 'تسليم ${arabicCount(chosen.length, ArabicNoun.product)} للمندوب'
                      : 'استرجاع ${arabicCount(chosen.length, ArabicNoun.product)} من المندوب',
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.tealAction,
                  minimumSize: const Size(0, AppColors.sizeActionButton + 8),
                  shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(AppColors.radiusActionButton),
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
