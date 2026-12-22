// lib/features/visits/presentation/pages/visits_page.dart

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_feedback.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/role_gate.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../employees/domain/entities/sales_rep.dart';
import '../../../employees/presentation/providers/sales_rep_providers.dart';
import '../../data/repositories/visits_repository.dart';
import '../../domain/entities/visit_entities.dart';
import '../widgets/remove_from_plan_dialog.dart';
import 'reps_map_page.dart';

import '../providers/visits_providers.dart';
import '../widgets/add_to_plan_sheet.dart';
import '../widgets/visit_widgets.dart';
/// شيل صف من خطة يوم: تأكيد → RPC → إعادة تحميل صريحة.
///
/// مش `invalidate` وخلاص: بنستنى القراءة الجديدة ترجع قبل ما نقول للمستخدم
/// إن العملية نجحت، عشان الصف مايفضلش معروض بعد «تم».
Future<void> _removePlanRow(
  BuildContext context,
  WidgetRef ref,
  VisitPlanRow row,
) async {
  final bool confirmed = await confirmRemoveFromPlan(
    context,
    customerName: row.customerName,
    repName: row.salesRepName.isEmpty ? 'المندوب' : row.salesRepName,
    dateLabel: AppFormatters.date(row.planDate),
  );
  if (!confirmed || !context.mounted) {
    return;
  }

  try {
    await ref.read(visitsRepositoryProvider).removePlanRow(row.planId);
    // القايمة والعدادات حاجتين مختلفين: الصف بييجي من visitsPlanProvider،
    // والرقم فوق (شيب اليوم + كارت «الخطة») بييجي من visitsWeekProvider.
    // تنضيف واحد بس كان بيخلي الصف يختفي والرقم يفضل قديم — «الزرار شغال»
    // بس الرقم بيقول العكس.
    ref.invalidate(visitsPlanProvider);
    ref.invalidate(visitsWeekProvider);
    await Future.wait(<Future<void>>[
      ref.read(visitsPlanProvider.future),
      ref.read(visitsWeekProvider.future),
    ]);
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('اتشال من الخطة')),
    );
  } on Object catch (error) {
    if (!context.mounted) {
      return;
    }
    showAppError(context, '$error');
  }
}

/// خطة الزيارات والمتابعة لكل المناديب من «حسابي».
///
/// نفس البيانات اللي تطبيق المندوب بيشتغل عليها، بس من ناحية المدير: يختار
/// مندوب أو يشوف الكل، يقرا خطة اليوم والأسبوع، ويتابع اللي فات.
class VisitsPage extends ConsumerStatefulWidget {
  const VisitsPage({super.key});

  @override
  ConsumerState<VisitsPage> createState() => _VisitsPageState();
}

class _VisitsPageState extends ConsumerState<VisitsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      appBar: AppBar(
        title: const Text('الزيارات'),
        actions: <Widget>[
          // مواقع الزيارات: مالك/أدمن بس.
          if (RoleGate.allows(
              ref.watch(currentMemberProvider).valueOrNull,
              const <String>['owner', 'admin']))
            IconButton(
              tooltip: 'مواقع الزيارات',
              icon: const Icon(Icons.map_outlined),
              onPressed: () => Navigator.of(context).push(RepsMapPage.route()),
            ),
        ],
      ),
      body: Column(
        children: <Widget>[
          const VisitRepFilterBar(),
          TabBar(
            controller: _tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: const <Widget>[
              Tab(text: 'خطة اليوم'),
              Tab(text: 'المتابعة'),
              Tab(text: 'السجل'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: const <Widget>[
                _PlanTab(),
                _FollowupsTab(),
                _HistoryTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// خطة اليوم / الأسبوع
// ---------------------------------------------------------------------------
class _PlanTab extends ConsumerStatefulWidget {
  const _PlanTab();

  @override
  ConsumerState<_PlanTab> createState() => _PlanTabState();
}

class _PlanTabState extends ConsumerState<_PlanTab> {
  bool _week = false;

  String? _selectedRepName() {
    final String? repId = ref.read(visitsRepFilterProvider);
    if (repId == null) return null;
    final List<SalesRep> reps =
        ref.read(salesRepsProvider).valueOrNull ?? const <SalesRep>[];
    for (final SalesRep rep in reps) {
      if (rep.id == repId) return rep.fullName;
    }
    return null;
  }

  Future<void> _addToPlan() async {
    final String? repId = ref.read(visitsRepFilterProvider);
    final String? repName = _selectedRepName();
    if (repId == null || repName == null) {
      showAppMessage(
        context,
        'اختار مندوب الأول عشان تضيف العميل لخطته.',
        kind: AppMessageKind.error,
      );
      return;
    }
    await showAddToPlanSheet(
      context,
      salesRepId: repId,
      salesRepName: repName,
      day: ref.read(visitsDayProvider),
    );
  }

  @override
  Widget build(BuildContext context) {
    final DateTime selectedDay = ref.watch(visitsDayProvider);
    final AsyncValue<List<VisitDayStat>> weekAsync =
        ref.watch(visitsWeekProvider);

    VisitDayStat? stat;
    final List<VisitDayStat> stats =
        weekAsync.valueOrNull ?? const <VisitDayStat>[];
    for (final VisitDayStat item in stats) {
      if (DateUtils.isSameDay(item.day, selectedDay)) stat = item;
    }

    return Column(
      children: <Widget>[
        VisitWeekStrip(
          start: visitsWeekStart(selectedDay),
          stats: stats,
          unknown: weekAsync.hasError ||
              (weekAsync.isLoading && !weekAsync.hasValue),
          selectedDay: selectedDay,
          onSelect: (DateTime day) =>
              ref.read(visitsDayProvider.notifier).state = day,
        ),
        VisitStatsRow(
          stat: stat,
          failed: weekAsync.hasError,
          loading: weekAsync.isLoading && !weekAsync.hasValue,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s14,
            vertical: AppSpacing.s6,
          ),
          child: Row(
            children: <Widget>[
              ChoiceChip(
                label: const Text('اليوم'),
                selected: !_week,
                showCheckmark: false,
                onSelected: (bool _) => setState(() => _week = false),
              ),
              const SizedBox(width: AppSpacing.s6),
              ChoiceChip(
                label: const Text('الأسبوع'),
                selected: _week,
                showCheckmark: false,
                onSelected: (bool _) => setState(() => _week = true),
              ),
              const Spacer(),
              Text(
                AppFormatters.date(selectedDay),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        Expanded(
          child: _week ? const _WeekPlanList() : const _DayPlanList(),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s14,
              AppSpacing.s8,
              AppSpacing.s14,
              AppSpacing.s12,
            ),
            child: AppButton(
              label: 'أضف عميل للخطة',
              icon: Icons.add,
              expanded: true,
              onPressed: _addToPlan,
            ),
          ),
        ),
      ],
    );
  }
}

class _DayPlanList extends ConsumerWidget {
  const _DayPlanList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<VisitPlanRow>> planAsync =
        ref.watch(visitsPlanProvider);

    return planAsync.when(
      loading: () => const AppLoader(),
      error: (Object error, StackTrace _) => AppErrorView(
        title: 'تعذّر تحميل الخطة',
        message: _messageWithDetail(
          _bodyText('تعذّر تحميل الخطة', error),
          error,
        ),
        retryLabel: 'إعادة المحاولة',
        // الزرار كان بينضّف الخطة بس، والعدّادات فوقه — اللي هي نفسها فشلت —
        // بتفضل على حالها. ضغطة واحدة بقت بتنضّف الاتنين.
        onRetry: () => _retry(ref, <ProviderOrFamily>[
          visitsPlanProvider,
          visitsWeekProvider,
        ]),
      ),
      data: (List<VisitPlanRow> rows) {
        if (rows.isEmpty) {
          return const AppEmptyView(
            icon: Icons.event_available_outlined,
            title: 'مفيش خطة لليوم ده',
            message: 'ضيف عميل للخطة أو غيّر اليوم من شريط الأسبوع.',
          );
        }
        final bool showRep = ref.watch(visitsRepFilterProvider) == null;
        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(visitsPlanProvider);
            ref.invalidate(visitsWeekProvider);
            await ref.read(visitsPlanProvider.future);
          },
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s14,
              AppSpacing.s4,
              AppSpacing.s14,
              AppSpacing.s16,
            ),
            itemCount: rows.length,
            itemBuilder: (BuildContext context, int index) => VisitPlanTile(
              row: rows[index],
              showRepName: showRep,
              onRemove: () => _removePlanRow(context, ref, rows[index]),
            ),
          ),
        );
      },
    );
  }
}

class _WeekPlanList extends ConsumerWidget {
  const _WeekPlanList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<Map<DateTime, List<VisitPlanRow>>> weekAsync =
        ref.watch(visitsWeekPlanProvider);
    final bool showRep = ref.watch(visitsRepFilterProvider) == null;
    final ThemeData theme = Theme.of(context);

    return weekAsync.when(
      loading: () => const AppLoader(),
      error: (Object error, StackTrace _) => AppErrorView(
        title: 'تعذّر تحميل خطة الأسبوع',
        message: _messageWithDetail(
          _bodyText('تعذّر تحميل خطة الأسبوع', error),
          error,
        ),
        retryLabel: 'إعادة المحاولة',
        onRetry: () => _retry(ref, <ProviderOrFamily>[
          visitsWeekPlanProvider,
          visitsWeekProvider,
        ]),
      ),
      data: (Map<DateTime, List<VisitPlanRow>> days) {
        final List<DateTime> ordered = days.keys.toList()..sort();
        final bool allEmpty =
            ordered.every((DateTime day) => (days[day] ?? const <VisitPlanRow>[]).isEmpty);
        if (allEmpty) {
          return const AppEmptyView(
            icon: Icons.event_available_outlined,
            title: 'مفيش خطة في الأسبوع ده',
            message: 'ضيف عملاء للخطة أو وزّعهم على المناديب.',
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.s14,
            AppSpacing.s4,
            AppSpacing.s14,
            AppSpacing.s16,
          ),
          children: <Widget>[
            for (final DateTime day in ordered)
              if ((days[day] ?? const <VisitPlanRow>[]).isNotEmpty) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.only(
                    top: AppSpacing.s8,
                    bottom: AppSpacing.s6,
                  ),
                  child: Text(
                    '${kVisitWeekdayLabels[visitWeekdayOf(day)]} · ${AppFormatters.date(day)}',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                for (final VisitPlanRow row in days[day] ?? const <VisitPlanRow>[])
                  VisitPlanTile(
                    row: row,
                    showRepName: showRep,
                    onRemove: () => _removePlanRow(context, ref, row),
                  ),
              ],
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// المتابعة
// ---------------------------------------------------------------------------
class _FollowupsTab extends ConsumerStatefulWidget {
  const _FollowupsTab();

  @override
  ConsumerState<_FollowupsTab> createState() => _FollowupsTabState();
}

class _FollowupsTabState extends ConsumerState<_FollowupsTab> {
  bool _missedOnly = false;

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<VisitFollowupRow>> rowsAsync =
        ref.watch(visitsFollowupsProvider);

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s14,
            vertical: AppSpacing.s8,
          ),
          child: Row(
            children: <Widget>[
              ChoiceChip(
                label: const Text('محتاج زيارة'),
                selected: !_missedOnly,
                showCheckmark: false,
                onSelected: (bool _) => setState(() => _missedOnly = false),
              ),
              const SizedBox(width: AppSpacing.s6),
              ChoiceChip(
                label: const Text('مخطط ما تمش'),
                selected: _missedOnly,
                showCheckmark: false,
                onSelected: (bool _) => setState(() => _missedOnly = true),
              ),
            ],
          ),
        ),
        Expanded(
          child: rowsAsync.when(
            // لو عندنا قايمة من اختيار سابق، فشل تحديث عابر (أو نتيجة طلب
            // اتساب بعد تبديل المندوب) ما يمسحهاش ويقلب الشاشة على «تعذّر
            // تحميل المتابعة». الخطأ بيظهر بس لما مفيش أي بيانات أصلًا.
            skipError: true,
            loading: () => const AppLoader(),
            error: (Object error, StackTrace _) => AppErrorView(
              title: 'تعذّر تحميل المتابعة',
              message: _bodyText('تعذّر تحميل المتابعة', error),
              retryLabel: 'إعادة المحاولة',
              onRetry: () => ref.invalidate(visitsFollowupsProvider),
            ),
            data: (List<VisitFollowupRow> rows) {
              final List<VisitFollowupRow> filtered = rows
                  .where((VisitFollowupRow row) =>
                      row.isMissed == _missedOnly)
                  .toList();
              if (filtered.isEmpty) {
                return AppEmptyView(
                  icon: Icons.task_alt,
                  title: _missedOnly ? 'مفيش خطط فاتت' : 'مفيش متابعات',
                  message: _missedOnly
                      ? 'كل الزيارات المخططة اتعملت.'
                      : 'كل العملاء اتزاروا في الفترة الأخيرة.',
                );
              }
              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(visitsFollowupsProvider);
                  await ref.read(visitsFollowupsProvider.future);
                },
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.s14,
                    0,
                    AppSpacing.s14,
                    AppSpacing.s16,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (BuildContext context, int index) {
                    final VisitFollowupRow row = filtered[index];
                    return VisitFollowupTile(
                      row: row,
                      onAddToPlan: () => _addToPlan(row),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _addToPlan(VisitFollowupRow row) async {
    await showAddToPlanSheet(
      context,
      salesRepId: row.salesRepId,
      salesRepName: row.salesRepName,
      day: ref.read(visitsDayProvider),
    );
    if (!mounted) return;
    // القايمة بتتحدّث بعد الإضافة: الشارة «في خطة اليوم» لازم تبان على طول،
    // مش بعد ما المدير يعمل refresh بنفسه. الشيت بيعمل invalidate برضه، بس
    // الاعتماد على ده لوحده ساب الصف بزرار «أضف للخطة» في التيست.
    ref.invalidate(visitsFollowupsProvider);
    try {
      await ref.read(visitsFollowupsProvider.future);
    } on Object {
      // الفشل هنا مش مهم: التاب بيعرض القايمة القديمة (skipError) والـrefresh
      // اليدوي لسه متاح.
    }
  }
}

// ---------------------------------------------------------------------------
// السجل
// ---------------------------------------------------------------------------
class _HistoryTab extends ConsumerWidget {
  const _HistoryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<VisitHistoryRow>> rowsAsync =
        ref.watch(visitsHistoryProvider);

    return rowsAsync.when(
      loading: () => const AppLoader(),
      error: (Object error, StackTrace _) => AppErrorView(
        title: 'تعذّر تحميل السجل',
        message: _bodyText('تعذّر تحميل السجل', error),
        retryLabel: 'إعادة المحاولة',
        onRetry: () => ref.invalidate(visitsHistoryProvider),
      ),
      data: (List<VisitHistoryRow> rows) {
        if (rows.isEmpty) {
          return const AppEmptyView(
            icon: Icons.history,
            title: 'مفيش زيارات',
            message: 'مفيش زيارات مسجلة في آخر 30 يوم.',
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(visitsHistoryProvider);
            await ref.read(visitsHistoryProvider.future);
          },
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s14,
              AppSpacing.s8,
              AppSpacing.s14,
              AppSpacing.s16,
            ),
            itemCount: rows.length,
            itemBuilder: (BuildContext context, int index) =>
                VisitHistoryTile(row: rows[index]),
          ),
        );
      },
    );
  }
}


/// الرسالة المفهومة + سبب السيرفر تحتها — **في بناء التطوير بس**.
///
/// نص قاعدة البيانات مش بيتعرض للمندوب في بناء الـrelease: رسالة `postgres`
/// خام على شاشة مستخدم حقيقي مش احترافية، وممكن تكشف أسماء جداول. لكن وقت
/// التشخيص إحنا محتاجين السبب، وإلا أي إصلاح بيبقى تخمين.
String _messageWithDetail(String message, Object error) {
  if (!kDebugMode) return message;
  final String? detail = visitsErrorDetail(error);
  if (detail == null || detail.isEmpty) return message;
  return '$message\n\n$detail';
}


/// إعادة المحاولة الحقيقية: حمولة الشركة الأول لو ناقصة، وبعدها البيانات.
///
/// الزرار كان بينضّف مزوّدات الزيارات بس. لو `currentCompany` فاضي لأن حمولة
/// الشركة نفسها فشلت أو لسه بتوصل، التنضيف بيرجّع نفس الخطأ في نفس اللحظة —
/// فالضغطة بتبان كأنها مش شغالة، والحل الوحيد كان reload كامل.
Future<void> _retry(WidgetRef ref, List<ProviderOrFamily> providers) async {
  final CompanyContextState context = ref.read(companyContextProvider);
  if (context.currentCompany == null) {
    await ref.read(companyContextProvider.notifier).refresh();
  }
  for (final ProviderOrFamily provider in providers) {
    ref.invalidate(provider);
  }
}


/// نص الرسالة تحت العنوان — بيفرق عنه.
///
/// `translateVisitsError` بترجّع نفس نص العنوان لما الخطأ مش معروف، فالشاشة
/// كانت بتعرض السطر مرتين ورا بعض («تعذّر تحميل الخطة» فوق وتحت). السطر
/// المتكرر مش بيضيف معلومة — بيخلي الشكل يبان بايظ. لو مفيش نص مختلف، بنقول
/// للمستخدم يعمل إيه.
String _bodyText(String title, Object error) {
  final String translated = translateVisitsError(error, title);
  if (translated.trim() == title.trim()) {
    return 'جرّب تاني. لو المشكلة استمرت، اقفل الشاشة وافتحها من جديد.';
  }
  return translated;
}
