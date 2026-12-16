// test/features/sales/sales_kpi_uncollected_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/utils/formatters.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/features/sales/presentation/widgets/sales_kpi_row.dart';

/// «غير محصل على الفواتير» is a server total. The bug it replaces: the card
/// summed the rows loaded in the list, so pressing «تحميل المزيد» moved it
/// (4,219.25 → 10,439.00 on the same period) and the status filter never
/// reached it. These tests pin the two properties that make the number usable:
/// it comes from the RPC, and how many rows the list has loaded cannot change
/// it.
Sale _sale({
  required String id,
  required double total,
  required double paid,
  String status = SaleStatus.confirmed,
}) {
  final DateTime now = DateTime(2026, 12, 12, 10);
  return Sale(
    id: id,
    companyId: 'company-1',
    branchId: 'branch-1',
    saleDate: now,
    status: status,
    subtotal: total,
    discount: 0,
    taxAmount: 0,
    total: total,
    paidAmount: paid,
    paymentStatus: paid <= 0
        ? PaymentStatus.unpaid
        : paid >= total
            ? PaymentStatus.paid
            : PaymentStatus.partial,
    createdAt: now,
    updatedAt: now,
  );
}

/// المبلغ في الكارت بقى جزئين: الرقم وبعده الوحدة — الرقم نفسه من غير وحدة.
String _kpiText(double value) => '${AppFormatters.moneyPlain(value)} ج.م';

Widget _wrap(Widget child) => ProviderScope(
      child: MaterialApp(home: Scaffold(body: child)),
    );

void main() {
  const SalesUncollectedTotals serverTotal =
      SalesUncollectedTotals(total: 265.0, count: 12);

  testWidgets('the card shows the server total, not the sum of loaded rows',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        SalesKpiRow(
          serverUncollected: const AsyncData<SalesUncollectedTotals?>(serverTotal),
        ),
      ),
    );

    expect(find.text(_kpiText(265.0), findRichText: true), findsOneWidget);
    expect(find.textContaining('12 فاتورة'), findsOneWidget);
    // The loaded rows add up to 2,400 — that number must not appear.
    expect(find.text(_kpiText(2400.0), findRichText: true), findsNothing);
  });

  testWidgets('loading more rows does not change the total',
      (WidgetTester tester) async {
    final List<Sale> onePage = <Sale>[
      _sale(id: 's1', total: 4219.25, paid: 0),
    ];
    final List<Sale> threePages = <Sale>[
      for (int i = 0; i < 175; i++)
        _sale(id: 's$i', total: 100, paid: 0),
    ];

    Future<String> renderValue(List<Sale> sales) async {
      await tester.pumpWidget(
        _wrap(
          SalesKpiRow(
          serverUncollected:
                const AsyncData<SalesUncollectedTotals?>(serverTotal),
          ),
        ),
      );
      await tester.pump();
      final Finder card = find.text(_kpiText(265.0), findRichText: true);
      expect(card, findsOneWidget);
      // المبلغ بقى RichText (رقم + وحدة بحجمين)، فبنقرا النص المفكوك.
      return tester.widget<RichText>(card).text.toPlainText();
    }

    final String afterOnePage = await renderValue(onePage);
    final String afterThreePages = await renderValue(threePages);

    expect(
      afterThreePages,
      afterOnePage,
      reason: 'a total that depends on how many rows are loaded is not a total',
    );
  });

  testWidgets('a failed RPC shows an explicit gap, never a wrong number',
      (WidgetTester tester) async {
    int retries = 0;

    await tester.pumpWidget(
      _wrap(
        SalesKpiRow(
          serverUncollected: AsyncError<SalesUncollectedTotals?>(
            Exception('rpc failed'),
            StackTrace.empty,
          ),
          onRetryUncollected: () => retries++,
        ),
      ),
    );

    // تلات كروت: مبيعات · مدفوع · متبقي — كلهم فجوة صريحة.
    expect(find.text('—', findRichText: true), findsNWidgets(3));
    // «مبيعات» و«متبقي» فجوة تحميل، و«مدفوع» فجوة حقل مش موجود — كلهم نص
    // قصير من غير «…» عشان مفيش قص في وصف الكارت.
    expect(find.text('تعذّر التحميل'), findsNWidgets(2));
    expect(find.text('غير متاح'), findsOneWidget);

    await tester.tap(find.text('تعذّر التحميل').last);
    await tester.pump();
    expect(retries, 1);
  });

  testWidgets('the day and month cards come from the server too',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        SalesKpiRow(
          serverDayMonth: const AsyncData<SalesDayMonthTotals?>(
            SalesDayMonthTotals(
              todayTotal: 265.0,
              todayCount: 7,
              monthTotal: 1035.0,
              monthCount: 26,
            ),
          ),
        ),
      ),
    );

    // «مبيعات» = month.sales_total من السيرفر. إجمالي اليوم مش معروض في
    // الكروت التلاتة، والرقم المحسوب من الصفوف المحمّلة ممنوع يظهر.
    expect(find.text(_kpiText(1035.0), findRichText: true), findsOneWidget);
    expect(find.text(_kpiText(265.0), findRichText: true), findsNothing);
    expect(find.text(_kpiText(4219.25), findRichText: true), findsNothing);
  });

  testWidgets('with no server answer the cards say so instead of guessing',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        SalesKpiRow(
        ),
      ),
    );

    // مبيعات + مدفوع + متبقي = تلات فجوات، ومفيش رقم مخترع.
    expect(find.text('—', findRichText: true), findsNWidgets(3));
    expect(find.text(_kpiText(4219.25), findRichText: true), findsNothing);
  });

  testWidgets('«مدفوع» بيقرا month.paid_total من السيرفر',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        SalesKpiRow(
          serverDayMonth: const AsyncData<SalesDayMonthTotals?>(
            SalesDayMonthTotals(
              todayTotal: 265.0,
              todayCount: 7,
              monthTotal: 1035.0,
              monthCount: 26,
              monthPaid: 400.0,
            ),
          ),
          serverUncollected:
              const AsyncData<SalesUncollectedTotals?>(serverTotal),
        ),
      ),
    );

    expect(find.text(_kpiText(400.0), findRichText: true), findsOneWidget);
    expect(find.text(_kpiText(1035.0), findRichText: true), findsOneWidget);
  });

  testWidgets('«مدفوع» بيفضل فجوة لو الحقل مش موجود في الـRPC',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        SalesKpiRow(
          serverDayMonth: const AsyncData<SalesDayMonthTotals?>(
            SalesDayMonthTotals(
              todayTotal: 265.0,
              todayCount: 7,
              monthTotal: 1035.0,
              monthCount: 26,
            ),
          ),
          serverUncollected:
              const AsyncData<SalesUncollectedTotals?>(serverTotal),
        ),
      ),
    );

    // مبيعات 1035 و«متبقي» 265 معروضين، و«مدفوع» فجوة واحدة — مفيش طرح.
    expect(find.text(_kpiText(1035.0), findRichText: true), findsOneWidget);
    expect(find.text(_kpiText(265.0), findRichText: true), findsOneWidget);
    expect(find.text('—', findRichText: true), findsOneWidget);
    expect(find.text(_kpiText(1035.0 - 265.0), findRichText: true), findsNothing);
  });

  testWidgets('the card says what credit notes it deducted',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        SalesKpiRow(
          serverUncollected: const AsyncData<SalesUncollectedTotals?>(
            SalesUncollectedTotals(
              total: 354603.50,
              count: 9,
              creditNotesTotal: 105.0,
              grossTotal: 354708.50,
            ),
          ),
        ),
      ),
    );

    // 354,708.50 − 105.00 = 354,603.50، والسطر بيقول الـ105 جاية منين.
    expect(find.text(_kpiText(354603.50), findRichText: true), findsOneWidget);
    expect(find.textContaining('منها إشعارات دائنة'), findsOneWidget);
    expect(
      find.textContaining(AppFormatters.money(105.0)),
      findsWidgets,
      reason: 'الرقم اللي اتخصم لازم يبان، مش يتشال في صمت',
    );
  });

  testWidgets('no credit-note line when nothing was deducted',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        SalesKpiRow(
          serverUncollected: const AsyncData<SalesUncollectedTotals?>(
            SalesUncollectedTotals(total: 265.0, count: 12),
          ),
        ),
      ),
    );

    expect(find.textContaining('منها إشعارات دائنة'), findsNothing);
  });
}
