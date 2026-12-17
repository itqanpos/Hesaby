// test/features/reports/report_receipt_summary_test.dart
//
// «طباعة على الإيصال» بتطبع ملخص التقرير: الأرقام (KPIs والبنود النصية) مع
// الفترة والفرع، من غير الجداول التفصيلية — جدول تقرير كامل مستحيل يتقرأ على
// 80 مم. الاختبار بيثبّت الشكل ده وكمان إن إجراءات الطباعة بقت بنود في قائمة
// ⋮ (مفيش زرار إجراء ظاهر في هيدر صفحة تقرير).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/reports/domain/entities/report_document.dart';
import 'package:hesabi/features/reports/presentation/widgets/report_print_action.dart';
import 'package:hesabi/shared/layouts/page_action.dart';

ReportDocument _document() => ReportDocument(
      title: 'ملخص المبيعات',
      periodLabel: 'هذا الشهر',
      companyName: 'شركة الاختبار',
      branchName: 'الفرع الرئيسي',
      generatedAt: DateTime(2026, 12, 17, 1),
      sections: <ReportSection>[
        ReportSection(
          title: 'الإجماليات',
          kpis: const <ReportKpi>[
            ReportKpi(label: 'المبيعات', value: '11,125.00'),
            ReportKpi(label: 'المدفوع', value: '10,214.10'),
          ],
        ),
        ReportSection(
          title: 'الأصناف',
          table: const ReportTable(
            headers: <String>['الصنف', 'الكمية'],
            rows: <List<String>>[
              <String>['صنف أ', '3'],
              <String>['صنف ب', '5'],
            ],
          ),
        ),
        ReportSection(
          lines: const <ReportLine>[
            ReportLine(label: 'نسبة الربح', value: '18.4%'),
          ],
        ),
      ],
    );

void main() {
  test('ملخص الإيصال بياخد الأرقام وبيسيب الجداول', () {
    final ReportDocument summary = receiptSummaryOf(_document());

    expect(summary.title, 'ملخص المبيعات');
    expect(summary.periodLabel, 'هذا الشهر');
    expect(summary.branchName, 'الفرع الرئيسي');

    final bool anyTable = summary.sections
        .any((ReportSection s) => s.table != null);
    expect(anyTable, isFalse, reason: 'الجدول مش بيتطبع على الإيصال');

    final List<String> labels = <String>[
      for (final ReportSection s in summary.sections)
        for (final ReportKpi k in s.kpis ?? const <ReportKpi>[]) k.label,
    ];
    expect(labels, <String>['المبيعات', 'المدفوع']);

    final bool hasProfitLine = summary.sections.any(
      (ReportSection s) => (s.lines ?? const <ReportLine>[])
          .any((ReportLine l) => l.label == 'نسبة الربح'),
    );
    expect(hasProfitLine, isTrue);
  });

  testWidgets('إجراءات التقرير: «طباعة على الإيصال» و«طباعة / مشاركة» جوه ⋮',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Consumer(
              builder: (BuildContext context, WidgetRef ref, Widget? _) {
                final List<PageAction> actions = reportPrintActions(
                  context: context,
                  ref: ref,
                  documentBuilder: () => null,
                );
                return Scaffold(
                  appBar: AppBar(
                    actions: <Widget>[
                      PageActionsMenu(actions: actions),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );

    // زرار واحد ظاهر (⋮) — مفيش أيقونة طباعة عائمة في الهيدر.
    expect(find.byIcon(Icons.more_horiz), findsOneWidget);
    expect(find.byIcon(Icons.receipt_long_outlined), findsNothing);

    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();

    expect(find.text('طباعة على الإيصال'), findsOneWidget);
    expect(find.text('طباعة / مشاركة'), findsOneWidget);
  });
}
