// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test test/manual/report_pdf_manual.dart
// بيولّد تقارير A4 و80مم حقيقية في /downloads للفحص البصري.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_report_entities.dart';
import 'package:hesabi/features/cash/presentation/services/cash_report_document.dart';
import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import 'package:hesabi/features/reports/data/services/pdf_report_builder.dart';
import 'package:hesabi/features/reports/domain/entities/report_document.dart';

ReportDocument _stockValuation(int rows) => ReportDocument(
      title: 'تقييم المخزون',
      companyName: 'شركة اختبار',
      branchName: 'الرئيسي',
      generatedAt: DateTime(2026, 12, 14, 14, 30),
      sections: <ReportSection>[
        ReportSection(
          kpis: <ReportKpi>[
            const ReportKpi(label: 'إجمالي القيمة', value: '12,450.00 ج.م', emphasized: true),
            const ReportKpi(label: 'عدد المنتجات', value: '27'),
            const ReportKpi(label: 'إجمالي الكميات', value: '310'),
          ],
        ),
        ReportSection(
          title: 'تفاصيل المخزون',
          table: ReportTable(
            headers: const <String>['#', 'المنتج', 'الكمية', 'متوسط التكلفة', 'القيمة'],
            flex: const <double>[0.4, 2.4, 1.0, 1.3, 1.4],
            rows: <List<String>>[
              for (int i = 0; i < rows; i++)
                <String>[
                  '${i + 1}',
                  'أرز مصري ${i + 1} كيلو',
                  '${i + 1}',
                  '32.00 ج.م',
                  '${(i + 1) * 32}.00 ج.م',
                ],
            ],
          ),
        ),
      ],
    );

CashReportBundle _cash() => CashReportBundle(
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
        CashCategoryBreakdown(categoryName: 'مبيعات نقدي', totalIn: 1028, totalOut: 0, count: 12),
        CashCategoryBreakdown(categoryName: 'تحصيل آجل', totalIn: 228, totalOut: 0, count: 3),
        CashCategoryBreakdown(categoryName: 'مصروفات', totalIn: 0, totalOut: 300, count: 3),
      ],
      byAccount: const <CashAccountBreakdown>[
        CashAccountBreakdown(accountId: 'a1', accountName: 'الخزنة الرئيسية', totalIn: 1256, totalOut: 300, count: 18),
      ],
    );

void main() {
  test('render reports', () async {
    Future<void> write(String name, ReportDocument doc, ReceiptPaperSize size) async {
      final Uint8List bytes =
          await PdfReportBuilder.build(document: doc, size: size);
      File('/downloads/$name.pdf').writeAsBytesSync(bytes);
    }

    await write('rep-stock-a4', _stockValuation(27), ReceiptPaperSize.a4);
    await write('rep-stock-80', _stockValuation(27), ReceiptPaperSize.mm80);
    await write('rep-cash-a4', CashReportDocument.build(_cash()), ReceiptPaperSize.a4);
    await write('rep-cash-80', CashReportDocument.build(_cash()), ReceiptPaperSize.mm80);
    // ignore: avoid_print
    print('done');
  });
}
