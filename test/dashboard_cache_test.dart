// test/dashboard_cache_test.dart
//
// أرقام الداشبورد على الجهاز.
//
// صاحب الشركة بيفتح الداشبورد عشان يعرف باع كام. أوفلاين لازم يلاقي آخر رقم
// معروف، ووقته معاه — عشان ما يفتكرش رقم قديم لحظي.
//
// أهم حاجة هنا إن الكاش **لكل فلتر لوحده**: رقم «الشهر» مش رقم «اليوم»، ورقم
// فرع مش رقم فرع تاني.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hesabi/core/cache/json_local_cache.dart';
import 'package:hesabi/features/dashboard/data/dashboard_cache.dart';
import 'package:hesabi/features/dashboard/data/dashboard_repository.dart';
import 'package:hesabi/features/dashboard/domain/entities/dashboard_models.dart';

Future<JsonLocalCache> _cache() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  return JsonLocalCache(await SharedPreferences.getInstance());
}

void main() {
  group('ترميز أرقام الداشبورد', () {
    test('الترميز والقراءة بيرجّعوا نفس الصفوف والأرقام', () {
      final DashboardRawData raw = DashboardRawData(
        current: <Map<String, dynamic>>[
          <String, dynamic>{'id': 's-1', 'status': 'confirmed', 'total': 250.5},
        ],
        previous: <Map<String, dynamic>>[
          <String, dynamic>{'id': 's-0', 'status': 'confirmed', 'total': 100},
        ],
        trend: <Map<String, dynamic>>[
          <String, dynamic>{'day': '2027-01-01', 'total': 250.5},
        ],
        previousTrend: <Map<String, dynamic>>[],
        totals: <String, dynamic>{'sales_total': 250.5, 'invoices': 1},
        payments: <Map<String, dynamic>>[
          <String, dynamic>{'method': 'cash', 'amount': 250.5},
        ],
        items: <Map<String, dynamic>>[
          <String, dynamic>{'product_id': 'p-1', 'quantity': 2},
        ],
        credits: <Map<String, dynamic>>[
          <String, dynamic>{'sale_id': 's-1', 'credit_amount': 0},
        ],
        drawer: DrawerSummary(
          cashierName: 'أحمد',
          openedAt: DateTime(2027, 1, 1, 9, 0),
          openingBalance: 200,
          cashIn: 250.5,
          cashOut: 20,
          expected: 430.5,
          counted: 425,
          difference: -5.5,
          isOpen: true,
          invoiceCount: 3,
          averageInvoice: 83.5,
        ),
      );

      final DashboardRawData back = decodeDashboardRaw(encodeDashboardRaw(raw));

      expect(back.current.single['total'], 250.5);
      expect(back.previous.single['id'], 's-0');
      expect(back.trend.single['day'], '2027-01-01');
      expect(back.previousTrend, isEmpty);
      expect(back.totals?['invoices'], 1);
      expect(back.payments.single['method'], 'cash');
      expect(back.items.single['product_id'], 'p-1');
      expect(back.credits.single['sale_id'], 's-1');

      final DrawerSummary? drawer = back.drawer;
      expect(drawer, isNotNull);
      expect(drawer!.cashierName, 'أحمد');
      expect(drawer.openedAt, DateTime(2027, 1, 1, 9, 0));
      expect(drawer.openingBalance, 200);
      expect(drawer.cashIn, 250.5);
      expect(drawer.cashOut, 20);
      expect(drawer.expected, 430.5);
      expect(drawer.counted, 425);
      expect(drawer.difference, -5.5);
      expect(drawer.isOpen, isTrue);
      expect(drawer.invoiceCount, 3);
      expect(drawer.averageInvoice, 83.5);
    });

    test('الدرج المقفول من غير عدّ بيفضل من غير عدّ', () {
      final DashboardRawData raw = DashboardRawData(
        current: <Map<String, dynamic>>[],
        previous: <Map<String, dynamic>>[],
        trend: <Map<String, dynamic>>[],
        previousTrend: <Map<String, dynamic>>[],
        totals: null,
        payments: <Map<String, dynamic>>[],
        items: <Map<String, dynamic>>[],
        drawer: DrawerSummary(
          cashierName: '',
          openedAt: DateTime(2027, 1, 1),
          openingBalance: 0,
          cashIn: 0,
          cashOut: 0,
          expected: 0,
          isOpen: false,
        ),
      );

      final DrawerSummary? drawer = decodeDashboardRaw(encodeDashboardRaw(raw)).drawer;

      expect(drawer, isNotNull);
      expect(drawer!.counted, isNull);
      expect(drawer.difference, isNull);
      expect(drawer.isOpen, isFalse);
      expect(decodeDashboardRaw(encodeDashboardRaw(raw)).totals, isNull);
    });
  });

  group('مفتاح الكاش', () {
    test('كل نافذة وفرع وكاشير ليهم مفتاح لوحدهم', () {
      final String today = dashboardCachePrefixFor(
        period: DashboardPeriodType.today,
      );
      final String month = dashboardCachePrefixFor(
        period: DashboardPeriodType.thisMonth,
      );
      final String branch = dashboardCachePrefixFor(
        period: DashboardPeriodType.today,
        branchId: 'b-1',
      );
      final String cashier = dashboardCachePrefixFor(
        period: DashboardPeriodType.today,
        cashierUserId: 'u-1',
      );

      expect(<String>{today, month, branch, cashier}, hasLength(4));
      expect(today, '$dashboardCachePrefix.today.all.all');
    });

    test('الحفظ والقراءة بيرجّعوا نفس النسخة لنفس الفلتر بس', () async {
      final JsonLocalCache cache = await _cache();

      await cache.saveList(
        prefix: dashboardCachePrefixFor(period: DashboardPeriodType.today),
        companyId: 'c-1',
        items: <Map<String, Object?>>[
          encodeDashboardRaw(_rawWithTotal(300)),
        ],
      );

      final List<Map<String, dynamic>>? todayRows = cache.loadList(
        prefix: dashboardCachePrefixFor(period: DashboardPeriodType.today),
        companyId: 'c-1',
      );
      expect(todayRows, isNotNull);
      expect(decodeDashboardRaw(todayRows!.first).current.single['total'], 300);

      // نافذة تانية = مفيش نسخة. رقم اليوم ما بيظهرش تحت «الشهر».
      expect(
        cache.loadList(
          prefix: dashboardCachePrefixFor(period: DashboardPeriodType.thisMonth),
          companyId: 'c-1',
        ),
        isNull,
      );

      // وقت النسخة بيتقرا من نفس المفتاح.
      final DateTime? savedAt = dashboardCacheSavedAt(
        cache,
        companyId: 'c-1',
        period: DashboardPeriodType.today,
      );
      expect(savedAt, isNotNull);
      expect(
        dashboardCacheSavedAt(
          cache,
          companyId: 'c-1',
          period: DashboardPeriodType.thisMonth,
        ),
        isNull,
      );
    });
  });
}

DashboardRawData _rawWithTotal(double total) => DashboardRawData(
      current: <Map<String, dynamic>>[
        <String, dynamic>{'id': 's-1', 'status': 'confirmed', 'total': total},
      ],
      previous: <Map<String, dynamic>>[],
      trend: <Map<String, dynamic>>[],
      previousTrend: <Map<String, dynamic>>[],
      totals: null,
      payments: <Map<String, dynamic>>[],
      items: <Map<String, dynamic>>[],
      drawer: null,
    );
