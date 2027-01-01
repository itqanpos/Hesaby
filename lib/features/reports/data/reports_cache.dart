// lib/features/reports/data/reports_cache.dart
//
// ملخص المبيعات على الجهاز.
//
// التقرير اللي بيتفتح كل يوم هو «ملخص المبيعات»: باع كام، حصّل كام، فاضل كام.
// أوفلاين كانت الصفحة بتقول «تعذّر تحميل التقرير» — والرقم موجود على الجهاز
// من آخر مرة اتفتح فيها.
//
// الكاش لكل فترة لوحده (اليوم مش الشهر)، والفترة المخصصة بمفتاح من تاريخيها.

import 'package:flutter/material.dart' show DateTimeRange;

import '../../../core/cache/json_local_cache.dart';
import '../domain/entities/report_period.dart';
import '../domain/entities/sales_reports.dart';

/// بادئة كاش التقارير في [JsonLocalCache].
const String reportsCachePrefix = 'reports';

/// مفتاح الفترة: النوع، ولو مخصصة تاريخ البداية والنهاية.
String reportPeriodCacheKey(ReportPeriod period) {
  final String type = period.type.name;
  if (period.type != ReportPeriodType.custom) return type;
  final DateTimeRange? range = period.customRange;
  if (range == null) return '${type}_open';
  return '$type'
      '_${_dayKey(range.start)}_${_dayKey(range.end)}';
}

String _dayKey(DateTime value) =>
    '${value.year}-${value.month.toString().padLeft(2, '0')}'
    '-${value.day.toString().padLeft(2, '0')}';

/// بادئة كاش ملخص المبيعات لفترة واحدة.
String salesSummaryCachePrefix(ReportPeriod period) =>
    '$reportsCachePrefix.sales_summary.${reportPeriodCacheKey(period)}';

DateTime? salesSummaryCacheSavedAt(
  JsonLocalCache cache, {
  required String companyId,
  required ReportPeriod period,
}) =>
    cache.savedAt(
      prefix: salesSummaryCachePrefix(period),
      companyId: companyId,
    );

Map<String, Object?> encodeSalesSummary(SalesSummary summary) =>
    <String, Object?>{
      'confirmed_count': summary.confirmedCount,
      'draft_count': summary.draftCount,
      'cancelled_count': summary.cancelledCount,
      'total_sales': summary.totalSales,
      'total_paid': summary.totalPaid,
      'total_due': summary.totalDue,
      'total_discount': summary.totalDiscount,
      'total_tax': summary.totalTax,
      'return_count': summary.returnCount,
      'return_total': summary.returnTotal,
      'credit_notes_total': summary.creditNotesTotal,
    };

SalesSummary decodeSalesSummary(
  Map<String, dynamic> row, {
  required ReportPeriod period,
}) =>
    SalesSummary(
      period: period,
      confirmedCount: _int(row['confirmed_count']),
      draftCount: _int(row['draft_count']),
      cancelledCount: _int(row['cancelled_count']),
      totalSales: _double(row['total_sales']),
      totalPaid: _double(row['total_paid']),
      totalDue: _double(row['total_due']),
      totalDiscount: _double(row['total_discount']),
      totalTax: _double(row['total_tax']),
      returnCount: _int(row['return_count']),
      returnTotal: _double(row['return_total']),
      creditNotesTotal: _double(row['credit_notes_total']),
    );

int _int(Object? value) => (value as num?)?.toInt() ?? 0;

double _double(Object? value) => (value as num?)?.toDouble() ?? 0;
