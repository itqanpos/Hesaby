// lib/features/cash/presentation/pages/shifts_page.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart'
    hide DesktopKpiStrip, DesktopShortcutBar;
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/desktop/desktop_bars.dart';
import '../../../../shared/widgets/desktop/desktop_table.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../domain/entities/cash_entities.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../providers/cash_providers.dart';
import '../widgets/close_shift_dialog.dart';
import '../widgets/shift_close_panel.dart';
import '../widgets/shift_person.dart';
import 'shift_display_labels.dart';
import '../../../../core/invalidation/data_invalidation.dart';

/// شاشة الورديات: نقد الدرج، وتحذير وردية يوم سابق، والورديات المفتوحة
/// بأرقامها، واللي اتقفل النهاردة بفرقه.
///
/// الأرقام كلها من مصدر واحد: [`shiftSummaryProvider`] للوردية،
/// و[`drawerCashProvider`] للدرج — الشاشة بتعرض بس، مفيش حساب هنا.
class ShiftsPage extends ConsumerStatefulWidget {
  const ShiftsPage({super.key});

  @override
  ConsumerState<ShiftsPage> createState() => _ShiftsPageState();
}

class _ShiftsPageState extends ConsumerState<ShiftsPage> {
  @override
  void initState() {
    super.initState();
    // الشاشة دي بتقرر فلوس: كل فتحة بتقرا من جديد، مش تعرض نسخة من قبل
    // آخر حركة.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refresh();
    });
  }

  Future<void> _refresh() async {
    DataInvalidation.afterShiftChange(ref);
    await Future.wait<void>(<Future<void>>[
      ref.read(todayShiftsProvider.future),
      ref.read(openShiftsProvider.future),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Shift>> todayAsync = ref.watch(todayShiftsProvider);
    final AsyncValue<List<Shift>> openAsync = ref.watch(openShiftsProvider);
    final DrawerCash drawer =
        ref.watch(drawerCashProvider).valueOrNull ?? DrawerCash.empty;
    final bool desktop = context.isDesktopOrWider;

    return AppShell(
      appBar: desktop ? null : AppBar(title: const Text('الورديات')),
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      applyHorizontalPadding: !desktop,
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.refresh,
          label: 'تحديث',
          onSelected: () => _refresh(),
        ),
        PageAction(
          icon: Icons.assessment_outlined,
          label: 'تقارير الخزنة',
          onSelected: () => context.goNamed(AppRouter.cashReportsName),
        ),
      ],
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: todayAsync.when(
          loading: () => const AppLoader(),
          error: (Object e, StackTrace s) => AppErrorView(
            title: 'تعذّر تحميل الورديات',
            message: 'حاول مرة أخرى.',
            onRetry: () => ref.invalidate(todayShiftsProvider),
          ),
          data: (List<Shift> today) {
            final List<Shift> openShifts = openAsync.valueOrNull ??
                today.where((Shift s) => s.isOpen).toList();
            final List<Shift> closedToday =
                today.where((Shift s) => !s.isOpen).toList();
            final DateTime now = DateTime.now();
            final List<Shift> stale = <Shift>[
              for (final Shift shift in openShifts)
                if (shift.isFromPreviousDay(now)) shift,
            ];

            if (desktop) {
              return _DesktopShifts(
                openShifts: openShifts,
                closedToday: closedToday,
                stale: stale,
                drawer: drawer,
                onRefresh: _refresh,
              );
            }
            return _MobileShifts(
              openShifts: openShifts,
              closedToday: closedToday,
              stale: stale,
              drawer: drawer,
            );
          },
        ),
      ),
    );
  }
}

Future<void> _closeShift(BuildContext context, Shift shift) async {
  await showCloseShiftDialog(context: context, shift: shift);
}

// ============================================================================
// Mobile
// ============================================================================

class _MobileShifts extends ConsumerWidget {
  const _MobileShifts({
    required this.openShifts,
    required this.closedToday,
    required this.stale,
    required this.drawer,
  });

  final List<Shift> openShifts;
  final List<Shift> closedToday;
  final List<Shift> stale;
  final DrawerCash drawer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ({int cashiers, int reps}) roles =
        countShiftRoles(ref, openShifts);

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
      children: <Widget>[
        _DrawerCashCard(
          drawer: drawer,
          openCount: openShifts.length,
          staleCount: stale.length,
          loading: cashBalancesPending(ref.watch(drawerCashProvider)),
        ),
        // التحذير ده بيقول «البيع النقدي على الفرع متوقف»، وده مش صحيح في
        // الوضع المرن (الافتراضي من 19 ديسمبر): البيع شغال، وأول حركة كاش
        // بتتربط بالوردية القديمة. فبيظهر بس لما «إلزام إغلاق الوردية»
        // متشغّل — ساعتها الكلام مطابق للسلوك فعلًا. نفس قاعدة نقطة البيع
        // في `pos_page.dart` وفي شيب `ShiftPreviousDayChip`.
        if (stale.isNotEmpty && ref.watch(requireShiftCloseProvider)) ...<Widget>[
          const SizedBox(height: AppSpacing.s12),
          _StaleShiftBanner(
            count: stale.length,
            onClose: () => _closeShift(context, stale.first),
          ),
        ],
        const SizedBox(height: AppSpacing.s18),
        _SectionHeader(
          title: 'ورديات مفتوحة',
          trailing: openShifts.isEmpty
              ? null
              : '${openShifts.length} · كاشير ${roles.cashiers} · مندوب ${roles.reps}',
        ),
        const SizedBox(height: AppSpacing.s8),
        if (openShifts.isEmpty)
          _EmptyLine('مفيش ورديات مفتوحة دلوقتي.')
        else
          for (final Shift shift in openShifts) ...<Widget>[
            _OpenShiftCard(shift: shift),
            const SizedBox(height: AppSpacing.s10),
          ],
        if (closedToday.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.s12),
          _SectionHeader(
            title: 'اتقفلت النهاردة',
            trailing: '${closedToday.length} وردية',
          ),
          const SizedBox(height: AppSpacing.s8),
          for (final Shift shift in closedToday) ...<Widget>[
            _ClosedShiftCard(shift: shift),
            const SizedBox(height: AppSpacing.s10),
          ],
        ],
      ],
    );
  }
}

/// كارت «نقد في الدرج»: الدرج الرئيسي لوحده، وعهد المندوبين برّه الدرج.
class _DrawerCashCard extends StatelessWidget {
  const _DrawerCashCard({
    required this.drawer,
    required this.openCount,
    required this.staleCount,
    this.loading = false,
  });

  final DrawerCash drawer;
  final int openCount;
  final int staleCount;

  /// الأرصدة لسه بتتحمّل: «—» بدل صفر غلط على شاشة فلوس.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    // أهم رقم في الشاشة: تظليل من الثيم (مش أبيض وسط باقي الكروت، ومش لون
    // مكتوب بالإيد زي الأخضر اللي كان هنا).
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.account_balance_wallet_outlined,
                  size: 16,
                  color: scheme.onPrimaryContainer.withValues(alpha: 0.8)),
              const SizedBox(width: AppSpacing.s6),
              Text(
                'رصيد الدرج النقدي',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onPrimaryContainer.withValues(alpha: 0.8),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              Flexible(
                child: Text(
                  loading ? '—' : AppFormatters.money(drawer.branchCash),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s4),
          Text(
            loading
                ? 'بيتم تحميل الأرصدة…'
                : <String>[
              'الدرج الرئيسي فقط',
              if (drawer.repCount > 0)
                'عهد المندوبين (${AppFormatters.money(drawer.repCustody)}) برا',
              // حسابات البطاقة/البنك كانت داخلة في «نقد في الدرج»؛ بقت برة
              // ومكتوبة هنا، عشان الرقم ما ينقصش من غير ما المستخدم يعرف فين راح.
              if (drawer.otherAccounts > 0.005)
                'حسابات بطاقة/بنك (${AppFormatters.money(drawer.otherAccounts)}) برا الدرج',
                ].join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onPrimaryContainer.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: AppSpacing.s12),
          Row(
            children: <Widget>[
              if (staleCount > 0) ...<Widget>[
                _DrawerPill(
                  icon: Icons.warning_amber_rounded,
                  label: 'من يوم سابق $staleCount',
                  background: scheme.errorContainer,
                  foreground: scheme.onErrorContainer,
                ),
                const SizedBox(width: AppSpacing.s8),
              ],
              _DrawerPill(
                icon: Icons.schedule,
                label: 'ورديات مفتوحة $openCount',
                background: scheme.primary,
                foreground: scheme.onPrimary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DrawerPill extends StatelessWidget {
  const _DrawerPill({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

/// تحذير وردية يوم سابق مفتوحة: البيع النقدي على الفرع متوقف لحد ما تتقفل.
///
/// بيظهر بس في وضع «إلزام إغلاق الوردية». في الوضع المرن البيع شغال فعلًا،
/// فالتحذير ده كان بيكدب على الكاشير.
class _StaleShiftBanner extends StatelessWidget {
  const _StaleShiftBanner({required this.count, required this.onClose});

  final int count;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: DeskColors.warningBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: DeskColors.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(Icons.warning_amber_rounded,
              size: 20, color: DeskColors.warning),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  count == 1
                      ? 'وردية من يوم سابق مفتوحة — البيع النقدي على الفرع متوقف لحد ما تتقفل'
                      : '$count ورديات من أيام سابقة مفتوحة — البيع النقدي على الفرع متوقف لحد ما تتقفل',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: DeskColors.warning,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          AppButton(
            label: 'اقفل',
            icon: Icons.lock_outline,
            size: AppButtonSize.small,
            variant: AppButtonVariant.outline,
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const Spacer(),
        if (trailing != null)
          Text(
            trailing!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ),
    );
  }
}

/// وردية مفتوحة: الاسم والدور، الافتتاحي، المتوقع دلوقتي، وآخر حركة.
class _OpenShiftCard extends ConsumerWidget {
  const _OpenShiftCard({required this.shift});

  final Shift shift;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final ShiftPerson person = shiftPersonOf(ref, shift);
    final bool previousDay = shift.isFromPreviousDay(DateTime.now());
    final bool canClose = canCloseShift(ref, shift);
    final AsyncValue<ShiftSummary> summaryAsync = ref.watch(
      shiftSummaryProvider((
        shiftId: shift.id,
        openingBalance: shift.openingBalance,
      )),
    );
    final ShiftSummary? summary = summaryAsync.valueOrNull;

    return Container(
      decoration: BoxDecoration(
        color: previousDay
            ? DeskColors.warningBg.withValues(alpha: 0.45)
            : scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: previousDay
              ? DeskColors.warning.withValues(alpha: 0.45)
              : scheme.outlineVariant,
        ),
      ),
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                ShiftRoleAvatar(isRep: person.isRep),
                const SizedBox(width: AppSpacing.s10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Text(
                            person.name,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (previousDay) const ShiftPreviousDayChip(),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.s2),
                      Text(
                        '${person.role} · ${shiftOpenedLabel(shift, DateTime.now())}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (canClose) ...<Widget>[
                  const SizedBox(width: AppSpacing.s8),
                  AppButton(
                    label: 'اقفل',
                    icon: Icons.lock_outline,
                    size: AppButtonSize.small,
                    variant: AppButtonVariant.outline,
                    onPressed: () => _closeShift(context, shift),
                  ),
                ],
              ],
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _Figure(
                    label: 'الافتتاحي',
                    value: AppFormatters.money(shift.float),
                  ),
                ),
                Expanded(
                  child: _Figure(
                    label: 'المتوقع دلوقتي',
                    value: summary == null
                        ? '…'
                        : AppFormatters.money(summary.expected),
                    strong: true,
                  ),
                ),
                Expanded(
                  child: _Figure(
                    label: 'آخر حركة',
                    value: summary?.lastMovement == null
                        ? '—'
                        : AppFormatters.time(summary!.lastMovement!),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// وردية اتقفلت النهاردة: المتوقع، المعدود، والفرق بشكل + لون.
class _ClosedShiftCard extends ConsumerWidget {
  const _ClosedShiftCard({required this.shift});

  final Shift shift;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final ShiftPerson person = shiftPersonOf(ref, shift);
    final double? expected = shift.expectedClosingBalance;
    final double? counted = shift.countedCash ?? shift.actualClosingBalance;
    final double? difference = shift.variance ??
        (counted == null || expected == null ? null : counted - expected);
    final ShiftDifferenceKind? kind = shiftDifferenceKindOf(difference);

    // تقرير الوردية كان بيتفتح تلقائيًا بعد الإغلاق بس، ومفيش أي مدخل
    // لقراءته بعد كده. الوردية المقفولة نفسها هي المدخل: دوسة واحدة بتفتح
    // التقرير read-only (مفيش زرار إغلاق جواه).
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => context.goNamed(
        AppRouter.shiftReportName,
        pathParameters: <String, String>{'id': shift.id},
      ),
      child: Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        person.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s2),
                      Text(
                        '${person.role} · ${shiftClosedLabel(shift)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                _DifferenceBadge(kind: kind, difference: difference),
              ],
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _Figure(
                    label: 'المتوقع',
                    value: expected == null
                        ? '—'
                        : AppFormatters.money(expected),
                  ),
                ),
                Expanded(
                  child: _Figure(
                    label: 'المعدود',
                    value: counted == null
                        ? '—'
                        : AppFormatters.money(counted),
                  ),
                ),
                Expanded(
                  child: _Figure(
                    label: 'الفرق',
                    value: difference == null
                        ? '—'
                        : AppFormatters.money(difference.abs()),
                    color: shiftDifferenceColor(context, kind),
                    strong: true,
                    icon: difference == null
                        ? null
                        : shiftDifferenceIcon(kind),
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

class _DifferenceBadge extends StatelessWidget {
  const _DifferenceBadge({required this.kind, required this.difference});

  final ShiftDifferenceKind? kind;
  final double? difference;

  @override
  Widget build(BuildContext context) {
    final Color color = shiftDifferenceColor(context, kind);
    final String text = difference == null || kind == null
        ? '—'
        : kind == ShiftDifferenceKind.match
            ? shiftDifferenceLabel(kind)
            : '${shiftDifferenceLabel(kind)} ${AppFormatters.money(difference!.abs())}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: shiftDifferenceBackground(context, kind),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (kind != null) ...<Widget>[
            Icon(shiftDifferenceIcon(kind), size: 14, color: color),
            const SizedBox(width: AppSpacing.s3),
          ],
          Text(
            text,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({
    required this.label,
    required this.value,
    this.strong = false,
    this.color,
    this.icon,
  });

  final String label;
  final String value;
  final bool strong;
  final Color? color;

  /// شكل الفرق (✓ ▲ ▼) جنب الرقم — مش لون بس.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.s2),
        Row(
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 14, color: color),
              const SizedBox(width: AppSpacing.s3),
            ],
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                  color: color ?? theme.colorScheme.onSurface,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ============================================================================
// Desktop
// ============================================================================

class _DesktopShifts extends ConsumerStatefulWidget {
  const _DesktopShifts({
    required this.openShifts,
    required this.closedToday,
    required this.stale,
    required this.drawer,
    required this.onRefresh,
  });

  final List<Shift> openShifts;
  final List<Shift> closedToday;
  final List<Shift> stale;
  final DrawerCash drawer;
  final Future<void> Function() onRefresh;

  @override
  ConsumerState<_DesktopShifts> createState() => _DesktopShiftsState();
}

class _DesktopShiftsState extends ConsumerState<_DesktopShifts> {
  String? _selectedId;

  Shift? get _selected {
    if (widget.openShifts.isEmpty) return null;
    for (final Shift shift in widget.openShifts) {
      if (shift.id == _selectedId) return shift;
    }
    return widget.openShifts.first;
  }

  @override
  Widget build(BuildContext context) {
    final DateTime now = DateTime.now();
    final ({int cashiers, int reps}) roles =
        countShiftRoles(ref, widget.openShifts);

    final Map<String, ShiftSummary?> summaries = <String, ShiftSummary?>{};
    for (final Shift shift in widget.openShifts) {
      summaries[shift.id] = ref
          .watch(shiftSummaryProvider((
            shiftId: shift.id,
            openingBalance: shift.openingBalance,
          )))
          .valueOrNull;
    }

    // فرق رصيد الدرج في الدفتر عن درج الوردية المفتوحة — نفس سطر الخزنة
    // («فلوس على الحساب برّه الوردية الحالية»). بنقوله بس لما تكون وردية
    // واحدة مفتوحة: مع أكتر من وردية مفيش «درج وردية» واحد نقيس عليه.
    final ShiftSummary? singleShiftSummary = widget.openShifts.length == 1
        ? summaries[widget.openShifts.first.id]
        : null;
    // الأرصدة لسه بتتحمّل: «—» مش صفر. نفس قاعدة كارت الموبايل
    // (`cashBalancesPending`) — صفر على شاشة فلوس بيقراه الكاشير كالحقيقة.
    final bool drawerPending =
        cashBalancesPending(ref.watch(drawerCashProvider));
    final double drawerGap = singleShiftSummary == null || drawerPending
        ? 0
        : widget.drawer.branchCash - singleShiftSummary.expected;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.f5): () => widget.onRefresh(),
      },
      child: Focus(
        autofocus: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DesktopPageBar(
              title: 'الورديات',
              subtitle: AppFormatters.date(now),
              actions: <Widget>[
                DesktopBarButton(
                  icon: Icons.refresh,
                  label: 'تحديث',
                  shortcut: 'F5',
                  onPressed: () => widget.onRefresh(),
                ),
                const SizedBox(width: AppSpacing.s6),
                DesktopBarButton(
                  icon: Icons.assessment_outlined,
                  label: 'تقارير الخزنة',
                  onPressed: () =>
                      context.goNamed(AppRouter.cashReportsName),
                ),
              ],
            ),
            DesktopKpiStrip(
              items: <DesktopKpi>[
                // «الدفتر» مش «اللي في الدرج دلوقتي»: الرقم ده رصيد حساب
                // الدرج الرئيسي في الدفتر، وفيه حركات مش تابعة للوردية
                // المفتوحة. «درج الوردية» نفسها في شاشة الخزنة.
                DesktopKpi(
                  'رصيد الدرج (الدفتر)',
                  drawerPending
                      ? '—'
                      : AppFormatters.money(widget.drawer.branchCash),
                  tone: DesktopKpiTone.primary,
                  emphasized: true,
                ),
                DesktopKpi(
                  'عهد المندوبين',
                  drawerPending
                      ? '—'
                      : AppFormatters.money(widget.drawer.repCustody),
                ),
                DesktopKpi(
                  'ورديات مفتوحة',
                  '${widget.openShifts.length}',
                  tone: widget.openShifts.isNotEmpty
                      ? DesktopKpiTone.warning
                      : DesktopKpiTone.neutral,
                ),
                DesktopKpi(
                  'من يوم سابق',
                  '${widget.stale.length}',
                  tone: widget.stale.isNotEmpty
                      ? DesktopKpiTone.danger
                      : DesktopKpiTone.success,
                ),
              ],
            ),
            // سطر تسوية الخزنة نفسه: الرقم اللي فوق رصيد الدفتر، وفيه حركات
            // على نفس حساب الدرج مش تابعة للوردية المفتوحة. من غيره الكاشير
            // بيقرا الرقم على إنه فلوس الدرج دلوقتي (طارق، ٢٥ ديسمبر).
            if (!drawerPending && drawerGap.abs() > 0.005)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s6),
                child: Text(
                  drawerGap > 0
                      ? 'فلوس على الحساب برّه الوردية الحالية '
                          '${AppFormatters.money(drawerGap)}'
                      : 'الوردية المفتوحة بتحسب '
                          '${AppFormatters.money(-drawerGap)} مش مسجّلة في الدفتر',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            // نفس قاعدة الموبايل: الكلام ده بيوصف وضع الإلزام بس.
            if (widget.stale.isNotEmpty &&
                ref.watch(requireShiftCloseProvider))
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                color: DeskColors.warningBg,
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.warning_amber_rounded,
                        size: 16, color: DeskColors.warning),
                    const SizedBox(width: AppSpacing.s8),
                    Expanded(
                      child: Text(
                        'وردية من يوم سابق مفتوحة — البيع النقدي على الفرع '
                        'متوقف لحد ما تتقفل.',
                        style: deskText(
                          size: Desk.smallFontSize,
                          color: DeskColors.warning,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Desk.pagePadding,
                  8,
                  Desk.pagePadding,
                  8,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Expanded(
                            flex: 3,
                            child: DesktopPanel(
                              title: 'ورديات مفتوحة',
                              subtitle:
                                  '${widget.openShifts.length} · كاشير ${roles.cashiers} · مندوب ${roles.reps}',
                              child: DesktopTable(
                                fillHeight: true,
                                columns: const <DesktopTableColumn>[
                                  // الاسم/الدور بياخد أوسع حصة: «qa.tarek@hesaby.test
                                  // · مندوب» أطول خلية في الجدول.
                                  DesktopTableColumn(
                                      label: 'الوردية', flex: 5),
                                  DesktopTableColumn(label: 'فتح', flex: 3),
                                  DesktopTableColumn(
                                    label: 'الافتتاحي',
                                    flex: 2,
                                    align: TextAlign.end,
                                  ),
                                  DesktopTableColumn(
                                    label: 'المتوقع دلوقتي',
                                    flex: 3,
                                    align: TextAlign.end,
                                  ),
                                  DesktopTableColumn(
                                    label: 'آخر حركة',
                                    flex: 3,
                                    align: TextAlign.end,
                                  ),
                                  DesktopTableColumn(
                                      label: 'الحالة', flex: 3),
                                ],
                                rows: <List<String>>[
                                  for (final Shift shift in widget.openShifts)
                                    _openRow(context, ref, shift,
                                        summaries[shift.id]),
                                ],
                                rowHeight: 32,
                                emptyMessage: 'مفيش ورديات مفتوحة.',
                                onRowTap: (int index) {
                                  if (index >= widget.openShifts.length) {
                                    return;
                                  }
                                  setState(() {
                                    _selectedId =
                                        widget.openShifts[index].id;
                                  });
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.s8),
                          Expanded(
                            flex: 2,
                            child: DesktopPanel(
                              title: 'اتقفلت النهاردة',
                              subtitle: '${widget.closedToday.length} وردية',
                              child: DesktopTable(
                                fillHeight: true,
                                columns: const <DesktopTableColumn>[
                                  DesktopTableColumn(
                                      label: 'الوردية', flex: 5),
                                  // الفتح والقفل الاتنين: الوردية اللي اتقفلت
                                  // النهاردة ممكن تكون اتفتحت يوم تاني، فلو
                                  // الفتح مش معروض الرقم بيبقى ناقص.
                                  DesktopTableColumn(label: 'فتح', flex: 3),
                                  DesktopTableColumn(label: 'قفل', flex: 3),
                                  DesktopTableColumn(
                                    label: 'المتوقع',
                                    flex: 2,
                                    align: TextAlign.end,
                                  ),
                                  DesktopTableColumn(
                                    label: 'المعدود',
                                    flex: 2,
                                    align: TextAlign.end,
                                  ),
                                  DesktopTableColumn(
                                    label: 'الفرق',
                                    flex: 2,
                                    align: TextAlign.end,
                                  ),
                                  DesktopTableColumn(
                                      label: 'النتيجة', flex: 2),
                                ],
                                rows: <List<String>>[
                                  for (final Shift shift
                                      in widget.closedToday)
                                    _closedRow(ref, shift),
                                ],
                                rowHeight: 32,
                                emptyMessage: 'مفيش ورديات اتقفلت النهاردة.',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    SizedBox(
                      width: 320,
                      child: ShiftClosePanel(
                        shift: _selected,
                        onClosed: (_) => widget.onRefresh(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const DesktopShortcutBar(
              hints: <(String, String)>[
                ('F5', 'تحديث'),
                ('Enter', 'قفل الوردية المحددة'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<String> _openRow(
    BuildContext context,
    WidgetRef ref,
    Shift shift,
    ShiftSummary? summary,
  ) {
    final ShiftPerson person = shiftPersonOf(ref, shift);
    final bool previousDay = shift.isFromPreviousDay(DateTime.now());
    // التاريخ بالساعة بس (`dd/MM HH:mm`) والمبالغ من غير رمز العملة: العمود
    // الضيق كان بيقص «2026/12/21 05:5…» و«ج.م 2,088.…»، والرقم نفسه أهم من
    // التاريخ كامل — الشهر والسنة في عنوان الشاشة (طارق، ٢٥ ديسمبر).
    final DateFormat dayTime = DateFormat('dd/MM HH:mm', 'en_US');
    return <String>[
      '${person.name} · ${person.role}',
      dayTime.format(shift.openedAt.toLocal()),
      AppFormatters.moneyPlain(shift.float),
      // «—» مش «…»: المتوقع بيتحسب من حركات الوردية، ولحد ما يوصل مفيش رقم
      // نقوله — والنقطتين مكان رقم كانت بتتقري كأن الصف ناقص.
      summary == null ? '—' : AppFormatters.moneyPlain(summary.expected),
      summary?.lastMovement == null
          ? '—'
          : AppFormatters.time(summary!.lastMovement!),
      // «يوم سابق» مش «من يوم سابق»: العمود ضيق والكلمتين الزيادة كانوا
      // بيتقصوا لـ«من يوم سا…».
      previousDay ? 'يوم سابق' : 'مفتوحة',
    ];
  }

  List<String> _closedRow(WidgetRef ref, Shift shift) {
    final ShiftPerson person = shiftPersonOf(ref, shift);
    final double? expected = shift.expectedClosingBalance;
    final double? counted = shift.countedCash ?? shift.actualClosingBalance;
    final double? difference = shift.variance ??
        (counted == null || expected == null ? null : counted - expected);
    final ShiftDifferenceKind? kind = shiftDifferenceKindOf(difference);
    // يوم/شهر + الساعة بس: التاريخ الكامل («2026/12/16 04:04 م») بيتقص في
    // عمودين جنب بعض على 1366.
    final DateFormat dayTime = DateFormat('dd/MM HH:mm', 'en_US');
    return <String>[
      '${person.name} · ${person.role}',
      dayTime.format(shift.openedAt.toLocal()),
      shift.closedAt == null
          ? '—'
          : dayTime.format(shift.closedAt!.toLocal()),
      // أرقام من غير رمز العملة: العمود ضاق بعد ما زاد «فتح»، والعملة
      // مكتوبة في عنوان الشاشة وفي باقي الجداول.
      expected == null ? '—' : AppFormatters.moneyPlain(expected),
      counted == null ? '—' : AppFormatters.moneyPlain(counted),
      difference == null ? '—' : AppFormatters.moneyPlain(difference),
      shiftDifferenceLabel(kind),
    ];
  }
}
