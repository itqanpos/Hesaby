// مستند تقارير الخزنة: الشاشة كانت بتعرض الأرقام من غير أي طباعة/تصدير.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_report_entities.dart';
import 'package:hesabi/features/cash/presentation/services/cash_report_document.dart';
import 'package:hesabi/features/reports/domain/entities/report_document.dart';

CashReportBundle _bundle() => CashReportBundle(
      period: CashReportPeriod.preset(CashReportPeriodType.thisMonth),
      summary: const CashFlowSummary(
        openingBalance: 500,
        totalIn: 1256,
        totalOut: 300,
        transactionCount: 18,
        cashIn: 1028,
        cardIn: 228,
        cashOut: 300,
      ),
      byCategory: const <CashCategoryBreakdown>[
        CashCategoryBreakdown(
            categoryName: 'مبيعات نقدي', totalIn: 1028, totalOut: 0, count: 12),
      ],
      byAccount: const <CashAccountBreakdown>[
        CashAccountBreakdown(
            accountId: 'a1',
            accountName: 'الخزنة الرئيسية',
            totalIn: 1256,
            totalOut: 300,
            count: 18),
      ],
    );

void main() {
  test('the document carries the period and the summary KPIs', () {
    final ReportDocument doc = CashReportDocument.build(_bundle());
    expect(doc.title, 'تقارير الخزنة');
    expect(doc.periodLabel, 'هذا الشهر');
    final ReportSection summary = doc.sections.first;
    final List<String> labels =
        summary.kpis!.map((ReportKpi k) => k.label).toList();
    expect(labels, contains('صافي التغيير'));
    expect(labels, contains('الرصيد الحالي'));
  });

  test('the breakdown tables are included with their rows', () {
    final ReportDocument doc = CashReportDocument.build(_bundle());
    final List<ReportSection> withTable = doc.sections
        .where((ReportSection s) => s.table != null)
        .toList();
    expect(withTable.length, 2);
    expect(withTable.first.table!.rows.single.first, 'مبيعات نقدي');
    expect(withTable.last.table!.rows.single.first, 'الخزنة الرئيسية');
  });

  test('an empty period still builds a document with the summary', () {
    final ReportDocument doc = CashReportDocument.build(
      CashReportBundle.empty(CashReportPeriod.preset(CashReportPeriodType.all)),
    );
    expect(doc.periodLabel, 'كل الفترات');
    expect(doc.sections.length, 1);
  });
}
