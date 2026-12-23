// lib/features/visits/presentation/providers/visits_providers.dart

import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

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

/// فشل عابر — أول نداء بعد إقلاع أندرويد ممكن يسبق تجهيز التوكن فيرجع
/// 401/PGRST301، أو يقابل شبكة لسه بتقوم. النداء اللي بعده بينجح عادي.
///
/// نفس اللي `company_context_provider` بيعمله قبل نداءاته (بيستنى الجلسة)،
/// بس هنا في طبقة البيانات عشان كل شاشة زيارات تاخد نفس الحماية.
bool _isTransient(Object error) {
  Object? cause = error;
  if (error is VisitsException) {
    cause = error.cause ?? error;
  }
  if (cause is PostgrestException) {
    final String code = cause.code ?? '';
    if (code == 'PGRST301' || code == '401' || code == 'PGRST000') {
      return true;
    }
    final String message = cause.message.toLowerCase();
    return message.contains('jwt') ||
        message.contains('expired') ||
        message.contains('timed out') ||
        message.contains('timeout');
  }
  if (cause is TimeoutException) return true;
  final String text = cause.toString().toLowerCase();
  return text.contains('socketexception') ||
      text.contains('clientexception') ||
      text.contains('connection closed') ||
      text.contains('connection refused') ||
      text.contains('timed out');
}

/// فاصل بين المحاولات. قصير عشان المستخدم ما يحسّش بحاجة، وكافي إن التوكن
/// يتجدد في النص.
const List<Duration> _startupRetryDelays = <Duration>[
  Duration(milliseconds: 400),
  Duration(milliseconds: 1200),
];

/// بيعيد النداء لو الفشل عابر. الشاشة مش المفروض تطلب من المستخدم يدوس
/// «إعادة المحاولة» على عطل بيختفي لوحده.
Future<T> _withStartupRetry<T>(Future<T> Function() call) async {
  for (int attempt = 0; ; attempt++) {
    try {
      return await call();
    } on Object catch (error) {
      if (attempt >= _startupRetryDelays.length || !_isTransient(error)) {
        rethrow;
      }
      await Future<void>.delayed(_startupRetryDelays[attempt]);
    }
  }
}

/// شركة الشاشة، مع استنى قصير لو الحمولة لسه بتوصل.
///
/// قبل كده أي تاب بيتفتح قبل ما `currentCompany` يوصل كان بيرمي استثناء
/// والواجهة تعرض «تعذّر التحميل» — والمستخدم يدوس «إعادة المحاولة» على حاجة
/// كانت هتنجح لوحدها بعد نص ثانية. الاستنى محدود، وبعدها بنرمي زي الأول.
Future<String> _requireCompanyId(Ref ref) async {
  final String? watched = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (watched != null) return watched;

  final DateTime deadline = DateTime.now().add(const Duration(seconds: 3));
  while (DateTime.now().isBefore(deadline)) {
    if (ref.read(companyContextProvider).status == CompanyContextStatus.error) {
      break;
    }
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final String? id = ref.read(companyContextProvider).currentCompany?.id;
    if (id != null) return id;
  }

  throw VisitsContextNotReadyException(
    hasError:
        ref.read(companyContextProvider).status == CompanyContextStatus.error,
  );
}

/// خطة اليوم المختار.
final visitsPlanProvider =
    FutureProvider.autoDispose<List<VisitPlanRow>>((ref) async {
  final String companyId = await _requireCompanyId(ref);
  final DateTime day = ref.watch(visitsDayProvider);
  final String? repId = ref.watch(visitsRepFilterProvider);
  final VisitsRepository repo = ref.read(visitsRepositoryProvider);
  return _withStartupRetry(
    () => repo.plan(companyId: companyId, day: day, salesRepId: repId),
  );
});

/// أرقام الأسبوع (7 أيام) للشريط والإحصاء.
final visitsWeekProvider =
    FutureProvider.autoDispose<List<VisitDayStat>>((ref) async {
  final String companyId = await _requireCompanyId(ref);
  final DateTime day = ref.watch(visitsDayProvider);
  final String? repId = ref.watch(visitsRepFilterProvider);

  // العدادات بتعدّ صفوف `rep_visit_plan`، والصفوف دي مش موجودة غير لما
  // `get_company_visit_plan` تولّدها (`ensure_rep_visit_plan` جواها). من غير
  // الترتيب ده: لو نداء الأسبوع سبق نداء الخطة على أول تحميل، بيرجع 7 أيام
  // أصفار، وما بيعيدش لوحده — الكاشير بيشوف «الخطة 0» والقايمة فيها 8.
  // `watch` مش `read`: أي إعادة تحميل للخطة (شيل صف، refresh) بتعيد الأسبوع
  // معاها، والـautoDispose بيفضل ماسك الخطة طول ما الأسبوع عايش.
  await ref.watch(visitsPlanProvider.future);

  final VisitsRepository repo = ref.read(visitsRepositoryProvider);
  return _withStartupRetry(
    () => repo.week(
      companyId: companyId,
      start: visitsWeekStart(day),
      salesRepId: repId,
    ),
  );
});

/// خطة الأسبوع كله مجمّعة باليوم.
final visitsWeekPlanProvider = FutureProvider.autoDispose<
    Map<DateTime, List<VisitPlanRow>>>((ref) async {
  final String companyId = await _requireCompanyId(ref);
  final DateTime day = ref.watch(visitsDayProvider);
  final String? repId = ref.watch(visitsRepFilterProvider);
  final VisitsRepository repo = ref.read(visitsRepositoryProvider);
  final DateTime start = visitsWeekStart(day);

  final List<List<VisitPlanRow>> days = await _withStartupRetry(
    () => Future.wait(
      List<Future<List<VisitPlanRow>>>.generate(7, (int index) {
        final DateTime current = start.add(Duration(days: index));
        return repo.plan(
          companyId: companyId,
          day: current,
          salesRepId: repId,
        );
      }),
    ),
  );

  return <DateTime, List<VisitPlanRow>>{
    for (int index = 0; index < 7; index++)
      start.add(Duration(days: index)): days[index],
  };
});

/// المتابعة.
final visitsFollowupsProvider =
    FutureProvider.autoDispose<List<VisitFollowupRow>>((ref) async {
  final String companyId = await _requireCompanyId(ref);
  final String? repId = ref.watch(visitsRepFilterProvider);
  final VisitsRepository repo = ref.read(visitsRepositoryProvider);
  return _withStartupRetry(
    () => repo.followups(companyId: companyId, salesRepId: repId),
  );
});

/// سجل الزيارات — آخر 30 يوم.
final visitsHistoryProvider =
    FutureProvider.autoDispose<List<VisitHistoryRow>>((ref) async {
  final String companyId = await _requireCompanyId(ref);
  final String? repId = ref.watch(visitsRepFilterProvider);
  final DateTime to = DateUtils.dateOnly(DateTime.now());
  final VisitsRepository repo = ref.read(visitsRepositoryProvider);
  return _withStartupRetry(
    () => repo.history(
      companyId: companyId,
      from: to.subtract(const Duration(days: 30)),
      to: to,
      salesRepId: repId,
    ),
  );
});

/// توزيع العملاء: عميل ← مناديب.
final customerAssignmentsProvider =
    FutureProvider.autoDispose<List<CustomerRepLink>>((ref) async {
  final String companyId = await _requireCompanyId(ref);
  final VisitsRepository repo = ref.read(visitsRepositoryProvider);
  return _withStartupRetry(() => repo.assignments(companyId: companyId));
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
