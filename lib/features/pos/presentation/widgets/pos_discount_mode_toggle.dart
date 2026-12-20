// lib/features/pos/presentation/widgets/pos_discount_mode_toggle.dart

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/pos_discount_input.dart';

/// شريحة `ج.م | %` جنب خانة الخصم في نقطة البيع.
///
/// الشكل المعتمد من محمد: الخلية المختارة أكسنت بنص أبيض 700، وغير المختارة
/// نص onSurfaceVariant على خلفية surface بحدود outlineVariant — كله من
/// التوكنز، مفيش hex جديد.
///
/// المقاسات: الموبايل خلية 40×32 (زي خانة `_DiscountField`)، والديسكتوب
/// 44×40 (زي خانة `_DiscountRow`).
class PosDiscountModeToggle extends StatelessWidget {
  const PosDiscountModeToggle({
    required this.mode,
    required this.onChanged,
    this.cellWidth = 40,
    this.height = 32,
    super.key,
  });

  final PosDiscountMode mode;
  final ValueChanged<PosDiscountMode> onChanged;
  final double cellWidth;
  final double height;

  static const double _radius = 8;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return SizedBox(
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_radius - 1),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _Cell(
                label: AppFormatters.showCurrencySymbol
                    ? AppFormatters.currencySymbol
                    : 'مبلغ',
                selected: mode == PosDiscountMode.amount,
                width: cellWidth,
                onTap: () => onChanged(PosDiscountMode.amount),
              ),
              Container(width: 1, color: scheme.outlineVariant),
              _Cell(
                label: '%',
                selected: mode == PosDiscountMode.percent,
                width: cellWidth,
                onTap: () => onChanged(PosDiscountMode.percent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.label,
    required this.selected,
    required this.width,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Material(
      color: selected ? AppColors.accent : AppColors.transparent,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: width,
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: selected ? AppColors.onBrand : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
