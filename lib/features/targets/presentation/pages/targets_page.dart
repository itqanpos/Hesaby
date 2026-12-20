// lib/features/targets/presentation/pages/targets_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/domain/entities/member_permission.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../employees/domain/entities/sales_rep.dart';
import '../../../employees/presentation/providers/sales_rep_providers.dart';
import '../../data/repositories/targets_repository.dart'
    show translateTargetsError;
import '../../domain/entities/rep_target_info.dart';
import '../providers/targets_providers.dart';
import '../../../../app/theme/app_colors.dart';

/// Target and commission figures for one rep.
///
/// A rep sees their own numbers. An account that can open the team page gets a
/// rep picker first, so a manager can read any rep's numbers.
class TargetsPage extends ConsumerStatefulWidget {
  const TargetsPage({super.key});

  @override
  ConsumerState<TargetsPage> createState() => _TargetsPageState();
}

class _TargetsPageState extends ConsumerState<TargetsPage> {
  String? _pickedRepId;

  @override
  Widget build(BuildContext context) {
    final AsyncValue<String?> myRepId = ref.watch(myRepIdProvider);
    final CompanyMember? member = ref.watch(currentMemberProvider).valueOrNull;
    final bool canBrowse =
        member != null && member.hasPermission(MemberPermission.employeesView);

    final bool desk = isDeskLayout(context);
    return AppShell(
      hideAppBar: desk,
      constrainContentWidth: !desk,
      applyHorizontalPadding: !desk,
      appBar: desk ? null : AppBar(title: const Text('الأهداف والعمولات')),
      body: myRepId.when(
        loading: () => const AppLoader(),
        error: (Object error, StackTrace _) => AppErrorView(
          title: 'تعذّر التحميل',
          message: translateTargetsError(error),
          retryLabel: 'إعادة المحاولة',
          onRetry: () => ref.invalidate(myRepIdProvider),
        ),
        data: (String? ownRepId) {
          final String? repId = _pickedRepId ?? ownRepId;
          return Column(
            children: <Widget>[
              if (desk)
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s12, AppSpacing.s14, AppSpacing.s4),
                  child: Row(
                    children: <Widget>[
                      Text(
                        'الأهداف والعمولات',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: AppSpacing.s16),
                      if (canBrowse)
                        SizedBox(
                          width: 360,
                          child: _RepPicker(
                            selectedRepId: repId,
                            onChanged: (String? id) {
                              setState(() => _pickedRepId = id);
                            },
                          ),
                        ),
                    ],
                  ),
                )
              else if (canBrowse)
                _RepPicker(
                  selectedRepId: repId,
                  onChanged: (String? id) {
                    setState(() => _pickedRepId = id);
                  },
                ),
              Expanded(
                child: repId == null
                    ? _EmptyTargets(canBrowse: canBrowse)
                    : _RepTargetsView(repId: repId),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _EmptyTargets extends StatelessWidget {
  const _EmptyTargets({required this.canBrowse});

  final bool canBrowse;

  @override
  Widget build(BuildContext context) {
    if (canBrowse) {
      return const AppEmptyView(
        icon: Icons.flag_outlined,
        title: 'اختر مندوب',
        message: 'اختر مندوب من القائمة لعرض هدفه وعمولته.',
      );
    }
    return const AppEmptyView(
      icon: Icons.flag_outlined,
      title: 'هذه الصفحة للمندوبين',
      message: 'حسابك غير مرتبط بمندوب، فمفيش أهداف تعرضها.',
    );
  }
}

class _RepPicker extends ConsumerWidget {
  const _RepPicker({required this.selectedRepId, required this.onChanged});

  final String? selectedRepId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<SalesRep>> reps = ref.watch(salesRepsProvider);
    final List<SalesRep> list = reps.valueOrNull ?? const <SalesRep>[];
    if (list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s12, AppSpacing.s16, AppSpacing.s4),
      child: DropdownButtonFormField<String>(
        initialValue: selectedRepId,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'المندوب',
          border: OutlineInputBorder(),
          isDense: true,
        ),
        items: <DropdownMenuItem<String>>[
          for (final SalesRep rep in list)
            DropdownMenuItem<String>(
              value: rep.id,
              child: Text('${rep.fullName} — ${rep.branchName}'),
            ),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

class _RepTargetsView extends ConsumerWidget {
  const _RepTargetsView({required this.repId});

  final String repId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<RepTargetInfo> async = ref.watch(repTargetProvider(repId));
    return async.when(
      loading: () => const AppLoader(),
      error: (Object error, StackTrace _) => AppErrorView(
        title: 'تعذّر التحميل',
        message: translateTargetsError(error),
        retryLabel: 'إعادة المحاولة',
        onRetry: () => ref.invalidate(repTargetProvider(repId)),
      ),
      // الويندوز: الهدف والأرقام على الشمال، وسجل الشهور على اليمين، بدل
      // ما التلاتة يبقوا تحت بعض في عمود واحد طويل.
      data: (RepTargetInfo info) => isDeskLayout(context)
          ? Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.s14, AppSpacing.s8, AppSpacing.s14, AppSpacing.s16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: ListView(
                      children: <Widget>[
                        _ProgressCard(info: info),
                        const SizedBox(height: AppSpacing.s12),
                        _KpiGrid(info: info),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s12),
                  Expanded(
                    child: ListView(
                      children: <Widget>[
                        _MonthlyHistory(history: info.monthlyHistory),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s8, AppSpacing.s16, AppSpacing.s24),
              children: <Widget>[
                _ProgressCard(info: info),
                const SizedBox(height: AppSpacing.s12),
                _KpiGrid(info: info),
                const SizedBox(height: AppSpacing.s12),
                _MonthlyHistory(history: info.monthlyHistory),
              ],
            ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.info});

  final RepTargetInfo info;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String month = _monthLabel(info.currentMonth);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    month.isEmpty ? 'هدف الشهر' : 'هدف $month',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (info.achieved)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s10,
                      vertical: AppSpacing.s4,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'تم تحقيق الهدف',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.s12),
            if (info.hasTarget) ...<Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: info.progress,
                  minHeight: 12,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: AppSpacing.s10),
              Row(
                children: <Widget>[
                  Text(
                    'صافي المبيعات ${AppFormatters.money(info.currentNetSales)}',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const Spacer(),
                  Text(
                    AppFormatters.percent(info.progressPercent),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ] else
              Text(
                'لا يوجد هدف محدد لهذا الشهر.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.info});

  final RepTargetInfo info;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        final double cardWidth = width >= 720
            ? (width - 24) / 3
            : (width - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: <Widget>[
            _KpiCard(
              width: cardWidth,
              icon: Icons.flag_outlined,
              label: 'الهدف الشهري',
              value: info.hasTarget ? AppFormatters.money(info.target) : '—',
            ),
            _KpiCard(
              width: cardWidth,
              icon: Icons.trending_up,
              label: 'المتبقي للهدف',
              value: info.hasTarget ? AppFormatters.money(info.remaining) : '—',
            ),
            _KpiCard(
              width: cardWidth,
              icon: Icons.percent,
              label: 'نسبة العمولة',
              value: AppFormatters.percent(info.commissionRate),
            ),
            _KpiCard(
              width: cardWidth,
              icon: Icons.payments_outlined,
              label: 'العمولة المستحقة',
              value: AppFormatters.money(info.commissionAmount),
            ),
            _KpiCard(
              width: cardWidth,
              icon: Icons.event_outlined,
              label: 'أيام متبقية',
              value: '${info.daysRemaining}',
            ),
            _KpiCard(
              width: cardWidth,
              icon: Icons.speed_outlined,
              label: 'الهدف اليومي',
              value: info.hasTarget
                  ? AppFormatters.money(info.dailyTarget)
                  : '—',
            ),
            _KpiCard(
              width: cardWidth,
              icon: Icons.receipt_long_outlined,
              label: 'فواتير الشهر',
              value: '${info.currentInvoices}',
            ),
            _KpiCard(
              width: cardWidth,
              icon: Icons.undo_outlined,
              label: 'مرتجعات الشهر',
              value: AppFormatters.money(info.currentReturns),
            ),
          ],
        );
      },
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.width,
    required this.icon,
    required this.label,
    required this.value,
  });

  final double width;
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(icon, size: 18, color: scheme.primary),
                  const SizedBox(width: AppSpacing.s6),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s8),
              Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthlyHistory extends StatelessWidget {
  const _MonthlyHistory({required this.history});

  final List<RepMonthlyPerformance> history;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    if (history.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.s16, AppSpacing.s14, AppSpacing.s16, AppSpacing.s6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('أداء الشهور السابقة', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.s4),
            for (final RepMonthlyPerformance row in history)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 110,
                      child: Text(
                        _monthLabel(row.month),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        AppFormatters.money(row.netSales),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      '${row.invoices} فاتورة',
                      style: theme.textTheme.bodySmall?.copyWith(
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
  }
}

/// `2026-12` → `ديسمبر 2026`.
String _monthLabel(String raw) {
  if (raw.isEmpty) return '';
  final DateTime? parsed = DateTime.tryParse('$raw-01');
  if (parsed == null) return raw;
  return AppFormatters.longMonth(parsed);
}
