import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/dashboard/data/services/dashboard_pdf_builder.dart';
import 'package:hesabi/features/dashboard/domain/entities/dashboard_models.dart';

DashboardSnapshot _snapshot({
  required List<PaymentSlice> payments,
  required double creditTotal,
}) {
  return DashboardSnapshot(
    period: const DashboardPeriod(DashboardPeriodType.today),
    salesTotal: 1256,
    previousSalesTotal: 0,
    invoiceCount: 3,
    previousInvoiceCount: 0,
    daily: const <DailySalesPoint>[],
    payments: payments,
    topProducts: const <TopProductRow>[],
    recent: const <RecentInvoiceRow>[],
    receivables: 0,
    receivablesCustomers: 0,
    lowStockCount: 0,
    outOfStockCount: 0,
    drawer: null,
    creditTotal: creditTotal,
  );
}

void main() {
  test('صف آجل مبيعات الفترة بيظهر في تصدير اللوحة (زي الشاشة)', () {
    final rows = DashboardPdfBuilder.paymentRows(_snapshot(
      payments: const <PaymentSlice>[
        PaymentSlice(method: 'cash', amount: 1028),
      ],
      creditTotal: 228,
    ));

    expect(rows, hasLength(2));
    expect(rows.first[0], 'نقدي');
    expect(rows.first[2], '82%');
    expect(rows.last[0], 'آجل مبيعات الفترة');
    expect(rows.last[2], '18%');
  });

  test('من غير آجل: صف واحد 100%', () {
    final rows = DashboardPdfBuilder.paymentRows(_snapshot(
      payments: const <PaymentSlice>[
        PaymentSlice(method: 'cash', amount: 500),
      ],
      creditTotal: 0,
    ));
    expect(rows, hasLength(1));
    expect(rows.single[2], '100%');
  });

  test('مفيش مدفوعات ومفيش آجل: مفيش صفوف (مش قسمة على صفر)', () {
    final rows = DashboardPdfBuilder.paymentRows(_snapshot(
      payments: const <PaymentSlice>[],
      creditTotal: 0,
    ));
    expect(rows, isEmpty);
  });
}
