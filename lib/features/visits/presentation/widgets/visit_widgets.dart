// lib/features/visits/presentation/widgets/visit_widgets.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/customer_balance_chip.dart';
import '../../../employees/domain/entities/sales_rep.dart';
import '../../../employees/presentation/providers/sales_rep_providers.dart';
import '../../domain/entities/visit_entities.dart';
import '../providers/visits_providers.dart';

/// فلتر المندوب: «كل المناديب» + شيبس لكل مندوب.
class VisitRepFilterBar extends ConsumerWidget {
  const VisitRepFilterBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<SalesRep> reps =
        ref.watch(salesRepsProvider).valueOrNull ?? const <SalesRep>[];
    final String? selected = ref.watch(visitsRepFilterProvider);

    // Wrap مش ListView أفقي: على شاشة 390 اسم مندوب طويل (إيميل) كان بيتقص
    // من غير أي طريقة تشوفه. Wrap بيلتف على سطرين وكل شيب بياخد عرضه.
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s14,
        vertical: AppSpacing.s6,
      ),
      child: Wrap(
        spacing: AppSpacing.s6,
        runSpacing: AppSpacing.s6,
        children: <Widget>[
          _RepChip(
            label: 'كل المناديب',
            selected: selected == null,
            onTap: () => ref.read(visitsRepFilterProvider.notifier).state = null,
          ),
          for (final SalesRep rep in reps)
            _RepChip(
              label: rep.fullName,
              selected: selected == rep.id,
              onTap: () =>
                  ref.read(visitsRepFilterProvider.notifier).state = rep.id,
            ),
        ],
      ),
    );
  }
}

class _RepChip extends StatelessWidget {
  const _RepChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 240),
      child: ChoiceChip(
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        selected: selected,
        onSelected: (bool _) => onTap(),
        showCheckmark: false,
      ),
    );
  }
}

/// شريط الأسبوع: 7 أيام بأعداد الخطة، واليوم المختار ملوّن.
class VisitWeekStrip extends StatelessWidget {
  const VisitWeekStrip({
    required this.start,
    required this.stats,
    required this.selectedDay,
    required this.onSelect,
    this.unknown = false,
    super.key,
  });

  final DateTime start;
  final List<VisitDayStat> stats;
  final DateTime selectedDay;
  final ValueChanged<DateTime> onSelect;

  /// أرقام الأسبوع مش معروفة (فشلت أو لسه بتتحمّل).
  ///
  /// الشريط كان بيعرض 0 لكل يوم لما الاستعلام يفشل — نفس غلطة العدّادات
  /// الكبيرة: «0» بتتقرا «مفيش زيارات» بدل «مش عارف».
  final bool unknown;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Map<DateTime, VisitDayStat> byDay = <DateTime, VisitDayStat>{
      for (final VisitDayStat stat in stats) DateUtils.dateOnly(stat.day): stat,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s14,
        vertical: AppSpacing.s8,
      ),
      child: Row(
        children: <Widget>[
          for (int index = 0; index < 7; index++)
            Expanded(
              child: _DayCell(
                day: start.add(Duration(days: index)),
                // المطابقة بالتاريخ مش بالترتيب: لو السيرفر رجّع يوم مش
                // مطابق (فرق توقيت مثلًا) اليوم ده بيبان «—» بدل ما ياخد
                // رقم يوم تاني.
                stat: byDay[DateUtils.dateOnly(start.add(Duration(days: index)))],
                selected: DateUtils.isSameDay(
                  selectedDay,
                  start.add(Duration(days: index)),
                ),
                scheme: scheme,
                theme: theme,
                unknown: unknown,
                onTap: () => onSelect(start.add(Duration(days: index))),
              ),
            ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.stat,
    required this.selected,
    required this.scheme,
    required this.theme,
    required this.unknown,
    required this.onTap,
  });

  final DateTime day;
  final VisitDayStat? stat;
  final bool selected;
  final ColorScheme scheme;
  final ThemeData theme;
  final bool unknown;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool today = DateUtils.isSameDay(day, DateTime.now());
    final Color background = selected
        ? AppColors.tealActionSurface
        : scheme.surface;
    final Color border = selected ? AppColors.tealAction : scheme.outlineVariant;
    final Color textColor =
        selected ? AppColors.tealAction : scheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsetsDirectional.only(end: AppSpacing.s4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
          decoration: BoxDecoration(
            color: background,
            border: Border.all(color: border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: <Widget>[
              Text(
                kVisitWeekdayLabels[visitWeekdayOf(day)],
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: AppFontSize.f9_5,
                  color: textColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: AppSpacing.s2),
              Text(
                // رقم مش معروف (فشل/تحميل/مفيش صف لليوم) يبان «—»، مش «0».
                unknown || stat == null ? '—' : '${stat!.planned}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: today && !selected
                      ? AppColors.tealAction
                      : (selected ? AppColors.tealAction : scheme.onSurface),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// تلات أرقام اليوم: الخطة · اتعملت · تحصيل.
class VisitStatsRow extends StatelessWidget {
  const VisitStatsRow({
    required this.stat,
    this.failed = false,
    this.loading = false,
    super.key,
  });

  final VisitDayStat? stat;

  /// أرقام الأسبوع فشلت في التحميل.
  ///
  /// **مش صفر.** المندوب اللي بيشوف «0» بيفتكر إن مفيش شغل النهاردة ويقفل
  /// التطبيق. الرقم اللي مش معروف لازم يبان مش معروف، مش صفر.
  final bool failed;

  /// الأرقام لسه بتتحمّل.
  final bool loading;

  bool get _unknown => failed || loading;

  /// «مفيش صف لليوم» مش «صفر». لو الأسبوع رجع بيانات من غير يوم النهاردة
  /// (أو رجع فاضي)، الرقم مش معروف — و«0» هنا بتقول للمندوب «مفيش شغل».
  String _count(int? value) =>
      _unknown || stat == null ? '—' : '${value ?? 0}';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s14,
        vertical: AppSpacing.s4,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _StatCard(
              label: 'الخطة',
              value: _count(stat?.planned),
              color: AppColors.blue,
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: _StatCard(
              label: 'اتعملت',
              value: _count(stat?.done),
              color: AppColors.ink,
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: _StatCard(
              label: 'تحصيل',
              value: _unknown || stat == null
                  ? '—'
                  : AppFormatters.moneyPlain(stat!.collected),
              color: AppColors.tealAction,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s10,
        vertical: AppSpacing.s8,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(color: AppColors.label),
          ),
          const SizedBox(height: AppSpacing.s2),
          Text(
            value,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800, color: color),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// صف عميل في خطة يوم.
class VisitPlanTile extends StatelessWidget {
  const VisitPlanTile({
    required this.row,
    this.showRepName = false,
    this.onRemove,
    super.key,
  });

  final VisitPlanRow row;
  final bool showRepName;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.s8),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s10,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  row.customerName,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.s4),
                Row(
                  children: <Widget>[
                    CustomerBalanceChip(balance: row.balance, dense: true),
                    const SizedBox(width: AppSpacing.s6),
                    Flexible(
                      child: Text(
                        row.lastVisitText,
                        style: theme.textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (showRepName) ...<Widget>[
                  const SizedBox(height: AppSpacing.s4),
                  Text(
                    row.salesRepName,
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: AppColors.label),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              _StatusChip(
                label: row.isDone ? 'اتعملت' : 'مخططة',
                done: row.isDone,
              ),
              if (row.fromManager) ...<Widget>[
                const SizedBox(height: AppSpacing.s4),
                _PlainChip(label: 'من المدير'),
              ],
              if (onRemove != null) ...<Widget>[
                const SizedBox(height: AppSpacing.s4),
                IconButton(
                  onPressed: onRemove,
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: 'شيل من الخطة',
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// صف في المتابعة.
class VisitFollowupTile extends StatelessWidget {
  const VisitFollowupTile({
    required this.row,
    this.onAddToPlan,
    this.onCancelPlan,
    super.key,
  });

  final VisitFollowupRow row;
  final VoidCallback? onAddToPlan;
  final VoidCallback? onCancelPlan;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.s8),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s10,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            row.customerName,
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppSpacing.s4),
          Row(
            children: <Widget>[
              CustomerBalanceChip(balance: row.balance, dense: true),
              const SizedBox(width: AppSpacing.s6),
              Flexible(
                child: Text(
                  row.isMissed && row.planDate != null
                      ? 'خطة ${AppFormatters.date(row.planDate!)} ما تمتش'
                      : row.lastVisitText,
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),
          Row(
            children: <Widget>[
              _PlainChip(label: row.salesRepName),
              const Spacer(),
              if (row.isMissed && onCancelPlan != null)
                TextButton(
                  onPressed: onCancelPlan,
                  child: const Text('إلغاء الخطة'),
                )
              // العميل مضاف لخطة النهاردة بالفعل: شارة بدل زرار بيعمل حاجة
              // هي معمولة أصلاً.
              else if (row.inTodayPlan)
                _ChipShell(
                  label: 'في خطة اليوم',
                  background: AppColors.tealActionSurface,
                  foreground: AppColors.success,
                )
              else if (onAddToPlan != null)
                TextButton(
                  onPressed: onAddToPlan,
                  child: const Text('أضف للخطة'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// صف في سجل الزيارات.
class VisitHistoryTile extends StatelessWidget {
  const VisitHistoryTile({required this.row, super.key});

  final VisitHistoryRow row;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double? amount = row.paymentAmount;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.s8),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s10,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  row.customerName.isEmpty ? 'زيارة بدون عميل' : row.customerName,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.s4),
                Text(
                  '${row.salesRepName} · ${AppFormatters.dateTime(row.visitDate)}',
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              _PlainChip(label: row.outcomeLabel),
              if (amount != null) ...<Widget>[
                const SizedBox(height: AppSpacing.s4),
                Text(
                  AppFormatters.money(amount),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.amount,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.done});

  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final Color background = done ? AppColors.chipOkBg : AppColors.tealActionSurface;
    final Color foreground = done ? AppColors.chipOkFg : AppColors.tealAction;
    return _ChipShell(label: label, background: background, foreground: foreground);
  }
}

class _PlainChip extends StatelessWidget {
  const _PlainChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return _ChipShell(
      label: label,
      background: scheme.surfaceContainerHighest,
      foreground: scheme.onSurfaceVariant,
    );
  }
}

class _ChipShell extends StatelessWidget {
  const _ChipShell({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s8,
        vertical: AppSpacing.s2,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}
