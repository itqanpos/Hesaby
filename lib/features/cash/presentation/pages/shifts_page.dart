// lib/features/cash/presentation/pages/shifts_page.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/desktop/desktop_bars.dart';
import '../../../../shared/widgets/desktop/desktop_table.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../domain/entities/cash_entities.dart';
import '../../domain/shift_totals.dart';
import '../providers/cash_providers.dart';
import '../widgets/close_shift_dialog.dart';
import 'shift_display_labels.dart';

/// Every shift of today, open and closed, with the numbers that matter:
/// what the drawer should hold, what was counted, and the difference.
///
/// This is the screen the shop asked for: «كل مندوب معاه كام، وقفل إزاي».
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
    // آخر حركة. الوردية المفتوحة بتحسب «المتوقع» من حركاتها، فلازم الحركات
    // تكون محدّثة.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.invalidate(todayShiftsProvider);
      ref.invalidate(shiftTransactionsProvider);
    });
  }

  /// When the reminder starts. Midnight, the moment the working day turns
  /// over, so the reminder and the refusal share one boundary: a shift from an
  /// earlier day is open, close it first. This is the only place the hour is
  /// written; a settings entry can read it from here later.
  ///
  /// The day itself is the company's day (Africa/Cairo), decided by the
  /// database when the shift was stamped, not by the phone's clock.
  static const int reminderHour = 0;

  @override
  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Shift>> shifts = ref.watch(todayShiftsProvider);
    final AsyncValue<Shift?> mine = ref.watch(activeShiftProvider);
    final List<CompanyMember> members =
        ref.watch(membersProvider).valueOrNull ?? const <CompanyMember>[];
    final CompanyMember? currentMember =
        ref.watch(currentMemberProvider).valueOrNull;
    final Map<String, String> memberNames = <String, String>{
      for (final CompanyMember member in members)
        if ((member.displayName ?? '').trim().isNotEmpty) ...<String, String>{
          member.userId: member.displayName!.trim(),
          member.id: member.displayName!.trim(),
        },
      if (currentMember != null &&
          (currentMember.displayName ?? '').trim().isNotEmpty) ...<String, String>{
        currentMember.userId: currentMember.displayName!.trim(),
        currentMember.id: currentMember.displayName!.trim(),
      },
    };

    final bool desktop = context.isDesktopOrWider;

    return AppShell(
      appBar: desktop ? null : AppBar(title: const Text('الورديات')),
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      applyHorizontalPadding: !desktop,
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(todayShiftsProvider);
          await ref.read(todayShiftsProvider.future);
        },
        child: shifts.when(
          loading: () => const AppLoader(),
          error: (Object e, StackTrace s) => AppErrorView(
            title: 'تعذّر تحميل الورديات',
            message: 'حاول مرة أخرى.',
            onRetry: () => ref.invalidate(todayShiftsProvider),
          ),
          data: (List<Shift> list) {
            final Map<String, String> shiftLabels =
                buildShiftDisplayLabels(shifts: list, memberNames: memberNames);
            final DateTime now = DateTime.now();
            final bool previousDayOpen = list.any(
              (Shift s) => s.isOpen && s.isFromPreviousDay(now),
            );
            final bool lateOpen = previousDayOpen ||
                (now.hour >= reminderHour && list.any((Shift s) => s.isOpen));
            if (context.isDesktopOrWider) {
              return _DesktopShifts(
                shifts: list,
                labels: shiftLabels,
                mine: mine.valueOrNull,
                lateOpen: lateOpen,
                onRefresh: () async {
                  ref.invalidate(todayShiftsProvider);
                  await ref.read(todayShiftsProvider.future);
                },
              );
            }
            if (list.isEmpty) {
              return ListView(
                children: const <Widget>[
                  SizedBox(height: 120),
                  Center(child: Text('لا توجد ورديات اليوم.')),
                ],
              );
            }
            return ListView(
              padding: const EdgeInsets.all(12),
              children: <Widget>[
                if (lateOpen)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: <Widget>[
                          const Icon(Icons.notifications_active),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'وردية لسه مفتوحة. اقفلها بالمعدود والفرق قبل آخر اليوم، '
                              'وإلا أول حركة كاش بكرة هتتوقف لحد ما تقفلها.',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                for (final Shift shift in list)
                  _ShiftTile(
                    shift: shift,
                    label: shiftLabels[shift.id] ?? 'كاشير/مندوب',
                    mine: mine.valueOrNull,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ShiftTile extends ConsumerWidget {
  const _ShiftTile({required this.shift, required this.label, this.mine});
  final Shift shift;
  final String label;
  final Shift? mine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final bool isMine = mine?.id == shift.id;

    // وردية مفتوحة: «المتوقع» بيتحسب لحظيًا من حركاتها بنفس معادلة الإقفال،
    // وبيتحدّث مع أي حركة أو ريفريش. قبل كده كان بيرجع للافتتاحي، فالكاشير
    // يدخّل المعدود على رقم غلط والفرق يطلع وهمي وقت الإقفال.
    // وردية مقفولة: الرقم المخزّن وقت الإقفال هو الحقيقة اللي اتطبع واتعتمد.
    // مصدر واحد للمتوقع: نفس المزوّد اللي الجدول والديالوج بيستخدموه.
    // الحركات لسه بتتحمّل أو فشلت: مفيش رقم. الافتتاحي **مش** «متوقع».
    final double? expected = shift.isOpen
        ? ref
            .watch(shiftExpectedProvider((
              shiftId: shift.id,
              openingBalance: shift.openingBalance,
            )))
            .valueOrNull
        : shift.expectedClosingBalance;
    final double? counted = shift.countedCash ?? shift.actualClosingBalance;
    final double? variance = shift.variance ??
        (counted == null || expected == null ? null : counted - expected);

    // الضغط على الصف بيفتح تقرير الوردية (الحركات + المتوقع + المعدود +
    // الفرق). قبل كده الصف كان Card من غير onTap، فالضغط على أي جزء منه
    // مكانش بيعمل حاجة.
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.pushNamed(
          AppRouter.shiftReportName,
          pathParameters: <String, String>{'id': shift.id},
        ),
        child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  shift.isOpen ? Icons.lock_open : Icons.lock,
                  size: 18,
                  color: shift.isOpen ? theme.colorScheme.primary : null,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    isMine && !label.startsWith('كاشير/مندوب')
                        ? '$label · ورديتي'
                        : label,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(shift.isOpen ? 'مفتوحة' : 'مقفولة'),
                ),
                // علامة إن الصف بيتفتح على تقرير الوردية والطباعة.
                Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: theme.colorScheme.outline,
                ),
              ],
            ),
            const SizedBox(height: 8),
            _Row(label: 'الافتتاحي', value: AppFormatters.money(shift.float)),
            _Row(
              label: 'المتوقع',
              value: expected == null ? '—' : AppFormatters.money(expected),
            ),
            if (counted != null) _Row(label: 'المعدود', value: AppFormatters.money(counted)),
            if (variance != null)
              _Row(
                label: 'الفرق',
                value: AppFormatters.money(variance),
                emphasise: variance.abs() > 0.001,
                negative: variance < 0,
              ),
            if (shift.isOpen) ...<Widget>[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: AppButton(
                  label: 'اقفل الوردية',
                  icon: Icons.stop_circle_outlined,
                  variant: AppButtonVariant.outline,
                  onPressed: () async {
                    final Shift? closed = await showCloseShiftDialog(context: context, shift: shift);
                    if (closed != null) {
                      ref.invalidate(todayShiftsProvider);
                      await ref.read(todayShiftsProvider.future);
                    }
                  },
                ),
              ),
            ],
          ],
        ),
      ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.emphasise = false, this.negative = false});
  final String label;
  final String value;
  final bool emphasise;
  final bool negative;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color? color = !emphasise
        ? null
        : (negative ? theme.colorScheme.error : theme.colorScheme.primary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: <Widget>[
          Text(label, style: theme.textTheme.bodySmall),
          const Spacer(),
          Text(value, style: theme.textTheme.bodyMedium?.copyWith(color: color, fontWeight: emphasise ? FontWeight.bold : null)),
        ],
      ),
    );
  }
}

// ============================================================================
// Desktop
// ============================================================================

/// الورديات على شاشة الويندوز: كل ورديات اليوم في جدول واحد، بأرقام تسمح
/// للمالك يقارن المتوقع بالمعدود في صف واحد بدل ما يفتح كل وردية لوحدها.
class _DesktopShifts extends ConsumerWidget {
  const _DesktopShifts({
    required this.shifts,
    required this.labels,
    required this.mine,
    required this.lateOpen,
    required this.onRefresh,
  });

  final List<Shift> shifts;
  final Map<String, String> labels;
  final Shift? mine;
  final bool lateOpen;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DateTime now = DateTime.now();

    // المتوقع لكل وردية من حركاتها، من نفس المزوّد اللي الديالوج وكارت الخزنة
    // بيستخدموه. الوردية المفتوحة اللي حركاتها لسه ما وصلتش = `null`، ومش
    // بتتعد في الإجمالي بدل ما تتحسب بالافتتاحي.
    double expectedTotal = 0;
    double countedTotal = 0;
    double varianceTotal = 0;
    int openCount = 0;
    final Map<String, double?> expectedById = <String, double?>{};
    for (final Shift shift in shifts) {
      final double? expected = _expected(ref, shift);
      expectedById[shift.id] = expected;
      final double? counted = shift.countedCash ?? shift.actualClosingBalance;
      final double? variance = shift.variance ??
          (counted == null || expected == null ? null : counted - expected);
      if (expected != null) expectedTotal += expected;
      if (counted != null) countedTotal += counted;
      if (variance != null) varianceTotal += variance;
      if (shift.isOpen) openCount++;
    }

    return CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.f5): () => onRefresh(),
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
                    onPressed: () => onRefresh(),
                  ),
                  const SizedBox(width: 6),
                  DesktopBarButton(
                    icon: Icons.assessment_outlined,
                    label: 'تقارير الخزنة',
                    onPressed: () =>
                        context.pushNamed(AppRouter.cashReportsName),
                  ),
                ],
              ),
              DesktopKpiStrip(
                items: <DesktopKpi>[
                  DesktopKpi('ورديات', '${shifts.length}'),
                  DesktopKpi(
                    'مفتوحة',
                    '$openCount',
                    tone: openCount > 0
                        ? DesktopKpiTone.warning
                        : DesktopKpiTone.neutral,
                  ),
                  DesktopKpi(
                    'إجمالي المتوقع',
                    AppFormatters.money(expectedTotal),
                    tone: DesktopKpiTone.primary,
                    emphasized: true,
                  ),
                  DesktopKpi(
                    'إجمالي المعدود',
                    AppFormatters.money(countedTotal),
                  ),
                  DesktopKpi(
                    'إجمالي الفرق',
                    AppFormatters.money(varianceTotal),
                    tone: varianceTotal.abs() > 0.001
                        ? DesktopKpiTone.danger
                        : DesktopKpiTone.success,
                  ),
                ],
              ),
              if (lateOpen)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  color: scheme.errorContainer,
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.notifications_active,
                        size: 16,
                        color: scheme.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'وردية لسه مفتوحة. اقفلها بالمعدود والفرق قبل آخر '
                          'اليوم، وإلا أول حركة كاش بكرة هتتوقف لحد ما تقفلها.',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(
                        child: DesktopTable(
                          fillHeight: true,
                          columns: const <DesktopTableColumn>[
                            DesktopTableColumn(label: 'الكاشير', flex: 3),
                            DesktopTableColumn(label: 'فتح', flex: 2),
                            DesktopTableColumn(label: 'قفل', flex: 2),
                            DesktopTableColumn(
                              label: 'الافتتاحي',
                              flex: 2,
                              align: TextAlign.end,
                            ),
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
                            DesktopTableColumn(label: 'الحالة', flex: 2),
                          ],
                          rows: <List<String>>[
                            for (final Shift shift in shifts)
                              _row(shift, expectedById[shift.id]),
                          ],
                          rowHeight: 30,
                          emptyMessage: 'لا توجد ورديات اليوم.',
                          // الصفوف بنفس ترتيب [shifts]، فالضغط على صف بيفتح
                          // تقرير نفس الوردية بعد أي ترتيب للأعمدة.
                          onRowTap: (int index) {
                            if (index >= shifts.length) return;
                            context.pushNamed(
                              AppRouter.shiftReportName,
                              pathParameters: <String, String>{
                                'id': shifts[index].id,
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const DesktopShortcutBar(
                hints: <(String, String)>[
                  ('F5', 'تحديث'),
                  ('Enter', 'فتح تقرير الوردية'),
                ],
              ),
            ],
        ),
      ),
    );
  }

  /// المتوقع لوردية: المخزّن لو مقفولة، والحيّ من الحركات لو مفتوحة.
  double? _expected(WidgetRef ref, Shift shift) {
    if (!shift.isOpen) return shift.expectedClosingBalance;
    return ref
        .watch(shiftExpectedProvider((
          shiftId: shift.id,
          openingBalance: shift.openingBalance,
        )))
        .valueOrNull;
  }

  List<String> _row(Shift shift, double? expected) {
    final double? counted = shift.countedCash ?? shift.actualClosingBalance;
    final double? variance = shift.variance ??
        (counted == null || expected == null ? null : counted - expected);
    final String label = labels[shift.id] ?? 'كاشير/مندوب';
    final bool isMine = mine?.id == shift.id;
    return <String>[
      isMine && !label.startsWith('كاشير/مندوب') ? '$label · ورديتي' : label,
      AppFormatters.dateTime(shift.openedAt),
      shift.closedAt == null ? '—' : AppFormatters.dateTime(shift.closedAt!),
      AppFormatters.money(shift.float),
      expected == null ? '—' : AppFormatters.money(expected),
      counted == null ? '—' : AppFormatters.money(counted),
      variance == null ? '—' : AppFormatters.money(variance),
      shift.isOpen ? 'مفتوحة' : 'مقفولة',
    ];
  }
}
