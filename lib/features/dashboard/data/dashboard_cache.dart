// lib/features/dashboard/data/dashboard_cache.dart
//
// أرقام الداشبورد على الجهاز.
//
// صاحب الشركة بيفتح الداشبورد عشان يعرف باع كام النهاردة. أوفلاين كانت الشاشة
// بتقع أو تفضل فاضية، وهو محتاج يعرف الرقم — ولو إنه من آخر مرة كان فيه نت.
//
// القاعدة نفسها اللي في الخزنة: قراءة ناجحة بتتحفظ، وقراءة فاشلة بترجع آخر
// نسخة، والنسخة بتتحفظ **لكل فلتر لوحده** — رقم «الشهر» مش رقم «اليوم»،
// ورقم فرع مش رقم فرع تاني.
//
// الرقم اللي بيرجع من الكاش بيمشي معاه وقت حفظه (`savedAt`)، والشاشة بتعرضه
// كـ«آخر تحديث» بدل ما تقول الوقت الحالي — رقم قديم مكتوب عليه إنه لحظي
// أسوأ من رقم قديم معروف تاريخه.

import '../../../core/cache/json_local_cache.dart';
import '../domain/entities/dashboard_models.dart';
import 'dashboard_repository.dart';

/// بادئة كاش الداشبورد في [JsonLocalCache].
const String dashboardCachePrefix = 'dashboard';

/// بادئة خاصة بفلتر واحد: النافذة + الفرع + الكاشير.
String dashboardCachePrefixFor({
  required DashboardPeriodType period,
  String? branchId,
  String? cashierUserId,
}) =>
    '$dashboardCachePrefix.${period.name}.'
    '${branchId ?? 'all'}.${cashierUserId ?? 'all'}';

/// وقت آخر نسخة محفوظة لنفس الفلتر، أو `null` لو مفيش نسخة.
DateTime? dashboardCacheSavedAt(
  JsonLocalCache cache, {
  required String companyId,
  required DashboardPeriodType period,
  String? branchId,
  String? cashierUserId,
}) =>
    cache.savedAt(
      prefix: dashboardCachePrefixFor(
        period: period,
        branchId: branchId,
        cashierUserId: cashierUserId,
      ),
      companyId: companyId,
    );

Map<String, Object?> encodeDashboardRaw(DashboardRawData raw) =>
    <String, Object?>{
      'current': raw.current,
      'previous': raw.previous,
      'trend': raw.trend,
      'previous_trend': raw.previousTrend,
      'totals': raw.totals,
      'payments': raw.payments,
      'items': raw.items,
      'credits': raw.credits,
      'drawer': raw.drawer == null ? null : _encodeDrawer(raw.drawer!),
    };

DashboardRawData decodeDashboardRaw(Map<String, dynamic> row) =>
    DashboardRawData(
      current: _rows(row['current']),
      previous: _rows(row['previous']),
      trend: _rows(row['trend']),
      previousTrend: _rows(row['previous_trend']),
      totals: row['totals'] is Map
          ? Map<String, dynamic>.from(row['totals'] as Map)
          : null,
      payments: _rows(row['payments']),
      items: _rows(row['items']),
      credits: _rows(row['credits']),
      drawer: row['drawer'] is Map
          ? _decodeDrawer(Map<String, dynamic>.from(row['drawer'] as Map))
          : null,
    );

List<Map<String, dynamic>> _rows(Object? value) => value is List
    ? value
        .whereType<Map>()
        .map((Map e) => Map<String, dynamic>.from(e))
        .toList(growable: false)
    : const <Map<String, dynamic>>[];

Map<String, Object?> _encodeDrawer(DrawerSummary drawer) => <String, Object?>{
      'cashier_name': drawer.cashierName,
      'opened_at': drawer.openedAt.toIso8601String(),
      'opening_balance': drawer.openingBalance,
      'cash_in': drawer.cashIn,
      'cash_out': drawer.cashOut,
      'expected': drawer.expected,
      'counted': drawer.counted,
      'difference': drawer.difference,
      'is_open': drawer.isOpen,
      'invoice_count': drawer.invoiceCount,
      'average_invoice': drawer.averageInvoice,
    };

DrawerSummary _decodeDrawer(Map<String, dynamic> row) => DrawerSummary(
      cashierName: (row['cashier_name'] as String?) ?? '',
      openedAt:
          DateTime.tryParse((row['opened_at'] as String?) ?? '') ??
              DateTime.fromMillisecondsSinceEpoch(0),
      openingBalance: _double(row['opening_balance']),
      cashIn: _double(row['cash_in']),
      cashOut: _double(row['cash_out']),
      expected: _double(row['expected']),
      counted: row['counted'] == null ? null : _double(row['counted']),
      difference: row['difference'] == null ? null : _double(row['difference']),
      isOpen: row['is_open'] == true,
      invoiceCount: (row['invoice_count'] as num?)?.toInt() ?? 0,
      averageInvoice: _double(row['average_invoice']),
    );

double _double(Object? value) => (value as num?)?.toDouble() ?? 0;
