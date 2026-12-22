// lib/features/visits/data/repositories/visits_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

import '../../../../core/utils/logger.dart';
import '../../domain/entities/visit_entities.dart';

/// قراءة وكتابة خطة الزيارات وتوزيع العملاء على المناديب.
///
/// القراءة من دوال الشركة (`get_company_visit_*`) عشان المدير يشوف كل
/// المناديب، والكتابة من `admin_*` اللي بتتحقق من الدور جوه القاعدة.
class VisitsRepository {
  const VisitsRepository(this._client);

  final SupabaseClient? _client;

  SupabaseClient get _db {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const VisitsException(message: 'تعذّر الاتصال بالخادم.');
    }
    return client;
  }

  /// خطة يوم واحد — لمندوب واحد لو [salesRepId] متبعت، أو للكل.
  Future<List<VisitPlanRow>> plan({
    required String companyId,
    required DateTime day,
    String? salesRepId,
  }) async {
    final List<dynamic> rows = await _call<List<dynamic>>(
      'get_company_visit_plan',
      <String, dynamic>{
        'p_company_id': companyId,
        'p_date': _date(day),
        'p_sales_rep_id': salesRepId,
      },
      'تعذّر تحميل خطة الزيارات',
    );
    return rows
        .map((dynamic row) =>
            VisitPlanRow.fromMap(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  /// أرقام 7 أيام تبدأ من [start].
  Future<List<VisitDayStat>> week({
    required String companyId,
    required DateTime start,
    String? salesRepId,
  }) async {
    final List<dynamic> rows = await _call<List<dynamic>>(
      'get_company_visit_week',
      <String, dynamic>{
        'p_company_id': companyId,
        'p_start': _date(start),
        'p_sales_rep_id': salesRepId,
      },
      'تعذّر تحميل أرقام الأسبوع',
    );
    return rows
        .map((dynamic row) =>
            VisitDayStat.fromMap(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  /// المتابعة: محتاجين زيارة + خطط ما تمتش.
  Future<List<VisitFollowupRow>> followups({
    required String companyId,
    int days = 7,
    String? salesRepId,
  }) async {
    final List<dynamic> rows = await _call<List<dynamic>>(
      'get_company_visit_followups',
      <String, dynamic>{
        'p_company_id': companyId,
        'p_days': days,
        'p_sales_rep_id': salesRepId,
      },
      'تعذّر تحميل المتابعة',
    );
    return rows
        .map((dynamic row) =>
            VisitFollowupRow.fromMap(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  /// سجل الزيارات.
  Future<List<VisitHistoryRow>> history({
    required String companyId,
    DateTime? from,
    DateTime? to,
    String? salesRepId,
  }) async {
    final List<dynamic> rows = await _call<List<dynamic>>(
      'get_company_visits',
      <String, dynamic>{
        'p_company_id': companyId,
        'p_from': from == null ? null : _date(from),
        'p_to': to == null ? null : _date(to),
        'p_sales_rep_id': salesRepId,
      },
      'تعذّر تحميل سجل الزيارات',
    );
    return rows
        .map((dynamic row) =>
            VisitHistoryRow.fromMap(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  /// مين مسؤول عن كل عميل.
  Future<List<CustomerRepLink>> assignments({required String companyId}) async {
    final List<dynamic> rows = await _call<List<dynamic>>(
      'get_company_customer_assignments',
      <String, dynamic>{'p_company_id': companyId},
      'تعذّر تحميل توزيع العملاء',
    );
    return rows
        .map((dynamic row) =>
            CustomerRepLink.fromMap(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  /// توزيع مجموعة عملاء على مجموعة مناديب. بيرجع عدد الصفوف الجديدة.
  Future<int> assign({
    required String companyId,
    required List<String> customerIds,
    required List<String> salesRepIds,
  }) async {
    final dynamic result = await _call<dynamic>(
      'admin_assign_customers',
      <String, dynamic>{
        'p_company_id': companyId,
        'p_customer_ids': customerIds,
        'p_sales_rep_ids': salesRepIds,
      },
      'تعذّر توزيع العملاء',
    );
    return result is int ? result : 0;
  }

  /// فك التوزيع. [salesRepIds] فاضية = فك كل المناديب عن العملاء دول.
  Future<int> unassign({
    required String companyId,
    required List<String> customerIds,
    List<String>? salesRepIds,
  }) async {
    final dynamic result = await _call<dynamic>(
      'admin_unassign_customers',
      <String, dynamic>{
        'p_company_id': companyId,
        'p_customer_ids': customerIds,
        'p_sales_rep_ids': salesRepIds,
      },
      'تعذّر فك التوزيع',
    );
    return result is int ? result : 0;
  }

  /// يوم الأسبوع لعميل مع مندوب. [weekday] = null يرجّعه للخطة التلقائية.
  Future<int> setWeekday({
    required String companyId,
    required List<String> customerIds,
    required String salesRepId,
    int? weekday,
  }) async {
    final dynamic result = await _call<dynamic>(
      'admin_set_visit_weekday',
      <String, dynamic>{
        'p_company_id': companyId,
        'p_customer_ids': customerIds,
        'p_sales_rep_id': salesRepId,
        'p_weekday': weekday,
      },
      'تعذّر حفظ يوم الزيارة',
    );
    return result is int ? result : 0;
  }

  /// المدير بيضيف عميل لخطة مندوب في يوم.
  Future<String> addToPlan({
    required String companyId,
    required String salesRepId,
    required String customerId,
    DateTime? day,
  }) async {
    final dynamic result = await _call<dynamic>(
      'add_rep_visit_plan',
      <String, dynamic>{
        'p_company_id': companyId,
        'p_sales_rep_id': salesRepId,
        'p_customer_id': customerId,
        'p_date': _date(day ?? DateTime.now()),
      },
      'تعذّر إضافة العميل للخطة',
    );
    return result is String ? result : '';
  }

  /// «شيل من الخطة» — الدالة الحيّة بتعلّم الصف `cancelled` مش بتشيله.
  /// الصف بيفضل في القاعدة (تاريخ محفوظ)، والقراءة بتستبعده، والـensure
  /// مش بتولّد بديل لأن شرطها «مفيش صف بالتاريخ ده» بيفشل.
  Future<void> removePlanRow(String planId) async {
    await _call<Object?>(
      'remove_rep_visit_plan',
      <String, dynamic>{'p_plan_id': planId},
      'تعذّر شيل العميل من الخطة',
    );
  }

  Future<T> _call<T>(
    String function,
    Map<String, dynamic> params,
    String failureMessage,
  ) async {
    try {
      return await _db.rpc(function, params: params) as T;
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error(failureMessage, error, stackTrace);
      throw VisitsException(
        message: translateVisitsError(error, failureMessage),
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  static String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}

/// فشل الشاشة تعرضه زي ما هو.
class VisitsException implements Exception {
  const VisitsException({required this.message, this.cause, this.stackTrace});

  final String message;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  String toString() => message;
}

/// الشركة لسه ما اتحمّلتش — مش «مفيش خطة».
///
/// الفرق مهم: `visitsPlanProvider` كان بيرمي `VisitsException` عامة لما
/// `currentCompany` يبقى فاضي، والرسالة العامة («تعذّر تحميل الخطة») كانت
/// بتخلي المستخدم يفهم إن الخطة فاضية أو إن الشاشة بايظة. الحقيقة إن حمولة
/// الشركة نفسها لسه ما وصلتش (شبكة بطيئة أو فشلت أول ما التطبيق فتح).
///
/// النوع ده بيتترجم لرسالة تقول للمستخدم إن اللي ناقص هو التحميل، والزرار
/// بيعيد تحميل حمولة الشركة **قبل** ما يعيد قراءة الخطة.
class VisitsContextNotReadyException implements Exception {
  const VisitsContextNotReadyException({this.hasError = false});

  /// حمولة الشركة فشلت فعلًا (مش بس لسه بتتحمّل).
  final bool hasError;

  @override
  String toString() =>
      hasError ? 'شركة فشلت في التحميل' : 'شركة لسه بتتحمّل';
}

/// يحوّل أي فشل لنص عربي مفهوم.
/// نص الخطأ الخام من السيرفر، لشاشة الزيارات.
///
/// الرسالة المترجمة بتقول «تعذّر تحميل الخطة» ومش بتقول ليه، فالتقرير بيوصل
/// من غير سبب وأي إصلاح بيبقى تخمين. دي بترجّع رسالة السيرفر نفسها في سطر
/// واحد قصير عشان السبب يبان على الشاشة من غير ما حد يفتح لوجات.
///
/// `null` لما الخطأ أصلاً رسالتنا إحنا (مش من السيرفر) — ساعتها مفيش تفاصيل
/// تزيد على اللي ظاهر.
String? visitsErrorDetail(Object error) {
  if (error is VisitsException) return null;
  final String raw = error.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  if (raw.isEmpty) return null;
  const int maxLength = 160;
  return raw.length <= maxLength ? raw : '${raw.substring(0, maxLength)}…';
}

String translateVisitsError(Object error, [String? fallback]) {
  if (error is VisitsContextNotReadyException) {
    return error.hasError
        ? 'تعذّر تحميل بيانات الشركة. اضغط إعادة المحاولة.'
        : 'بيانات الشركة لسه بتتحمّل. اضغط إعادة المحاولة.';
  }
  final String message =
      error is VisitsException ? error.message : error.toString();
  if (message.contains('does not exist') ||
      message.contains('Could not find the function')) {
    return 'السيرفر لسه مش متحدّث: نفّذ ملف الزيارات والتوزيع الأول.';
  }
  if (message.contains('Permission denied') ||
      message.contains('42501') ||
      message.contains('row-level security')) {
    return 'مالكش صلاحية تعمل ده.';
  }
  if (message.contains('23505')) {
    return 'العميل متوزّع على المندوب ده بالفعل.';
  }
  return fallback ?? message;
}
