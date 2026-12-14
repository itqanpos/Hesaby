// lib/features/cash/presentation/services/cash_report_document.dart

import '../../../../core/utils/formatters.dart';
import '../../../reports/domain/entities/report_document.dart';
import '../../domain/entities/cash_report_entities.dart';

/// بيحوّل تقرير الخزنة لمستند قابل للطباعة/التصدير.
///
/// شاشة «تقارير الخزنة» كانت بتعرض الأرقام بس — مفيش زرار طباعة ولا تصدير
/// ولا اختصار، بخلاف باقي التقارير. المستند هنا بيستخدم نفس مسار
/// `ReportPrintAction` اللي كل التقارير بتستخدمه، فمفيش تنسيق جديد.
abstract final class CashReportDocument {
  static ReportDocument build(CashReportBundle bundle) {
    final CashFlowSummary s = bundle.summary;

    return ReportDocument(
      title: 'تقارير الخزنة',
      periodLabel: bundle.period.isAll ? 'كل الفترات' : bundle.period.label,
      companyName: '',
      generatedAt: DateTime.now(),
      sections: <ReportSection>[
        ReportSection(
          title: 'الملخص',
          kpis: <ReportKpi>[
            ReportKpi(
              label: 'الرصيد الافتتاحي',
              value: AppFormatters.money(s.openingBalance),
            ),
            ReportKpi(
              label: 'وارد',
              value: AppFormatters.money(s.totalIn),
            ),
            ReportKpi(
              label: 'صادر',
              value: AppFormatters.money(s.totalOut),
            ),
            ReportKpi(
              label: 'صافي التغيير',
              value: AppFormatters.money(s.netChange),
              emphasized: true,
            ),
            ReportKpi(
              label: 'الرصيد الحالي',
              value: AppFormatters.money(s.closingBalance),
              emphasized: true,
            ),
            ReportKpi(
              label: 'عدد الحركات',
              value: AppFormatters.integer(s.transactionCount),
            ),
          ],
          lines: <ReportLine>[
            ReportLine(label: 'نقدي داخل', value: AppFormatters.money(s.cashIn)),
            ReportLine(label: 'بطاقة داخل', value: AppFormatters.money(s.cardIn)),
            ReportLine(label: 'نقدي خارج', value: AppFormatters.money(s.cashOut)),
            ReportLine(label: 'بطاقة خارج', value: AppFormatters.money(s.cardOut)),
          ],
        ),
        if (bundle.byCategory.isNotEmpty)
          ReportSection(
            title: 'حسب التصنيف',
            table: ReportTable(
              headers: const <String>['التصنيف', 'وارد', 'صادر', 'الصافي', 'عدد'],
              flex: const <double>[2.4, 1.4, 1.4, 1.4, 0.8],
              leftAlignedColumns: const <int>[0],
              rows: <List<String>>[
                for (final CashCategoryBreakdown row in bundle.byCategory)
                  <String>[
                    row.categoryName,
                    AppFormatters.moneyPlain(row.totalIn),
                    AppFormatters.moneyPlain(row.totalOut),
                    AppFormatters.moneyPlain(row.netChange),
                    AppFormatters.integer(row.count),
                  ],
              ],
            ),
          ),
        if (bundle.byAccount.isNotEmpty)
          ReportSection(
            title: 'حسب الحساب',
            table: ReportTable(
              headers: const <String>['الحساب', 'وارد', 'صادر', 'الصافي', 'عدد'],
              flex: const <double>[2.4, 1.4, 1.4, 1.4, 0.8],
              leftAlignedColumns: const <int>[0],
              rows: <List<String>>[
                for (final CashAccountBreakdown row in bundle.byAccount)
                  <String>[
                    row.accountName,
                    AppFormatters.moneyPlain(row.totalIn),
                    AppFormatters.moneyPlain(row.totalOut),
                    AppFormatters.moneyPlain(row.netChange),
                    AppFormatters.integer(row.count),
                  ],
              ],
            ),
          ),
      ],
    );
  }
}
