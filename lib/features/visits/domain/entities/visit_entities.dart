// lib/features/visits/domain/entities/visit_entities.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// أسماء أيام الأسبوع بنفس ترتيب `extract(dow)` في القاعدة:
/// 0 = الأحد … 6 = السبت. نفس الترتيب اللي `customer_reps.visit_weekday`
/// بيخزّنه، فمفيش تحويل في النص.
const List<String> kVisitWeekdayLabels = <String>[
  'الأحد',
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
];

/// يوم الأسبوع بصيغة القاعدة (0 = الأحد) من تاريخ.
int visitWeekdayOf(DateTime date) => date.weekday % 7;

String visitWeekdayLabel(int? weekday) {
  if (weekday == null || weekday < 0 || weekday > 6) return 'تلقائي';
  return kVisitWeekdayLabels[weekday];
}

/// «آخر زيارة من 9 أيام» / «ما اتزارش قبل كده».
///
/// الأيام بتتحسب **تقويميًا** مش بساعات مقسومة على ٢٤: قبل كده
/// `DateTime.now().difference(lastVisitAt).inDays` كان بيقصّ الكسر، فزيارة
/// ٢٣/١٢ الساعة ٢:٠٢ م كانت بتتكتب «امبارح» يوم ٢٥/١٢ الساعة ٨:٥٦ ص —
/// الفرق ٤٢ ساعة يعني قبل يومين.
String lastVisitLabel(DateTime? lastVisitAt, {DateTime? now}) {
  if (lastVisitAt == null) return 'ما اتزارش قبل كده';
  final int days = _calendarDaysAgo(lastVisitAt, now: now);
  if (days <= 0) return 'اتزار النهاردة';
  if (days == 1) return 'آخر زيارة امبارح';
  if (days == 2) return 'آخر زيارة من يومين';
  if (days <= 10) return 'آخر زيارة من $days أيام';
  return 'آخر زيارة من $days يوم';
}

/// عدد الأيام التقويمية بين [value] و[now] بتوقيت الجهاز (اللي التطبيق
/// بيعرض بيه باقي التواريخ). المقارنة جوه بـUTC عشان يوم التغيير الصيفي
/// (٢٣ أو ٢٥ ساعة) ما يقلبش اليوم.
int _calendarDaysAgo(DateTime value, {DateTime? now}) {
  final DateTime at = value.toLocal();
  final DateTime today = (now ?? DateTime.now()).toLocal();
  return DateTime.utc(today.year, today.month, today.day)
      .difference(DateTime.utc(at.year, at.month, at.day))
      .inDays;
}

/// نتيجة الزيارة زي ما هي في `sales_rep_visits.outcome`.
String visitOutcomeLabel(String? outcome) => switch (outcome) {
      'sale' => 'بيع',
      'collection' => 'تحصيل',
      'refused' => 'مش عايز',
      'closed' => 'مغلق',
      _ => 'زيارة',
    };

DateTime? _parseTs(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.tryParse(value)?.toLocal();
}

double _toDouble(Object? value) => (value as num?)?.toDouble() ?? 0;

/// صف في خطة يوم: عميل + مندوب.
@immutable
class VisitPlanRow extends Equatable {
  const VisitPlanRow({
    required this.planId,
    required this.planDate,
    required this.salesRepId,
    required this.salesRepName,
    required this.customerId,
    required this.customerName,
    required this.balance,
    required this.source,
    required this.status,
    this.phone,
    this.lastVisitAt,
    this.visitWeekday,
  });

  factory VisitPlanRow.fromMap(Map<String, dynamic> map) => VisitPlanRow(
        planId: map['plan_id'] as String,
        planDate: DateTime.parse(map['plan_date'] as String),
        salesRepId: map['sales_rep_id'] as String,
        salesRepName: (map['sales_rep_name'] as String?) ?? '',
        customerId: map['customer_id'] as String,
        customerName: (map['customer_name'] as String?) ?? '',
        phone: map['phone'] as String?,
        balance: _toDouble(map['balance']),
        lastVisitAt: _parseTs(map['last_visit_at']),
        visitWeekday: (map['visit_weekday'] as num?)?.toInt(),
        source: (map['source'] as String?) ?? 'auto',
        status: (map['status'] as String?) ?? 'planned',
      );

  final String planId;
  final DateTime planDate;
  final String salesRepId;
  final String salesRepName;
  final String customerId;
  final String customerName;
  final String? phone;
  final double balance;
  final DateTime? lastVisitAt;
  final int? visitWeekday;

  /// auto · rep · manager
  final String source;

  /// planned · done
  final String status;

  bool get isDone => status == 'done';
  bool get fromManager => source == 'manager';
  String get lastVisitText => lastVisitLabel(lastVisitAt);

  @override
  List<Object?> get props => <Object?>[
        planId,
        planDate,
        salesRepId,
        customerId,
        balance,
        source,
        status,
      ];
}

/// صف في المتابعة: عميل محتاج زيارة، أو خطة ما تمتش.
@immutable
class VisitFollowupRow extends Equatable {
  const VisitFollowupRow({
    required this.kind,
    required this.salesRepId,
    required this.salesRepName,
    required this.customerId,
    required this.customerName,
    required this.balance,
    this.phone,
    this.lastVisitAt,
    this.lastOutcome,
    this.planId,
    this.planDate,
    this.inTodayPlan = false,
  });

  factory VisitFollowupRow.fromMap(Map<String, dynamic> map) => VisitFollowupRow(
        kind: (map['kind'] as String?) ?? 'due',
        salesRepId: map['sales_rep_id'] as String,
        salesRepName: (map['sales_rep_name'] as String?) ?? '',
        customerId: map['customer_id'] as String,
        customerName: (map['customer_name'] as String?) ?? '',
        phone: map['phone'] as String?,
        balance: _toDouble(map['balance']),
        lastVisitAt: _parseTs(map['last_visit_at']),
        lastOutcome: map['last_outcome'] as String?,
        planId: map['plan_id'] as String?,
        planDate: map['plan_date'] == null
            ? null
            : DateTime.tryParse(map['plan_date'] as String),
        inTodayPlan: (map['in_today_plan'] as bool?) ?? false,
      );

  /// due = محتاج زيارة · missed = خطة ما تمتش
  final String kind;
  final String salesRepId;
  final String salesRepName;
  final String customerId;
  final String customerName;
  final String? phone;
  final double balance;
  final DateTime? lastVisitAt;
  final String? lastOutcome;
  final String? planId;
  final DateTime? planDate;

  /// العميل عنده صف خطة `planned` بتاريخ النهاردة للمندوب ده — يعني مضاف
  /// بالفعل، فالشاشة بتعرض شارة بدل زرار «أضف للخطة».
  final bool inTodayPlan;

  bool get isMissed => kind == 'missed';
  String get lastVisitText => lastVisitLabel(lastVisitAt);

  @override
  List<Object?> get props =>
      <Object?>[kind, salesRepId, customerId, planId, balance, inTodayPlan];
}

/// زيارة اتسجلت فعلًا.
@immutable
class VisitHistoryRow extends Equatable {
  const VisitHistoryRow({
    required this.id,
    required this.salesRepId,
    required this.salesRepName,
    required this.customerName,
    required this.visitDate,
    this.customerId,
    this.outcome,
    this.notes,
    this.invoiceNumber,
    this.paymentAmount,
  });

  factory VisitHistoryRow.fromMap(Map<String, dynamic> map) => VisitHistoryRow(
        id: map['id'] as String,
        salesRepId: map['sales_rep_id'] as String,
        salesRepName: (map['sales_rep_name'] as String?) ?? '',
        customerId: map['customer_id'] as String?,
        customerName: (map['customer_name'] as String?) ?? '',
        visitDate: _parseTs(map['visit_date']) ?? DateTime.now(),
        outcome: map['outcome'] as String?,
        notes: map['notes'] as String?,
        invoiceNumber: map['invoice_number'] as String?,
        paymentAmount: (map['payment_amount'] as num?)?.toDouble(),
      );

  final String id;
  final String salesRepId;
  final String salesRepName;
  final String? customerId;
  final String customerName;
  final DateTime visitDate;
  final String? outcome;
  final String? notes;
  final String? invoiceNumber;
  final double? paymentAmount;

  String get outcomeLabel => visitOutcomeLabel(outcome);

  @override
  List<Object?> get props => <Object?>[id];
}

/// أرقام يوم واحد في شريط الأسبوع.
@immutable
class VisitDayStat extends Equatable {
  const VisitDayStat({
    required this.day,
    required this.planned,
    required this.done,
    required this.collected,
  });

  factory VisitDayStat.fromMap(Map<String, dynamic> map) => VisitDayStat(
        day: DateTime.parse(map['day'] as String),
        planned: (map['planned'] as num?)?.toInt() ?? 0,
        done: (map['done'] as num?)?.toInt() ?? 0,
        collected: _toDouble(map['collected']),
      );

  final DateTime day;
  final int planned;
  final int done;
  final double collected;

  @override
  List<Object?> get props => <Object?>[day, planned, done, collected];
}

/// ربط عميل بمندوب (سطر من `customer_reps`).
@immutable
class CustomerRepLink extends Equatable {
  const CustomerRepLink({
    required this.customerId,
    required this.salesRepId,
    required this.salesRepName,
    this.visitWeekday,
  });

  factory CustomerRepLink.fromMap(Map<String, dynamic> map) => CustomerRepLink(
        customerId: map['customer_id'] as String,
        salesRepId: map['sales_rep_id'] as String,
        salesRepName: (map['sales_rep_name'] as String?) ?? '',
        visitWeekday: (map['visit_weekday'] as num?)?.toInt(),
      );

  final String customerId;
  final String salesRepId;
  final String salesRepName;
  final int? visitWeekday;

  @override
  List<Object?> get props => <Object?>[customerId, salesRepId, visitWeekday];
}

/// آخر زيارة مسجّلة لمندوب، بمكانها.
///
/// المكان هو اللي اتسجل **لحظة الزيارة** — مفيش تتبع مستمر للمندوب،
/// فالشاشة بتقول «آخر زيارة» مش «موقع دلوقتي».
class RepLastVisit extends Equatable {
  const RepLastVisit({
    required this.repId,
    required this.repName,
    required this.customerName,
    required this.at,
    required this.latitude,
    required this.longitude,
    this.outcome,
  });

  final String repId;
  final String repName;
  final String customerName;
  final DateTime at;
  final double latitude;
  final double longitude;
  final String? outcome;

  @override
  List<Object?> get props => <Object?>[
        repId,
        repName,
        customerName,
        at,
        latitude,
        longitude,
        outcome,
      ];
}

/// زيارة واحدة في نطاق تاريخ — للخريطة. الإحداثيات **nullable**: الزيارة
/// اللي اتسجلت من غير موقع بتفضل موجودة، وبتتعرض في قايمة «الموقع مش متسجل»
/// بدل ما تختفي من الشاشة.
class VisitPoint extends Equatable {
  const VisitPoint({
    required this.visitId,
    required this.repId,
    required this.repName,
    required this.customerName,
    required this.at,
    this.latitude,
    this.longitude,
    this.outcome,
  });

  final String visitId;
  final String repId;
  final String repName;
  final String customerName;

  /// وقت الزيارة كما اتسجل في القاعدة (`visit_date`) — مش وقت وصولها للسيرفر.
  final DateTime at;

  final double? latitude;
  final double? longitude;
  final String? outcome;

  bool get hasLocation => latitude != null && longitude != null;

  @override
  List<Object?> get props =>
      <Object?>[visitId, repId, repName, customerName, at, latitude, longitude, outcome];
}
