// lib/features/visits/presentation/providers/visits_providers.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../companies/domain/entities/company.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../employees/domain/entities/sales_rep.dart';
import '../../../employees/presentation/providers/sales_rep_providers.dart';
import '../../data/repositories/visits_repository.dart';
import '../../domain/entities/visit_entities.dart';

final visitsRepositoryProvider = Provider<VisitsRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return VisitsRepository(client);
});

/// المندوب المختار في الشاشة. `null` = كل المناديب.
final visitsRepFilterProvider = StateProvider<String?>((ref) => null);

/// اليوم المعروض في تاب الخطة.
final visitsDayProvider =
    StateProvider<DateTime>((ref) => DateUtils.dateOnly(DateTime.now()));

/// أول يوم في الأسبوع المعروض — السبت، زي أسبوع الشغل في مصر.
DateTime visitsWeekStart(DateTime day) {
  final DateTime date = DateUtils.dateOnly(day);
  // السبت = 0، الأحد = 1 … الجمعة = 6 (DateTime: الاثنين = 1 … الأحد = 7).
  final int back = (date.weekday + 1) % 7;
  return date.subtract(Duration(days: back));
}

/// خطة اليوم المختار.
final visitsPlanProvider =
    FutureProvider.autoDispose<List<VisitPlanRow>>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) {
    // «الشركة لسه ما اتحمّلتش» مش «مفيش خطة». لو الحمولة نفسها لسه بتوصل أو
    // فشلت، الرسالة لازم تقول كده — والزرار يعيد تحميلها هي الأول.
    final CompanyContextState ctx = ref.read(companyContextProvider);
    throw VisitsContextNotReadyException(
      hasError: ctx.status == CompanyContextStatus.error,
    );
  }
  final DateTime day = ref.watch(visitsDayProvider);
  final String? repId = ref.watch(visitsRepFilterProvider);
  return ref
      .read(visitsRepositoryProvider)
      .plan(companyId: companyId, day: day, salesRepId: repId);
});

/// أرقام الأسبوع (7 أيام) للشريط والإحصاء.
final visitsWeekProvider =
    FutureProvider.autoDispose<List<VisitDayStat>>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) {
    // «الشركة لسه ما اتحمّلتش» مش «مفيش خطة». لو الحمولة نفسها لسه بتوصل أو
    // فشلت، الرسالة لازم تقول كده — والزرار يعيد تحميلها هي الأول.
    final CompanyContextState ctx = ref.read(companyContextProvider);
    throw VisitsContextNotReadyException(
      hasError: ctx.status == CompanyContextStatus.error,
    );
  }
  final DateTime day = ref.watch(visitsDayProvider);
  final String? repId = ref.watch(visitsRepFilterProvider);

  // العدادات بتعدّ صفوف `rep_visit_plan`، والصفوف دي مش موجودة غير لما
  // `get_company_visit_plan` تولّدها (`ensure_rep_visit_plan` جواها). من غير
  // الترتيب ده: لو نداء الأسبوع سبق نداء الخطة على أول تحميل، بيرجع 7 أيام
  // أصفار، وما بيعيدش لوحده — الكاشير بيشوف «الخطة 0» والقايمة فيها 8.
  // `watch` مش `read`: أي إعادة تحميل للخطة (شيل صف، refresh) بتعيد الأسبوع
  // معاها، والـautoDispose بيفضل ماسك الخطة طول ما الأسبوع عايش.
  await ref.watch(visitsPlanProvider.future);

  return ref.read(visitsRepositoryProvider).week(
        companyId: companyId,
        start: visitsWeekStart(day),
        salesRepId: repId,
      );
});

/// خطة الأسبوع كله مجمّعة باليوم.
final visitsWeekPlanProvider = FutureProvider.autoDispose<
    Map<DateTime, List<VisitPlanRow>>>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) {
    // «الشركة لسه ما اتحمّلتش» مش «مفيش خطة». لو الحمولة نفسها لسه بتوصل أو
    // فشلت، الرسالة لازم تقول كده — والزرار يعيد تحميلها هي الأول.
    final CompanyContextState ctx = ref.read(companyContextProvider);
    throw VisitsContextNotReadyException(
      hasError: ctx.status == CompanyContextStatus.error,
    );
  }
  final DateTime day = ref.watch(visitsDayProvider);
  final String? repId = ref.watch(visitsRepFilterProvider);
  final VisitsRepository repo = ref.read(visitsRepositoryProvider);
  final DateTime start = visitsWeekStart(day);

  final List<List<VisitPlanRow>> days = await Future.wait(
    List<Future<List<VisitPlanRow>>>.generate(7, (int index) {
      final DateTime current = start.add(Duration(days: index));
      return repo.plan(
        companyId: companyId,
        day: current,
        salesRepId: repId,
      );
    }),
  );

  return <DateTime, List<VisitPlanRow>>{
    for (int index = 0; index < 7; index++)
      start.add(Duration(days: index)): days[index],
  };
});

/// المتابعة.
final visitsFollowupsProvider =
    FutureProvider.autoDispose<List<VisitFollowupRow>>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) {
    // «الشركة لسه ما اتحمّلتش» مش «مفيش خطة». لو الحمولة نفسها لسه بتوصل أو
    // فشلت، الرسالة لازم تقول كده — والزرار يعيد تحميلها هي الأول.
    final CompanyContextState ctx = ref.read(companyContextProvider);
    throw VisitsContextNotReadyException(
      hasError: ctx.status == CompanyContextStatus.error,
    );
  }
  final String? repId = ref.watch(visitsRepFilterProvider);
  return ref
      .read(visitsRepositoryProvider)
      .followups(companyId: companyId, salesRepId: repId);
});

/// سجل الزيارات — آخر 30 يوم.
final visitsHistoryProvider =
    FutureProvider.autoDispose<List<VisitHistoryRow>>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) {
    // «الشركة لسه ما اتحمّلتش» مش «مفيش خطة». لو الحمولة نفسها لسه بتوصل أو
    // فشلت، الرسالة لازم تقول كده — والزرار يعيد تحميلها هي الأول.
    final CompanyContextState ctx = ref.read(companyContextProvider);
    throw VisitsContextNotReadyException(
      hasError: ctx.status == CompanyContextStatus.error,
    );
  }
  final String? repId = ref.watch(visitsRepFilterProvider);
  final DateTime to = DateUtils.dateOnly(DateTime.now());
  return ref.read(visitsRepositoryProvider).history(
        companyId: companyId,
        from: to.subtract(const Duration(days: 30)),
        to: to,
        salesRepId: repId,
      );
});

/// توزيع العملاء: عميل ← مناديب.
final customerAssignmentsProvider =
    FutureProvider.autoDispose<List<CustomerRepLink>>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) {
    // «الشركة لسه ما اتحمّلتش» مش «مفيش خطة». لو الحمولة نفسها لسه بتوصل أو
    // فشلت، الرسالة لازم تقول كده — والزرار يعيد تحميلها هي الأول.
    final CompanyContextState ctx = ref.read(companyContextProvider);
    throw VisitsContextNotReadyException(
      hasError: ctx.status == CompanyContextStatus.error,
    );
  }
  return ref.read(visitsRepositoryProvider).assignments(companyId: companyId);
});

/// آخر زيارة لكل مندوب، بمكانها — للخريطة.
///
/// بترجّع **المندوبين اللي ليهم زيارة بموقع بس** — المندوب اللي ملوش
/// زيارة مايتحطش على خريطة. عشان المدير ما يفتكرش إنهم مش موجودين،
/// الشاشة بتقول «X من Y مندوب ليهم زيارة بموقع» فوق القايمة.
final repLastVisitsProvider =
    FutureProvider.autoDispose<List<RepLastVisit>>((ref) async {
  final CompanyContextState ctx = ref.read(companyContextProvider);
  final Company? company = ctx.currentCompany;
  if (company == null) {
    throw const VisitsContextNotReadyException();
  }
  final List<SalesRep> reps = await ref.watch(salesRepsProvider.future);
  final VisitsRepository repo = ref.read(visitsRepositoryProvider);

  final List<RepLastVisit> found = <RepLastVisit>[];
  for (final SalesRep rep in reps.where((SalesRep r) => r.isActive)) {
    final RepLastVisit? visit = await repo.lastVisit(
      companyId: company.id,
      salesRepId: rep.id,
      repName: rep.fullName,
    );
    if (visit != null) {
      found.add(visit);
    }
  }
  found.sort((RepLastVisit a, RepLastVisit b) => b.at.compareTo(a.at));
  return found;
});

/// نطاق شاشة الخريطة: مندوب (أو الكل) + الفترة.
class VisitRangeQuery extends Equatable {
  const VisitRangeQuery({required this.repId, required this.period});

  final String? repId;
  final VisitRangePeriod period;

  @override
  List<Object?> get props => <Object?>[repId, period];
}

enum VisitRangePeriod { today, week, month }

/// زيارات النطاق المختار — من الخريطة.
final visitPointsProvider =
    FutureProvider.autoDispose.family<List<VisitPoint>, VisitRangeQuery>(
        (ref, VisitRangeQuery q) async {
  final CompanyContextState ctx = ref.read(companyContextProvider);
  final Company? company = ctx.currentCompany;
  if (company == null) {
    throw const VisitsContextNotReadyException();
  }
  final List<SalesRep> reps = await ref.watch(salesRepsProvider.future);
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  final DateTime from = switch (q.period) {
    VisitRangePeriod.today => today,
    VisitRangePeriod.week => today.subtract(const Duration(days: 6)),
    VisitRangePeriod.month => today.subtract(const Duration(days: 29)),
  };
  final DateTime to = today.add(const Duration(days: 1));

  return ref.read(visitsRepositoryProvider).visitsInRange(
        companyId: company.id,
        from: from,
        to: to,
        reps: reps,
        salesRepId: q.repId,
      );
});
