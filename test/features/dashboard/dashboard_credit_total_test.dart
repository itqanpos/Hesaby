// test/features/dashboard/dashboard_credit_total_test.dart
//
// «آجل» في رسم طرق الدفع كان (إجمالي المبيعات − المحصّل)، وده كان بيعدّي
// الإشعارات الدائنة على إنها فلوس لسه على العميل. المحاسب شاف الرقم ده ١٦٤
// في اللوحة مقابل ٦٤ في كارت الفواتير لنفس الشركة.
//
// الفرق ١٠٠ كان إشعارات دائنة. التستات دي بتثبّت إن الإشعار الدائن بيتخصم،
// وإنه ما بيخصمش أكتر من المتبقي على الفاتورة نفسها.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/dashboard/data/dashboard_repository.dart';
import 'package:hesabi/features/cash/domain/repositories/cash_repository.dart';
import 'package:hesabi/features/dashboard/domain/entities/dashboard_models.dart';

DashboardRawData _raw({
  required List<Map<String, dynamic>> sales,
  List<Map<String, dynamic>> credits = const <Map<String, dynamic>>[],
}) =>
    DashboardRawData(
      current: sales,
      previous: const <Map<String, dynamic>>[],
      trend: const <Map<String, dynamic>>[],
      previousTrend: const <Map<String, dynamic>>[],
      totals: null,
      payments: const <Map<String, dynamic>>[],
      items: const <Map<String, dynamic>>[],
      credits: credits,
      drawer: null,
    );

/// `compose` بيقرا من الداتا الخام بس؛ الخزنة مش بتتلمس هنا.
class _NoCash implements CashRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('compose مش المفروض يلمس الخزنة');
}

DashboardSnapshot _compose(DashboardRawData raw) => DashboardRepository(
      client: null,
      cash: _NoCash(),
    ).compose(
      raw: raw,
      period: const DashboardPeriod(DashboardPeriodType.today),
      productNames: const <String, String>{},
      customerNames: const <String, String>{},
      receivables: 380,
      receivablesCustomers: 2,
      lowStockCount: 0,
      outOfStockCount: 0,
      lowStock: const <LowStockRow>[],
    );

Map<String, dynamic> _sale(String id, double total, double paid) =>
    <String, dynamic>{
      'id': id,
      'status': 'confirmed',
      'total': total,
      'paid_amount': paid,
      'sale_date': DateTime.now().toIso8601String(),
      'invoice_number': 'INV-$id',
    };

void main() {
  test('من غير إشعارات: الآجل = الإجمالي − المحصّل', () {
    final DashboardSnapshot snap = _compose(_raw(sales: <Map<String, dynamic>>[
      _sale('a', 164, 0),
    ]));
    expect(snap.creditTotal, 164);
    expect(snap.receivables, 380);
  });

  test('الإشعار الدائن بيتخصم من الآجل (١٦٤ → ٦٤)', () {
    final DashboardSnapshot snap = _compose(_raw(
      sales: <Map<String, dynamic>>[_sale('a', 164, 0)],
      credits: <Map<String, dynamic>>[
        <String, dynamic>{'sale_id': 'a', 'credit_amount': 100},
      ],
    ));
    expect(snap.creditTotal, 64);
  });

  test('الإشعار ما بيخصمش أكتر من المتبقي على الفاتورة', () {
    final DashboardSnapshot snap = _compose(_raw(
      sales: <Map<String, dynamic>>[_sale('a', 50, 0)],
      credits: <Map<String, dynamic>>[
        <String, dynamic>{'sale_id': 'a', 'credit_amount': 200},
      ],
    ));
    expect(snap.creditTotal, 0);
  });

  test('الفاتورة المدفوعة بالكامل مش بتتأثر بإشعار قديم', () {
    final DashboardSnapshot snap = _compose(_raw(
      sales: <Map<String, dynamic>>[
        _sale('a', 100, 100),
        _sale('b', 40, 0),
      ],
      credits: <Map<String, dynamic>>[
        <String, dynamic>{'sale_id': 'a', 'credit_amount': 30},
      ],
    ));
    expect(snap.creditTotal, 40);
  });
}
