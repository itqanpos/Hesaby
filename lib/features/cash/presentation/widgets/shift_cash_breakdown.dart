// lib/features/cash/presentation/widgets/shift_cash_breakdown.dart

import 'package:flutter/material.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/shift_totals.dart';

/// تفصيل «صافي النقد» في الوردية: الافتتاحي، وكل بند حرّك الدرج، وصافي النقد،
/// والمتوقع.
///
/// نفس الأرقام اللي [`ShiftTotals`] بتحسبها من حركات الوردية — مفيش أي حساب
/// هنا، الشاشة بتعرض بس. البنود بتجمع على صافي النقد دايمًا (بنود المتوقع
/// بتظهر بعلامتها: داخل بموجب، خارج بسالب).
class ShiftCashBreakdown extends StatelessWidget {
  const ShiftCashBreakdown({
    super.key,
    required this.opening,
    required this.totals,
    required this.expected,
    this.dense = false,
    this.showExpected = true,
  });

  /// الافتتاحي اللي الوردية فتحت بيه.
  final double opening;

  final ShiftTotals totals;

  /// المتوقع (الافتتاحي + صافي النقد). بتحسبه الدالة المشتركة برّه.
  final double expected;

  /// نسخة أضيق للوحة الديسكتوب.
  final bool dense;

  /// الشاشة اللي بتطبع «المتوقع» في سطر مستقل بعد التفصيل (تقرير الوردية)
  /// بتقفل السطر هنا عشان الرقم ما يتكررش مرتين ورا بعض.
  final bool showExpected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double rowGap = dense ? 4 : 7;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _BreakdownRow(
          label: 'الافتتاحي',
          amount: opening,
          dense: dense,
        ),
        SizedBox(height: rowGap),
        for (final ShiftCashLine line in totals.cashLines) ...<Widget>[
          _BreakdownRow(
            label: line.label,
            amount: line.signedAmount,
            dense: dense,
          ),
          SizedBox(height: rowGap),
        ],
        _BreakdownRow(
          label: 'صافي النقد',
          amount: totals.netCash,
          dense: dense,
          strong: true,
          background: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        ),
        if (showExpected) ...<Widget>[
          SizedBox(height: rowGap),
          _BreakdownRow(
            label: 'المتوقع',
            amount: expected,
            dense: dense,
            strong: true,
            background: scheme.primaryContainer.withValues(alpha: 0.35),
          ),
        ],
      ],
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.label,
    required this.amount,
    required this.dense,
    this.strong = false,
    this.background,
  });

  final String label;
  final double amount;
  final bool dense;
  final bool strong;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextStyle? labelStyle = (dense
            ? theme.textTheme.bodySmall
            : theme.textTheme.bodyMedium)
        ?.copyWith(
      color: strong ? scheme.onSurface : scheme.onSurfaceVariant,
      fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
    );
    final TextStyle? amountStyle = (dense
            ? theme.textTheme.bodySmall
            : theme.textTheme.bodyMedium)
        ?.copyWith(
      fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
      color: scheme.onSurface,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );

    // الرقم بيتكتب بعلامته: داخل +، خارج −. الصفر بلا إشارة (ولا «-0.00»).
    final double value = amount.abs() < 0.005 ? 0 : amount;
    final String signed = value > 0
        ? '+${AppFormatters.money(value)}'
        : AppFormatters.money(value);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 6 : 8,
        vertical: dense ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: labelStyle)),
          const SizedBox(width: AppSpacing.s8),
          Text(signed, style: amountStyle, textAlign: TextAlign.end),
        ],
      ),
    );
  }
}
