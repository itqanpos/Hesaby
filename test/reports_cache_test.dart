// test/reports_cache_test.dart
//
// ملخص المبيعات على الجهاز.
//
// أوفلاين كانت الصفحة بتقول «تعذّر تحميل التقرير» والرقم موجود من آخر مرة
// اتفتح فيها. الكاش لكل فترة لوحده: أرقام «اليوم» ما تظهرش تحت «الشهر»،
// والفترة المخصصة ليها مفتاح من تاريخيها.

import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hesabi/core/cache/json_local_cache.dart';
import 'package:hesabi/features/reports/data/reports_cache.dart';
import 'package:hesabi/features/reports/domain/entities/report_period.dart';
import 'package:hesabi/features/reports/domain/entities/sales_reports.dart';

Future<JsonLocalCache> _cache() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  return JsonLocalCache(await SharedPreferences.getInstance());
}

SalesSummary _summary(ReportPeriod period) => SalesSummary(
      period: period,
      confirmedCount: 4,
      draftCount: 1,
      cancelledCount: 0,
      totalSales: 1250.5,
      totalPaid: 1000,
      totalDue: 145.5,
      totalDiscount: 25,
      totalTax: 105,
      returnCount: 1,
      returnTotal: 80,
      creditNotesTotal: 80,
    );

void main() {
  group('ترميز ملخص المبيعات', () {
    test('الترميز والقراءة بيرجّعوا نفس الأرقام', () {
      const ReportPeriod period = ReportPeriod(type: ReportPeriodType.thisMonth);

      final SalesSummary back = decodeSalesSummary(
        encodeSalesSummary(_summary(period)),
        period: period,
      );

      expect(back.period, period);
      expect(back.confirmedCount, 4);
      expect(back.draftCount, 1);
      expect(back.totalSales, 1250.5);
      expect(back.totalPaid, 1000);
      expect(back.totalDue, 145.5);
      expect(back.totalDiscount, 25);
      expect(back.totalTax, 105);
      expect(back.returnCount, 1);
      expect(back.returnTotal, 80);
      expect(back.creditNotesTotal, 80);
    });

    test('صف ناقص بيتقرا أصفار مش استثناء', () {
      const ReportPeriod period = ReportPeriod(type: ReportPeriodType.today);

      final SalesSummary back = decodeSalesSummary(
        <String, dynamic>{},
        period: period,
      );

      expect(back.confirmedCount, 0);
      expect(back.totalSales, 0);
      expect(back.returnTotal, 0);
    });
  });

  group('مفتاح الفترة', () {
    test('كل فترة ليها مفتاح مختلف', () {
      final Set<String> keys = <String>{
        reportPeriodCacheKey(const ReportPeriod(type: ReportPeriodType.today)),
        reportPeriodCacheKey(
          const ReportPeriod(type: ReportPeriodType.thisMonth),
        ),
        reportPeriodCacheKey(const ReportPeriod(type: ReportPeriodType.all)),
      };

      expect(keys, hasLength(3));
    });

    test('الفترة المخصصة مفتاحها من تاريخيها', () {
      final String january = reportPeriodCacheKey(
        ReportPeriod(
          type: ReportPeriodType.custom,
          customRange: DateTimeRange(
            start: DateTime(2027, 1, 1),
            end: DateTime(2027, 1, 31),
          ),
        ),
      );
      final String february = reportPeriodCacheKey(
        ReportPeriod(
          type: ReportPeriodType.custom,
          customRange: DateTimeRange(
            start: DateTime(2027, 2, 1),
            end: DateTime(2027, 2, 28),
          ),
        ),
      );

      expect(january, isNot(february));
      expect(january, contains('2027-01-01'));
      expect(january, contains('2027-01-31'));
    });
  });

  group('التخزين', () {
    test('الحفظ والقراءة لنفس الفترة، ومفيش نسخة لفترة تانية', () async {
      final JsonLocalCache cache = await _cache();
      const ReportPeriod today = ReportPeriod(type: ReportPeriodType.today);

      await cache.saveList(
        prefix: salesSummaryCachePrefix(today),
        companyId: 'c-1',
        items: <Map<String, Object?>>[encodeSalesSummary(_summary(today))],
      );

      final List<Map<String, dynamic>>? rows = cache.loadList(
        prefix: salesSummaryCachePrefix(today),
        companyId: 'c-1',
      );
      expect(rows, isNotNull);
      expect(
        decodeSalesSummary(rows!.first, period: today).totalSales,
        1250.5,
      );

      expect(
        cache.loadList(
          prefix: salesSummaryCachePrefix(
            const ReportPeriod(type: ReportPeriodType.thisMonth),
          ),
          companyId: 'c-1',
        ),
        isNull,
      );

      expect(
        salesSummaryCacheSavedAt(cache, companyId: 'c-1', period: today),
        isNotNull,
      );
    });
  });
}
