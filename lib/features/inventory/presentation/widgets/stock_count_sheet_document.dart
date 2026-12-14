// lib/features/inventory/presentation/widgets/stock_count_sheet_document.dart

import '../../../../core/utils/formatters.dart';
import '../../../reports/domain/entities/report_document.dart';
import '../../domain/entities/stock_count.dart';

/// ورقة الجرد كمستند قابل للطباعة.
///
/// منفصلة عن الصفحة عشان تتعرض وتتختبر من غير واجهة، وبتستخدم نفس
/// `ReportDocument` اللي بيغذي `ReportPrintAction` («الملف جاهز» + تنزيل).
ReportDocument? buildStockCountDocument({
  required StockCountSession session,
  required List<StockCountItem> items,
  required String companyName,
  String? branchName,
}) {
  if (items.isEmpty) return null;

  int counted = 0;
  int withVariance = 0;
  final List<List<String>> rows = <List<String>>[];
  for (final StockCountItem item in items) {
    final double? actual = item.actualQuantity;
    if (actual != null) counted++;
    final double variance =
        actual == null ? 0 : actual - item.expectedQuantity;
    if (variance.abs() > 0.0001) withVariance++;
    rows.add(<String>[
      item.productName ?? item.productId,
      item.unitName ?? '—',
      AppFormatters.quantity(item.expectedQuantity),
      actual == null ? '—' : AppFormatters.quantity(actual),
      actual == null ? '—' : AppFormatters.quantity(variance),
    ]);
  }

  return ReportDocument(
    title: 'ورقة جرد',
    kindLabel: 'جرد',
    companyName: companyName,
    branchName: branchName,
    generatedAt: DateTime.now(),
    periodLabel: AppFormatters.dateTime(session.startedAt),
    sections: <ReportSection>[
      ReportSection(
        kpis: <ReportKpi>[
          ReportKpi(
            label: 'عدد الأصناف',
            value: AppFormatters.integer(items.length),
          ),
          ReportKpi(label: 'تم عدّه', value: AppFormatters.integer(counted)),
          ReportKpi(
            label: 'أصناف فيها فرق',
            value: AppFormatters.integer(withVariance),
            emphasized: withVariance > 0,
          ),
        ],
      ),
      ReportSection(
        title: 'الأصناف',
        table: ReportTable(
          headers: const <String>['الصنف', 'الوحدة', 'المتوقع', 'المعدود', 'الفرق'],
          rows: rows,
          flex: const <double>[3, 1, 1, 1, 1],
          leftAlignedColumns: const <int>[2, 3, 4],
          // على 80 مم: الصنف … الفرق، وتحته «المعدود: 22».
          thermalLabelColumn: 0,
          thermalValueColumn: 4,
          thermalDetailColumn: 3,
        ),
      ),
      const ReportSection(
        lines: <ReportLine>[
          ReportLine(label: 'توقيع العدّاد', value: '....................'),
          ReportLine(label: 'توقيع أمين المخزن', value: '....................'),
          ReportLine(label: 'اعتماد المدير', value: '....................'),
        ],
      ),
    ],
  );
}
