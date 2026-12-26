// lib/features/visits/presentation/pages/visits_desktop_layout.dart
//
// «الزيارات» على الويندوز: شريط أرقام فوق، جدول كثيف في النص، ولوحة على
// اليمين فيها تقدّم كل مندوب وتفاصيل الصف المختار.
//
// نفس البيانات اللي شاشة الموبايل بتقراها من نفس المزوّدات — مفيش أي استعلام
// جديد ولا حساب من عندنا: أرقام الشريط بتتحسب من نفس الصفوف المعروضة، عشان
// الرقم فوق ما يخالفش الجدول تحت.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/widgets/role_gate.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../domain/entities/visit_entities.dart';
import '../../../../core/utils/arabic_plural.dart';
import '../providers/visits_providers.dart';
import '../widgets/visit_actions.dart';
import 'reps_map_page.dart';

/// التابات الثلاثة زي شاشة الموبايل — الديسكتوب مش نسخة أقل.
enum _VisitTab { plan, followups, history }

class VisitsDesktopLayout extends ConsumerStatefulWidget {
  const VisitsDesktopLayout({super.key});

  @override
  ConsumerState<VisitsDesktopLayout> createState() =>
      _VisitsDesktopLayoutState();
}

class _VisitsDesktopLayoutState extends ConsumerState<VisitsDesktopLayout> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  String _query = '';
  _VisitTab _tab = _VisitTab.plan;
  bool _week = false;
  bool _missedOnly = false;
  String? _selectedKey;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // أدوات
  // -------------------------------------------------------------------------

  static DeskBadge _planBadge(VisitPlanRow row) => row.isDone
      ? const DeskBadge(
          label: 'اتعملت',
          foreground: DeskColors.success,
          background: DeskColors.successBg,
          dot: true,
        )
      : const DeskBadge(
          label: 'مخططة',
          foreground: DeskColors.info,
          background: DeskColors.infoBg,
          dot: true,
        );

  static DeskBadge _followupBadge(VisitFollowupRow row) => row.isMissed
      ? const DeskBadge(
          label: 'خطة ما تمتش',
          foreground: DeskColors.warning,
          background: DeskColors.warningBg,
        )
      : const DeskBadge(
          label: 'محتاج زيارة',
          foreground: DeskColors.info,
          background: DeskColors.infoBg,
        );

  static String _sourceLabel(String source) => switch (source) {
        'manager' => 'المدير',
        'rep' => 'المندوب',
        _ => 'تلقائي',
      };

  Future<void> _refresh() async {
    switch (_tab) {
      case _VisitTab.plan:
        ref.invalidate(visitsPlanProvider);
        ref.invalidate(visitsWeekProvider);
        ref.invalidate(visitsWeekPlanProvider);
        try {
          await ref.read(visitsPlanProvider.future);
        } on Object {
          // الشاشة بتعرض رسالة الخطأ من الـAsyncValue نفسها.
        }
      case _VisitTab.followups:
        ref.invalidate(visitsFollowupsProvider);
        try {
          await ref.read(visitsFollowupsProvider.future);
        } on Object {
          // زي فوق.
        }
      case _VisitTab.history:
        ref.invalidate(visitsHistoryProvider);
        try {
          await ref.read(visitsHistoryProvider.future);
        } on Object {
          // زي فوق.
        }
    }
  }

  void _setDay(DateTime day) {
    ref.read(visitsDayProvider.notifier).state = day;
    _selectedKey = null;
  }

  bool _matchesQuery(List<String> fields) {
    final String query = _query.trim().toLowerCase();
    if (query.isEmpty) return true;
    for (final String field in fields) {
      if (field.toLowerCase().contains(query)) return true;
    }
    return false;
  }

  // -------------------------------------------------------------------------
  // البيانات
  // -------------------------------------------------------------------------

  List<VisitPlanRow> _planRows(AsyncValue<List<VisitPlanRow>> async) {
    if (_week) {
      final Map<DateTime, List<VisitPlanRow>> days =
          ref.watch(visitsWeekPlanProvider).valueOrNull ??
              const <DateTime, List<VisitPlanRow>>{};
      final List<DateTime> ordered = days.keys.toList()..sort();
      return <VisitPlanRow>[
        for (final DateTime day in ordered)
          for (final VisitPlanRow row in days[day] ?? const <VisitPlanRow>[])
            if (_matchesQuery(<String>[
              row.customerName,
              row.salesRepName,
              row.lastVisitText,
            ]))
              row,
      ];
    }
    final List<VisitPlanRow> rows = async.valueOrNull ?? const <VisitPlanRow>[];
    return rows
        .where((VisitPlanRow row) => _matchesQuery(<String>[
              row.customerName,
              row.salesRepName,
              row.lastVisitText,
            ]))
        .toList(growable: false);
  }

  List<VisitFollowupRow> _followupRows() {
    final List<VisitFollowupRow> rows =
        ref.watch(visitsFollowupsProvider).valueOrNull ??
            const <VisitFollowupRow>[];
    return rows
        .where((VisitFollowupRow row) => row.isMissed == _missedOnly)
        .where((VisitFollowupRow row) => _matchesQuery(<String>[
              row.customerName,
              row.salesRepName,
              row.lastVisitText,
              visitOutcomeLabel(row.lastOutcome),
            ]))
        .toList(growable: false);
  }

  List<VisitHistoryRow> _historyRows() {
    final List<VisitHistoryRow> rows =
        ref.watch(visitsHistoryProvider).valueOrNull ??
            const <VisitHistoryRow>[];
    return rows
        .where((VisitHistoryRow row) => _matchesQuery(<String>[
              row.customerName,
              row.salesRepName,
              row.outcomeLabel,
              row.invoiceNumber ?? '',
            ]))
        .toList(growable: false);
  }

  // -------------------------------------------------------------------------
  // الجدول
  // -------------------------------------------------------------------------

  List<DesktopDataColumn<VisitPlanRow>> get _planColumns =>
      <DesktopDataColumn<VisitPlanRow>>[
        if (_week)
          DesktopDataColumn<VisitPlanRow>(
            label: 'اليوم',
            width: 130,
            sortValue: (VisitPlanRow r) => r.planDate,
            cell: (BuildContext context, VisitPlanRow r) => Text(
              '${kVisitWeekdayLabels[visitWeekdayOf(r.planDate)]} · '
              '${AppFormatters.date(r.planDate)}',
              style: deskText(size: Desk.fontSize, tabular: true),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        DesktopDataColumn<VisitPlanRow>(
          label: 'العميل',
          flex: 4,
          sortValue: (VisitPlanRow r) => r.customerName,
          cell: (BuildContext context, VisitPlanRow r) => Text(
            r.customerName.isEmpty ? '—' : r.customerName,
            style: deskText(size: Desk.fontSize, weight: FontWeight.w700),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DesktopDataColumn<VisitPlanRow>(
          label: 'المندوب',
          flex: 3,
          sortValue: (VisitPlanRow r) => r.salesRepName,
          cell: (BuildContext context, VisitPlanRow r) => Text(
            r.salesRepName.isEmpty ? '—' : r.salesRepName,
            style: deskText(size: Desk.fontSize),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DesktopDataColumn<VisitPlanRow>(
          label: 'الرصيد',
          width: 110,
          align: TextAlign.end,
          sortValue: (VisitPlanRow r) => r.balance,
          cell: (BuildContext context, VisitPlanRow r) =>
              DeskMoneyText(AppFormatters.money(r.balance)),
        ),
        DesktopDataColumn<VisitPlanRow>(
          label: 'آخر زيارة',
          width: 150,
          cell: (BuildContext context, VisitPlanRow r) => Text(
            r.lastVisitText,
            style: deskText(size: Desk.fontSize, color: DeskColors.neutral),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DesktopDataColumn<VisitPlanRow>(
          label: 'الحالة',
          width: 96,
          sortValue: (VisitPlanRow r) => r.status,
          cell: (BuildContext context, VisitPlanRow r) => _planBadge(r),
        ),
      ];

  List<DesktopDataColumn<VisitFollowupRow>> get _followupColumns =>
      <DesktopDataColumn<VisitFollowupRow>>[
        DesktopDataColumn<VisitFollowupRow>(
          label: 'العميل',
          flex: 4,
          sortValue: (VisitFollowupRow r) => r.customerName,
          cell: (BuildContext context, VisitFollowupRow r) => Text(
            r.customerName.isEmpty ? '—' : r.customerName,
            style: deskText(size: Desk.fontSize, weight: FontWeight.w700),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DesktopDataColumn<VisitFollowupRow>(
          label: 'المندوب',
          flex: 3,
          sortValue: (VisitFollowupRow r) => r.salesRepName,
          cell: (BuildContext context, VisitFollowupRow r) => Text(
            r.salesRepName.isEmpty ? '—' : r.salesRepName,
            style: deskText(size: Desk.fontSize),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DesktopDataColumn<VisitFollowupRow>(
          label: 'الرصيد',
          width: 110,
          align: TextAlign.end,
          sortValue: (VisitFollowupRow r) => r.balance,
          cell: (BuildContext context, VisitFollowupRow r) =>
              DeskMoneyText(AppFormatters.money(r.balance)),
        ),
        DesktopDataColumn<VisitFollowupRow>(
          label: 'آخر زيارة',
          width: 150,
          cell: (BuildContext context, VisitFollowupRow r) => Text(
            r.lastVisitText,
            style: deskText(size: Desk.fontSize, color: DeskColors.neutral),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DesktopDataColumn<VisitFollowupRow>(
          label: 'آخر نتيجة',
          width: 100,
          sortValue: (VisitFollowupRow r) => r.lastOutcome ?? '',
          cell: (BuildContext context, VisitFollowupRow r) => Text(
            r.lastOutcome == null ? '—' : visitOutcomeLabel(r.lastOutcome),
            style: deskText(size: Desk.fontSize),
          ),
        ),
        DesktopDataColumn<VisitFollowupRow>(
          label: 'النوع',
          width: 116,
          sortValue: (VisitFollowupRow r) => r.kind,
          cell: (BuildContext context, VisitFollowupRow r) => _followupBadge(r),
        ),
        DesktopDataColumn<VisitFollowupRow>(
          label: 'في الخطة',
          width: 84,
          sortValue: (VisitFollowupRow r) => r.inTodayPlan ? 1 : 0,
          cell: (BuildContext context, VisitFollowupRow r) => r.inTodayPlan
              ? const DeskBadge(
                  label: 'مضافة',
                  foreground: DeskColors.success,
                  background: DeskColors.successBg,
                )
              : Text(
                  '—',
                  style:
                      deskText(size: Desk.fontSize, color: DeskColors.neutral),
                ),
        ),
      ];

  List<DesktopDataColumn<VisitHistoryRow>> get _historyColumns =>
      <DesktopDataColumn<VisitHistoryRow>>[
        DesktopDataColumn<VisitHistoryRow>(
          label: 'العميل',
          flex: 4,
          sortValue: (VisitHistoryRow r) => r.customerName,
          cell: (BuildContext context, VisitHistoryRow r) => Text(
            r.customerName.isEmpty ? '—' : r.customerName,
            style: deskText(size: Desk.fontSize, weight: FontWeight.w700),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DesktopDataColumn<VisitHistoryRow>(
          label: 'المندوب',
          flex: 3,
          sortValue: (VisitHistoryRow r) => r.salesRepName,
          cell: (BuildContext context, VisitHistoryRow r) => Text(
            r.salesRepName.isEmpty ? '—' : r.salesRepName,
            style: deskText(size: Desk.fontSize),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DesktopDataColumn<VisitHistoryRow>(
          label: 'النتيجة',
          width: 96,
          sortValue: (VisitHistoryRow r) => r.outcome ?? '',
          cell: (BuildContext context, VisitHistoryRow r) =>
              Text(r.outcomeLabel, style: deskText(size: Desk.fontSize)),
        ),
        DesktopDataColumn<VisitHistoryRow>(
          label: 'التحصيل',
          width: 110,
          align: TextAlign.end,
          sortValue: (VisitHistoryRow r) => r.paymentAmount ?? 0,
          cell: (BuildContext context, VisitHistoryRow r) =>
              r.paymentAmount == null || r.paymentAmount == 0
                  ? Text(
                      '—',
                      style: deskText(
                        size: Desk.fontSize,
                        color: DeskColors.neutral,
                      ),
                    )
                  : DeskMoneyText(AppFormatters.money(r.paymentAmount!)),
        ),
        DesktopDataColumn<VisitHistoryRow>(
          label: 'الفاتورة',
          width: 100,
          sortValue: (VisitHistoryRow r) => r.invoiceNumber ?? '',
          cell: (BuildContext context, VisitHistoryRow r) => Text(
            r.invoiceNumber ?? '—',
            style: deskText(size: Desk.fontSize, tabular: true),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DesktopDataColumn<VisitHistoryRow>(
          label: 'التاريخ',
          width: 150,
          align: TextAlign.end,
          sortValue: (VisitHistoryRow r) => r.visitDate,
          cell: (BuildContext context, VisitHistoryRow r) => Text(
            AppFormatters.dateTime(r.visitDate),
            style: deskText(size: Desk.fontSize, tabular: true),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ];

  // -------------------------------------------------------------------------
  // الشريط العلوي
  // -------------------------------------------------------------------------

  List<DeskKpi> _kpis({
    required int total,
    required int done,
    required double collected,
  }) {
    final int left = total - done;
    return <DeskKpi>[
      DeskKpi('زيارات', AppFormatters.integer(total), icon: Icons.event_note),
      DeskKpi('اتعملت', AppFormatters.integer(done),
          color: DeskColors.success, icon: Icons.check_circle_outline),
      DeskKpi('متبقي', AppFormatters.integer(left < 0 ? 0 : left),
          color: DeskColors.warning, icon: Icons.pending_actions_outlined),
      DeskKpi('تحصيل', AppFormatters.money(collected),
          color: DeskColors.success, icon: Icons.payments_outlined),
    ];
  }

  Widget _planKpis(AsyncValue<List<VisitDayStat>> weekAsync) {
    final List<VisitPlanRow> rows = _planRows(ref.watch(visitsPlanProvider));
    int total;
    int done;
    double collected;
    if (_week) {
      final List<VisitDayStat> stats =
          weekAsync.valueOrNull ?? const <VisitDayStat>[];
      collected = 0;
      for (final VisitDayStat stat in stats) {
        collected += stat.collected;
      }
      total = rows.length;
      done = rows.where((VisitPlanRow r) => r.isDone).length;
    } else {
      total = rows.length;
      done = rows.where((VisitPlanRow r) => r.isDone).length;
      final List<VisitDayStat> stats =
          weekAsync.valueOrNull ?? const <VisitDayStat>[];
      final DateTime day = ref.watch(visitsDayProvider);
      collected = 0;
      for (final VisitDayStat stat in stats) {
        if (DateUtils.isSameDay(stat.day, day)) collected = stat.collected;
      }
    }
    return DesktopKpiStrip(
        items: _kpis(total: total, done: done, collected: collected));
  }

  // -------------------------------------------------------------------------
  // البناء
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<VisitPlanRow>> planAsync =
        ref.watch(visitsPlanProvider);
    final AsyncValue<List<VisitDayStat>> weekAsync =
        ref.watch(visitsWeekProvider);
    final AsyncValue<List<VisitFollowupRow>> followupsAsync =
        ref.watch(visitsFollowupsProvider);
    final AsyncValue<List<VisitHistoryRow>> historyAsync =
        ref.watch(visitsHistoryProvider);

    final DateTime day = ref.watch(visitsDayProvider);
    final bool canSeeMap = RoleGate.allows(
      ref.watch(currentMemberProvider).valueOrNull,
      const <String>['owner', 'admin'],
    );
    final String? repId = ref.watch(visitsRepFilterProvider);
    final String repLabel =
        repId == null ? 'كل المناديب' : (selectedRepName(ref) ?? 'مندوب');

    return DeskShortcuts(
      onSearch: _searchFocus.requestFocus,
      onFilter: () => setState(() {
        _tab = _VisitTab.values[(_tab.index + 1) % _VisitTab.values.length];
        _selectedKey = null;
      }),
      onRefresh: _refresh,
      onEscape: () => setState(() => _selectedKey = null),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Desk.pagePadding,
          Desk.gap,
          Desk.pagePadding,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DeskPageBar(
              title: 'الزيارات',
              subtitle: repLabel,
              chips: <Widget>[
                DeskTopChip(
                  icon: Icons.calendar_today_outlined,
                  label: 'اليوم',
                  value: AppFormatters.date(day),
                  onTap: () => _setDay(DateUtils.dateOnly(DateTime.now())),
                ),
              ],
              actions: <Widget>[
                if (canSeeMap)
                  DeskActionButton(
                    label: 'مواقع المناديب',
                    icon: Icons.map_outlined,
                    onPressed: () =>
                        Navigator.of(context).push(RepsMapPage.route()),
                  ),
                DeskPrimaryButton(
                  label: 'أضف عميل للخطة',
                  icon: Icons.add,
                  onPressed: () => addCustomerToPlan(context, ref),
                ),
              ],
            ),
            const SizedBox(height: Desk.gap),
            DeskFilterBar(
              children: <Widget>[
                DeskSegmented<int>(
                  value: _tab.index,
                  onSelected: (int index) => setState(() {
                    _tab = _VisitTab.values[index];
                    _selectedKey = null;
                  }),
                  options: const <(int, String)>[
                    (0, 'خطة اليوم'),
                    (1, 'المتابعة'),
                    (2, 'السجل'),
                  ],
                ),
                const SizedBox(width: Desk.gap),
                if (_tab == _VisitTab.plan)
                  DeskSegmented<bool>(
                    value: _week,
                    onSelected: (bool week) => setState(() {
                      _week = week;
                      _selectedKey = null;
                    }),
                    options: const <(bool, String)>[
                      (false, 'اليوم'),
                      (true, 'الأسبوع'),
                    ],
                  ),
                if (_tab == _VisitTab.followups)
                  DeskSegmented<bool>(
                    value: _missedOnly,
                    onSelected: (bool missed) => setState(() {
                      _missedOnly = missed;
                      _selectedKey = null;
                    }),
                    options: const <(bool, String)>[
                      (false, 'محتاج زيارة'),
                      (true, 'مخطط ما تمش'),
                    ],
                  ),
                if (_tab == _VisitTab.plan && !_week) ...<Widget>[
                  const SizedBox(width: Desk.gap),
                  DeskIconAction(
                    icon: Icons.chevron_right,
                    tooltip: 'اليوم السابق',
                    onPressed: () =>
                        _setDay(day.subtract(const Duration(days: 1))),
                  ),
                  DeskIconAction(
                    icon: Icons.chevron_left,
                    tooltip: 'اليوم التالي',
                    onPressed: () => _setDay(day.add(const Duration(days: 1))),
                  ),
                ],
                const Spacer(),
                DesktopSearchBox(
                  controller: _search,
                  focusNode: _searchFocus,
                  hint: 'ابحث باسم العميل أو المندوب',
                  width: 240,
                  onChanged: (String value) => setState(() => _query = value),
                ),
                const SizedBox(width: Desk.gap),
                DeskIconAction(
                  icon: Icons.refresh,
                  tooltip: 'تحديث (F5)',
                  label: 'تحديث',
                  onPressed: _refresh,
                ),
              ],
            ),
            const SizedBox(height: Desk.gap),
            if (_tab == _VisitTab.plan) _planKpis(weekAsync),
            if (_tab == _VisitTab.followups)
              DesktopKpiStrip(
                items: <DeskKpi>[
                  DeskKpi(
                      'محتاج زيارة',
                      AppFormatters.integer((followupsAsync.valueOrNull ??
                              const <VisitFollowupRow>[])
                          .where((VisitFollowupRow r) => !r.isMissed)
                          .length),
                      icon: Icons.person_search_outlined),
                  DeskKpi(
                      'خطط ما تمتش',
                      AppFormatters.integer((followupsAsync.valueOrNull ??
                              const <VisitFollowupRow>[])
                          .where((VisitFollowupRow r) => r.isMissed)
                          .length),
                      color: DeskColors.warning,
                      icon: Icons.event_busy_outlined),
                  DeskKpi(
                      'معروض', AppFormatters.integer(_followupRows().length),
                      icon: Icons.list_alt_outlined),
                ],
              ),
            if (_tab == _VisitTab.history)
              DesktopKpiStrip(
                items: <DeskKpi>[
                  DeskKpi('زيارات (30 يوم)',
                      AppFormatters.integer(_historyRows().length),
                      icon: Icons.history),
                  DeskKpi('تحصيل', AppFormatters.money(_historyCollected()),
                      color: DeskColors.success, icon: Icons.payments_outlined),
                ],
              ),
            const SizedBox(height: Desk.gap),
            Expanded(
              child: Container(
                decoration: deskPanelDecoration(context),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                        child: _table(planAsync, followupsAsync, historyAsync)),
                    _sidePanel(planAsync),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Desk.gap),
            const DeskKeyBar(
              hints: <(String, String)>[
                ('F2', 'بحث'),
                ('F3', 'تبديل التاب'),
                ('F5', 'تحديث'),
                ('↑↓', 'تنقّل'),
                ('Esc', 'إلغاء الاختيار'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  double _historyCollected() {
    double sum = 0;
    for (final VisitHistoryRow row in _historyRows()) {
      sum += row.paymentAmount ?? 0;
    }
    return sum;
  }

  Widget _table(
    AsyncValue<List<VisitPlanRow>> planAsync,
    AsyncValue<List<VisitFollowupRow>> followupsAsync,
    AsyncValue<List<VisitHistoryRow>> historyAsync,
  ) {
    switch (_tab) {
      case _VisitTab.plan:
        if (planAsync.isLoading && !planAsync.hasValue) {
          return const DeskLoading();
        }
        if (planAsync.hasError && !planAsync.hasValue) {
          return const DeskErrorState(
            icon: Icons.event_busy_outlined,
            title: 'تعذّر تحميل الخطة',
            message: 'دوس تحديث (F5) أو جرّب تاني بعد شوية.',
            danger: true,
          );
        }
        final List<VisitPlanRow> rows = _planRows(planAsync);
        return DesktopDataTable<VisitPlanRow>(
          rows: rows,
          columns: _planColumns,
          rowKey: (VisitPlanRow row) => row.planId,
          // الصف اللي اللوحة بتعرضه هو نفسه المضوّي في الجدول.
          selectedKey: _selectedPlanRow(rows)?.planId,
          onSelect: (String key) => setState(() => _selectedKey = key),
          onEscape: () => setState(() => _selectedKey = null),
          sortAscending: true,
          empty: DeskErrorState(
            icon: Icons.event_available_outlined,
            title: _week ? 'مفيش خطة في الأسبوع ده' : 'مفيش خطة لليوم ده',
            message: 'ضيف عميل للخطة أو غيّر اليوم.',
          ),
        );
      case _VisitTab.followups:
        if (followupsAsync.isLoading && !followupsAsync.hasValue) {
          return const DeskLoading();
        }
        if (followupsAsync.hasError && !followupsAsync.hasValue) {
          return const DeskErrorState(
            icon: Icons.task_alt,
            title: 'تعذّر تحميل المتابعة',
            message: 'دوس تحديث (F5) أو جرّب تاني بعد شوية.',
            danger: true,
          );
        }
        final List<VisitFollowupRow> rows = _followupRows();
        return DesktopDataTable<VisitFollowupRow>(
          rows: rows,
          columns: _followupColumns,
          rowKey: (VisitFollowupRow row) =>
              '${row.kind}:${row.customerId}:${row.planId ?? ''}',
          selectedKey: _selectedKey,
          onSelect: (String key) => setState(() => _selectedKey = key),
          onEscape: () => setState(() => _selectedKey = null),
          sortAscending: true,
          empty: DeskErrorState(
            icon: Icons.task_alt,
            title: _missedOnly ? 'مفيش خطط فاتت' : 'مفيش متابعات',
            message: _missedOnly
                ? 'كل الزيارات المخططة اتعملت.'
                : 'كل العملاء اتزاروا في الفترة الأخيرة.',
          ),
        );
      case _VisitTab.history:
        if (historyAsync.isLoading && !historyAsync.hasValue) {
          return const DeskLoading();
        }
        if (historyAsync.hasError && !historyAsync.hasValue) {
          return const DeskErrorState(
            icon: Icons.history,
            title: 'تعذّر تحميل السجل',
            message: 'دوس تحديث (F5) أو جرّب تاني بعد شوية.',
            danger: true,
          );
        }
        final List<VisitHistoryRow> rows = _historyRows();
        return DesktopDataTable<VisitHistoryRow>(
          rows: rows,
          columns: _historyColumns,
          rowKey: (VisitHistoryRow row) => row.id,
          selectedKey: _selectedKey,
          onSelect: (String key) => setState(() => _selectedKey = key),
          onEscape: () => setState(() => _selectedKey = null),
          sortAscending: false,
          empty: const DeskErrorState(
            icon: Icons.history,
            title: 'مفيش زيارات',
            message: 'مفيش زيارات مسجلة في آخر 30 يوم.',
          ),
        );
    }
  }

  // -------------------------------------------------------------------------
  // اللوحة الجانبية
  // -------------------------------------------------------------------------

  Widget _sidePanel(AsyncValue<List<VisitPlanRow>> planAsync) {
    if (_tab == _VisitTab.followups) {
      return _followupDetail();
    }
    if (_tab == _VisitTab.history) {
      return _historyDetail();
    }
    return _planPanel(planAsync);
  }

  Widget _planPanel(AsyncValue<List<VisitPlanRow>> planAsync) {
    final List<VisitPlanRow> rows = _planRows(planAsync);
    final String? repId = ref.watch(visitsRepFilterProvider);

    // تقدّم كل مندوب: من نفس صفوف اليوم المعروضة، مش استعلام تاني.
    final Map<String, ({String name, int total, int done})> byRep =
        <String, ({String name, int total, int done})>{};
    for (final VisitPlanRow row in rows) {
      final ({String name, int total, int done})? current =
          byRep[row.salesRepId];
      byRep[row.salesRepId] = (
        name: row.salesRepName.isEmpty ? 'مندوب' : row.salesRepName,
        total: (current?.total ?? 0) + 1,
        done: (current?.done ?? 0) + (row.isDone ? 1 : 0),
      );
    }
    final List<({String id, String name, int total, int done})> reps = <({
      String id,
      String name,
      int total,
      int done
    })>[
      for (final MapEntry<String, ({String name, int total, int done})> entry
          in byRep.entries)
        (
          id: entry.key,
          name: entry.value.name,
          total: entry.value.total,
          done: entry.value.done,
        ),
    ]..sort((({String id, String name, int total, int done}) a,
            ({String id, String name, int total, int done}) b) =>
        b.total.compareTo(a.total));

    final VisitPlanRow? selected = _selectedPlanRow(rows);

    return DeskSidePanel(
      width: 300,
      title: 'المناديب',
      subtitle: '${arabicPlural(reps.length, one: 'مندوب واحد', two: 'مندوبين', few: 'مناديب', many: 'مندوب')} · '
          '${arabicPlural(rows.length, one: 'زيارة واحدة', two: 'زيارتين', few: 'زيارات', many: 'زيارة')}',
      actions: <Widget>[
        if (repId != null)
          DeskIconAction(
            icon: Icons.clear_all,
            tooltip: 'كل المناديب',
            onPressed: () =>
                ref.read(visitsRepFilterProvider.notifier).state = null,
          ),
      ],
      children: <Widget>[
        if (reps.isEmpty)
          const DeskErrorState(
            icon: Icons.people_outline,
            title: 'مفيش مناديب في الخطة',
            message: 'ضيف عميل للخطة عشان يظهر تقدّم المندوب.',
          )
        else
          for (final ({String id, String name, int total, int done}) rep
              in reps)
            _repProgress(
              rep.id,
              rep.name,
              rep.done,
              rep.total,
              selected: repId == rep.id,
            ),
        const Divider(height: 18),
        if (selected == null)
          const DeskErrorState(
            icon: Icons.touch_app_outlined,
            title: 'اختر زيارة',
            message: 'اختار صف من الجدول تشوف تفاصيله.',
          )
        else ...<Widget>[
          DeskDetailRow(
            label: 'العميل',
            value: selected.customerName.isEmpty ? '—' : selected.customerName,
            strong: true,
            divider: true,
          ),
          DeskDetailRow(
            label: 'المندوب',
            value: selected.salesRepName.isEmpty ? '—' : selected.salesRepName,
            divider: true,
          ),
          DeskDetailRow(
            label: 'الرصيد',
            value: AppFormatters.money(selected.balance),
            divider: true,
          ),
          DeskDetailRow(
            label: 'آخر زيارة',
            value: selected.lastVisitText,
            divider: true,
          ),
          DeskDetailRow(
            label: 'مصدر الخطة',
            value: _sourceLabel(selected.source),
            divider: true,
          ),
          DeskDetailRow(
            label: 'الحالة',
            value: selected.isDone ? 'اتعملت' : 'مخططة',
            color: selected.isDone ? DeskColors.success : DeskColors.info,
            divider: true,
          ),
          const SizedBox(height: Desk.gap),
          DeskActionButton(
            label: 'شيل من الخطة',
            icon: Icons.remove_circle_outline,
            onPressed: () => removeVisitPlanRow(context, ref, selected),
          ),
        ],
      ],
    );
  }

  Widget _repProgress(
    String repId,
    String name,
    int done,
    int total, {
    bool selected = false,
  }) {
    final double ratio = total == 0 ? 0 : done / total;
    return InkWell(
      onTap: () => ref.read(visitsRepFilterProvider.notifier).state =
          selected ? null : repId,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Desk.cellPadding,
          vertical: Desk.hairGap + 2,
        ),
        decoration: BoxDecoration(
          color: selected ? DeskColors.rowSelected : null,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    name,
                    style: deskText(
                      size: Desk.fontSize,
                      weight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${AppFormatters.integer(done)}/${AppFormatters.integer(total)}',
                  style: deskText(
                    size: Desk.smallFontSize,
                    color: DeskColors.neutral,
                    tabular: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Desk.hairGap + 2),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 4,
                backgroundColor: DeskColors.neutralBg,
                valueColor:
                    const AlwaysStoppedAnimation<Color>(DeskColors.success),
              ),
            ),
          ],
        ),
      ),
    );
  }

  VisitPlanRow? _selectedPlanRow(List<VisitPlanRow> rows) {
    if (rows.isEmpty) return null;
    // زي باقي شاشات الديسكتوب: أول صف مختار افتراضيًا، عشان اللوحة تبقى
    // فيها تفاصيل من أول لحظة بدل «اختر زيارة».
    if (_selectedKey == null) return rows.first;
    for (final VisitPlanRow row in rows) {
      if (row.planId == _selectedKey) return row;
    }
    return null;
  }

  Widget _followupDetail() {
    VisitFollowupRow? selected;
    for (final VisitFollowupRow row in _followupRows()) {
      if ('${row.kind}:${row.customerId}:${row.planId ?? ''}' == _selectedKey) {
        selected = row;
        break;
      }
    }
    if (selected == null) {
      return const DeskSidePanel(
        width: 300,
        title: 'تفاصيل المتابعة',
        empty: DeskErrorState(
          icon: Icons.touch_app_outlined,
          title: 'اختر عميل',
          message: 'اختار صف من الجدول تشوف تفاصيله.',
        ),
      );
    }
    return DeskSidePanel(
      width: 300,
      title: 'تفاصيل المتابعة',
      subtitle: selected.salesRepName.isEmpty ? null : selected.salesRepName,
      badges: <Widget>[_followupBadge(selected)],
      children: <Widget>[
        DeskDetailRow(
          label: 'العميل',
          value: selected.customerName.isEmpty ? '—' : selected.customerName,
          strong: true,
          divider: true,
        ),
        DeskDetailRow(
          label: 'الرصيد',
          value: AppFormatters.money(selected.balance),
          divider: true,
        ),
        DeskDetailRow(
          label: 'آخر زيارة',
          value: selected.lastVisitText,
          divider: true,
        ),
        DeskDetailRow(
          label: 'آخر نتيجة',
          value: selected.lastOutcome == null
              ? '—'
              : visitOutcomeLabel(selected.lastOutcome),
          divider: true,
        ),
        if (selected.planDate != null)
          DeskDetailRow(
            label: 'تاريخ الخطة',
            value: AppFormatters.date(selected.planDate!),
            divider: true,
          ),
        const SizedBox(height: Desk.gap),
        if (selected.inTodayPlan)
          const DeskBadge(
            label: 'في خطة اليوم',
            foreground: DeskColors.success,
            background: DeskColors.successBg,
            dot: true,
          )
        else
          DeskActionButton(
            label: 'أضف للخطة',
            icon: Icons.add,
            primary: true,
            onPressed: () => addFollowupToPlan(context, ref, selected!),
          ),
      ],
    );
  }

  Widget _historyDetail() {
    VisitHistoryRow? selected;
    for (final VisitHistoryRow row in _historyRows()) {
      if (row.id == _selectedKey) {
        selected = row;
        break;
      }
    }
    if (selected == null) {
      return const DeskSidePanel(
        width: 300,
        title: 'تفاصيل الزيارة',
        empty: DeskErrorState(
          icon: Icons.touch_app_outlined,
          title: 'اختر زيارة',
          message: 'اختار صف من الجدول تشوف تفاصيله.',
        ),
      );
    }
    return DeskSidePanel(
      width: 300,
      title: 'تفاصيل الزيارة',
      subtitle: selected.salesRepName.isEmpty ? null : selected.salesRepName,
      children: <Widget>[
        DeskDetailRow(
          label: 'العميل',
          value: selected.customerName.isEmpty ? '—' : selected.customerName,
          strong: true,
          divider: true,
        ),
        DeskDetailRow(
          label: 'النتيجة',
          value: selected.outcomeLabel,
          divider: true,
        ),
        DeskDetailRow(
          label: 'التاريخ',
          value: AppFormatters.dateTime(selected.visitDate),
          divider: true,
        ),
        DeskDetailRow(
          label: 'الفاتورة',
          value: selected.invoiceNumber ?? '—',
          divider: true,
        ),
        DeskDetailRow(
          label: 'التحصيل',
          value: selected.paymentAmount == null || selected.paymentAmount == 0
              ? '—'
              : AppFormatters.money(selected.paymentAmount!),
          divider: true,
        ),
        if ((selected.notes ?? '').trim().isNotEmpty)
          DeskDetailRow(
            label: 'ملاحظات',
            value: selected.notes!.trim(),
            divider: true,
          ),
      ],
    );
  }
}
