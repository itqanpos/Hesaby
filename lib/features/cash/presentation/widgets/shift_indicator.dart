// lib/features/cash/presentation/widgets/shift_indicator.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/cash_entities.dart';
import '../providers/cash_providers.dart';
import 'open_shift_dialog.dart';

/// مؤشر الوردية في هيدر نقطة البيع.
///
/// الكاشير لازم يعرف قبل ما يبيع: هو في وردية ولا لأ، ومن امتى. من غير
/// المؤشر ده الوردية التلقائية (برصيد صفر) بتفتح وهو مش واخد باله، والفلوس
/// اللي في الدرج مش بتتكتب، فالتقفيل بيطلع بفرق وهمي.
///
/// الضغط عليه بيفتح حوار فتح الوردية لما مفيش وردية.
class ShiftIndicatorChip extends ConsumerWidget {
  const ShiftIndicatorChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<Shift?> async = ref.watch(activeShiftProvider);
    // أثناء التحميل مفيش مؤشر — الشريحة بتظهر بقيمة مؤكدة بس.
    if (async.isLoading) return const SizedBox.shrink();

    final Shift? shift = async.valueOrNull;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool open = shift != null && shift.isOpen;

    final Color fg = open ? scheme.primary : scheme.onSurfaceVariant;
    final String label = open
        ? 'وردية مفتوحة · ${_hhmm(shift.openedAt)}'
        : 'مفيش وردية';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
      child: Tooltip(
        message: open
            ? 'الوردية مفتوحة من ${_hhmm(shift.openedAt)}'
            : 'مفيش وردية مفتوحة — اضغط لفتح واحدة',
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.r12),
          onTap: open ? null : () => showOpenShiftDialog(context: context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10, vertical: AppSpacing.s5),
            decoration: BoxDecoration(
              color: open
                  ? scheme.primary.withValues(alpha: 0.10)
                  : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppRadius.r12),
              border: Border.all(
                color: open
                    ? scheme.primary.withValues(alpha: 0.45)
                    : scheme.outlineVariant,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  open ? Icons.lock_open_outlined : Icons.lock_outline,
                  size: 14,
                  color: fg,
                ),
                const SizedBox(width: AppSpacing.s5),
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _hhmm(DateTime t) {
    final DateTime local = t.toLocal();
    final String h = local.hour.toString().padLeft(2, '0');
    final String m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}
