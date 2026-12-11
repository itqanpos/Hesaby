// lib/features/dashboard/presentation/widgets/dashboard_widgets.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../companies/domain/entities/branch.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../reports/presentation/providers/reports_providers.dart';
import '../../domain/entities/dashboard_models.dart';
import '../providers/dashboard_providers.dart';

/// ألوان الشاشة: نفس توكِنز الهوية، وأي لون جديد بيتعرّف هنا مرة واحدة.
abstract final class DashColors {
  static const Color border = Color(0xFFE3E8E7);
  static const Color muted = Color(0xFF6B7B78);
  static const Color softBackground = Color(0xFFF7F9F9);
  static const Color purple = Color(0xFF6D5BD0);
  static const Color instapay = Color(0xFFED6C02);
}

/// كارت أبيض بحد رفيع وظل خفيف: الوحدة الأساسية في الشاشة.
class DashCard extends StatelessWidget {
  const DashCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.lightSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: DashColors.border),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x0A000000), blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: child,
    );
  }
}

/// عنوان كارت: أيقونة صغيرة + نص، وعلى الشمال حاجة اختيارية.
class DashCardTitle extends StatelessWidget {
  const DashCardTitle({
    super.key,
    required this.title,
    this.icon,
    this.trailing,
  });

  final String title;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        if (icon != null) ...<Widget>[
          Icon(icon, size: 15, color: DashColors.muted),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1D2A28),
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// سطر فرعي تحت الرقم: سهم اتجاه + نص + لون.
class DashTrend extends StatelessWidget {
  const DashTrend({
    super.key,
    required this.text,
    this.color = DashColors.muted,
    this.icon,
  });

  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 3),
        ],
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// مؤشر واحد من الخمسة.
class DashKpiCard extends StatelessWidget {
  const DashKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.trend,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final Widget? trend;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: DashCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: DashColors.muted,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Icon(icon, size: 14, color: color),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF12201E),
                ),
              ),
            ),
            const SizedBox(height: 4),
            if (trend != null) trend!,
          ],
        ),
      ),
    );
  }
}

/// شريط الفلترة: النافذة الزمنية، الفرع، الكاشير، تصدير، تحديث.
class DashboardFilterBar extends ConsumerWidget {
  const DashboardFilterBar({super.key, required this.onExport, this.exporting = false});

  final Future<void> Function() onExport;
  final bool exporting;

  static const List<(DashboardPeriodType, String)> _periods =
      <(DashboardPeriodType, String)>[
    (DashboardPeriodType.today, 'اليوم'),
    (DashboardPeriodType.yesterday, 'أمس'),
    (DashboardPeriodType.thisWeek, 'هذا الأسبوع'),
    (DashboardPeriodType.thisMonth, 'هذا الشهر'),
  ];

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(dashboardDataProvider);
    ref.invalidate(lowStockProvider);
    ref.invalidate(receivablesProvider);
    await ref.read(dashboardDataProvider.future);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DashboardFilter filter = ref.watch(dashboardFilterProvider);
    final List<CompanyMember> members =
        ref.watch(membersProvider).valueOrNull ?? const <CompanyMember>[];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: DashColors.softBackground,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: DashColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final (DashboardPeriodType type, String label) in _periods)
                _PeriodChip(
                  label: label,
                  selected: filter.period.type == type,
                  onTap: () => ref
                      .read(dashboardFilterProvider.notifier)
                      .setPeriod(type),
                ),
            ],
          ),
        ),
        _FilterDropdown<String?>(
          icon: Icons.person_outline,
          value: filter.cashierUserId,
          items: <(String?, String)>[
            (null, 'كل الكاشيرين'),
            for (final CompanyMember m in members)
              if (m.isActive) (m.userId, m.displayName ?? m.email ?? 'مستخدم'),
          ],
          onChanged: (String? value) =>
              ref.read(dashboardFilterProvider.notifier).setCashier(value),
        ),
        OutlinedButton.icon(
          onPressed: exporting ? null : () => onExport(),
          icon: exporting
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.ios_share, size: 16),
          label: const Text('تصدير'),
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFF1D2A28),
            side: const BorderSide(color: DashColors.border),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            textStyle: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => _refresh(ref),
          icon: const Icon(Icons.refresh, size: 16),
          label: const Text('تحديث'),
          style: OutlinedButton.styleFrom(
            backgroundColor: AppColors.brandPrimary,
            foregroundColor: Colors.white,
            side: BorderSide.none,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            textStyle: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _PeriodChip extends StatelessWidget {
  const _PeriodChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.brandPrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? Colors.white : const Color(0xFF44514F),
          ),
        ),
      ),
    );
  }
}

class _FilterDropdown<T> extends StatelessWidget {
  const _FilterDropdown({
    required this.icon,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final IconData icon;
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.lightSurface,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: DashColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 15, color: DashColors.muted),
          const SizedBox(width: 6),
          DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              isDense: true,
              borderRadius: BorderRadius.circular(10),
              icon: const Icon(Icons.expand_more, size: 16),
              style: DefaultTextStyle.of(context).style.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1D2A28),
                  ),
              items: <DropdownMenuItem<T>>[
                for (final (T v, String label) in items)
                  DropdownMenuItem<T>(value: v, child: Text(label)),
              ],
              onChanged: (T? v) {
                if (v == value) return;
                onChanged(v as T);
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// تنسيق مبلغ مضغوط للمخططات والجداول.
String dashMoney(double value) => AppFormatters.money(value);

/// زر الفرع الصغير اللي بيقعد في الشريط الرفيع فوق اللوحة.
class DashboardBranchButton extends ConsumerWidget {
  const DashboardBranchButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DashboardFilter filter = ref.watch(dashboardFilterProvider);
    final List<Branch> branches = ref.watch(companyContextProvider).branches;

    return Tooltip(
      message: 'تغيير الفرع',
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: AppColors.lightSurface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: DashColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.storefront_outlined,
                size: 15, color: DashColors.muted),
            const SizedBox(width: 5),
            DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                value: filter.branchId,
                isDense: true,
                borderRadius: BorderRadius.circular(10),
                icon: const Icon(Icons.expand_more, size: 15),
                style: DefaultTextStyle.of(context).style.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF1D2A28),
                    ),
                items: <DropdownMenuItem<String?>>[
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('كل الفروع'),
                  ),
                  for (final Branch b in branches)
                    DropdownMenuItem<String?>(value: b.id, child: Text(b.name)),
                ],
                onChanged: (String? value) {
                  if (value == filter.branchId) return;
                  ref.read(dashboardFilterProvider.notifier).setBranch(value);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
