// lib/features/cash/presentation/widgets/cash_voucher_print.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:typed_data';

import '../../../../core/printing/pdf_handoff.dart';
import '../../../../core/utils/file_names.dart';
import '../../../../core/utils/formatters.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import '../../../reports/data/services/pdf_report_builder.dart';
import '../../../reports/domain/entities/report_document.dart';
import '../../../settings/domain/entities/company_settings.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../domain/entities/cash_entities.dart';

/// يطبع سند قبض أو صرف لحركة خزنة.
///
/// نفس مسار كل مستندات التطبيق: اختيار مقاس (A4 تفصيلي أو 80 مم ملخص،
/// الافتراضي A4 زي تقرير الوردية)، بعدين `handOffPdf`. على الويب ده معناه
/// نافذة «الملف جاهز» + تنزيل PDF، ومفيش أي طباعة مباشرة من المتصفح.
/// مستند سند القبض/الصرف. منفصل عن الطباعة عشان يتختبر ويتعرض من غير
/// ما نفتح نافذة أو نطبع.
ReportDocument buildCashVoucherDocument({
  required CashTransaction transaction,
  required String companyName,
  String? branchName,
}) {
  final bool isReceipt = transaction.direction == CashDirection.inFlow;
  return ReportDocument(
    title: isReceipt ? 'سند قبض' : 'سند صرف',
    // مش تقرير: الهيدر بيكتب «سند» فوق عنوان السند.
    kindLabel: 'سند',
    companyName: companyName,
    branchName: branchName,
    generatedAt: DateTime.now(),
    periodLabel: AppFormatters.dateTime(transaction.transactionDate),
    sections: <ReportSection>[
      ReportSection(
        title: 'تفاصيل السند',
        kpis: <ReportKpi>[
          ReportKpi(
            label: 'المبلغ',
            value: AppFormatters.money(transaction.amount),
            emphasized: true,
          ),
          ReportKpi(label: 'الاتجاه', value: transaction.direction.label),
          ReportKpi(label: 'الحساب', value: transaction.accountName),
          if (transaction.categoryName != null)
            ReportKpi(label: 'البند', value: transaction.categoryName!),
          if (transaction.reference != null &&
              transaction.reference!.trim().isNotEmpty)
            ReportKpi(label: 'المرجع', value: transaction.reference!),
          if (transaction.notes != null && transaction.notes!.trim().isNotEmpty)
            ReportKpi(label: 'ملاحظات', value: transaction.notes!),
        ],
      ),
      // سطرين التوقيع: الورقة دي بتتوقع في الخزنة، فمحتاجة مكان للتوقيع.
      const ReportSection(
        lines: <ReportLine>[
          ReportLine(label: 'توقيع المستلم', value: '....................'),
          ReportLine(label: 'توقيع أمين الخزنة', value: '....................'),
        ],
      ),
    ],
  );
}

Future<void> printCashVoucher({
  required BuildContext context,
  required WidgetRef ref,
  required CashTransaction transaction,
}) async {
  final ReceiptPaperSize? size = await showDialog<ReceiptPaperSize>(
    context: context,
    builder: (BuildContext ctx) => SimpleDialog(
      title: const Text('اختر مقاس الطباعة'),
      children: <Widget>[
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, ReceiptPaperSize.a4),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Row(children: <Widget>[
              Icon(Icons.description_outlined),
              SizedBox(width: 8),
              Text('A4 (تفصيلي)'),
            ]),
          ),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, ReceiptPaperSize.mm80),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Row(children: <Widget>[
              Icon(Icons.receipt_long_outlined),
              SizedBox(width: 8),
              Text('إيصال حراري 80 مم (ملخص)'),
            ]),
          ),
        ),
      ],
    ),
  );

  if (size == null || !context.mounted) return;

  final CompanySettings? settings = ref.read(companySettingsProvider).valueOrNull;
  final PrintStyleSettings style = settings == null
      ? const PrintStyleSettings.defaults()
      : PrintStyleSettings.fromCompanySettings(settings);
  final companyContext = ref.read(companyContextProvider);

  final ReportDocument document = buildCashVoucherDocument(
    transaction: transaction,
    companyName: companyContext.currentCompany?.name ?? '—',
    branchName: companyContext.currentBranch?.name,
  );

  if (!context.mounted) return;

  final Uint8List bytes = await PdfReportBuilder.build(
    document: document,
    style: style,
    size: size,
  );

  if (!context.mounted) return;
  final bool isReceipt = transaction.direction == CashDirection.inFlow;
  await handOffPdf(
    bytes: bytes,
    filename: '${isReceipt ? 'receipt' : 'payment'}-'
        '${FileNames.dateTime(DateTime.now())}.pdf',
    context: context,
  );
}
