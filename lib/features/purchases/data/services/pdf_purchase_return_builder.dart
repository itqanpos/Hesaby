// lib/features/purchases/data/services/pdf_purchase_return_builder.dart

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../../core/printing/pdf_shared_components.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../domain/entities/purchase_return.dart';
import '../../domain/entities/purchase_return_receipt.dart';
import '../../../../app/theme/app_colors.dart';

/// مستند «مرتجع مشتريات» — 58/80 مم حراري أو A4.
///
/// ليه مستند مستقل؟ لأن [PdfPurchaseReceiptBuilder] بيطبع فاتورة مشتريات
/// (خصم وضريبة وإجمالي)، والمرتجع ورقة تانية: مفيش خصم ولا ضريبة، وفيه
/// رقم مرتجع وطريقة استرداد وأثر على رصيد المورد. تحويل الفاتورة بفلاج
/// «مرتجع» كان هيخرّب المستندين.
///
/// التخطيط: هيدر، بيانات المرتجع، جدول أصناف ٤ أعمدة، الإجمالي، وأثر
/// المرتجع على رصيد المورد، ثم ملاحظات/فوتر.
abstract final class PdfPurchaseReturnBuilder {
  static String _money(double value) => PdfSharedFormat.money(value);

  /// الأرقام بإشارة تترسم LTR: في خلية RTL علامة السالب بتقفز لآخر الرقم.
  static String _signedMoney(double value) {
    final String plain = PdfSharedFormat.money(value.abs());
    return value < 0 ? '-$plain' : plain;
  }

  /// طول الورقة الحراري محسوب من عدد الأصناف عشان المستند يفضل **صفحة
  /// واحدة**. لو سِبناه على طول ثابت، الجدول بينزل لصفحة تانية شبه فاضية.
  static double _thermalHeightMm(int lineCount) =>
      (170 + lineCount * 13.0).clamp(205.0, 900.0).toDouble();

  static Future<Uint8List> build({
    required PurchaseReturnReceipt receipt,
    required ReceiptPaperSize size,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
  }) async {
    final pw.ThemeData theme = await PdfSharedFonts.loadTheme();

    final bool isA4 = size == ReceiptPaperSize.a4;
    final double widthMm = size == ReceiptPaperSize.mm58 ? 58.0 : 80.0;

    final pw.Document document = pw.Document(
      theme: theme,
      title: 'مرتجع مشتريات ${receipt.returnNumber}',
      author: receipt.companyName,
      creator: 'Hesabi',
    );

    document.addPage(
      pw.MultiPage(
        pageFormat: isA4
            ? PdfPageFormat.a4
            : PdfPageFormat(
                widthMm * PdfPageFormat.mm,
                _thermalHeightMm(receipt.lineCount) * PdfPageFormat.mm,
                marginAll: 0,
              ),
        margin: isA4
            ? const pw.EdgeInsets.all(AppSpacing.s28)
            : const pw.EdgeInsets.fromLTRB(AppSpacing.s6, AppSpacing.s8, AppSpacing.s6, AppSpacing.s10),
        textDirection: pw.TextDirection.rtl,
        build: (pw.Context ctx) => <pw.Widget>[
          PdfSharedHeader.build(
            title: 'مرتجع مشتريات',
            subtitle: receipt.returnNumber,
            companyName: receipt.companyName,
            branchName: receipt.branchName,
            style: style,
            logoBytes: logoBytes,
            logoWidth: isA4 ? 120 : 80,
            titleFontSize: isA4 ? 14 : 12,
          ),
          pw.Divider(thickness: 0.5),
          _meta(receipt, style, isA4: isA4),
          pw.Divider(thickness: 0.5),
          pw.SizedBox(height: AppSpacing.s3),
          _itemsTable(receipt, style, isA4: isA4),
          pw.SizedBox(height: AppSpacing.s4),
          pw.Divider(thickness: 0.5),
          _total(receipt, style, isA4: isA4),
          _supplierImpact(receipt, style, isA4: isA4),
          if (receipt.hasNotes) ...<pw.Widget>[
            pw.Divider(thickness: 0.5),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: AppSpacing.s2),
              child: pw.Text(
                PdfSharedFormat.norm('ملاحظات: ${receipt.notes!.trim()}'),
                style: pw.TextStyle(
                  fontSize: PdfSharedStyle.size(style, isA4 ? 9 : 7),
                ),
              ),
            ),
          ],
          pw.SizedBox(height: AppSpacing.s6),
          PdfSharedFooter.build(
            ctx,
            style,
            customText: receipt.footer,
            showPageNumber: false,
          ),
        ],
      ),
    );

    return document.save();
  }

  // ---------------------------------------------------------------------------
  // Blocks
  // ---------------------------------------------------------------------------

  static pw.Widget _meta(
    PurchaseReturnReceipt receipt,
    PrintStyleSettings style, {
    required bool isA4,
  }) {
    final double fs = PdfSharedStyle.size(style, isA4 ? 9 : 8);
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: <pw.Widget>[
        _kv('رقم المرتجع', receipt.returnNumber, fs, numeric: false),
        _kv('التاريخ', PdfSharedFormat.date(receipt.returnDate), fs),
        _kv('المورد', receipt.supplierName, fs, numeric: false),
        if (receipt.hasOriginalInvoice)
          _kv(
            'الفاتورة الأصلية',
            receipt.purchaseInvoiceNumber!.trim(),
            fs,
            numeric: false,
          ),
        _kv('طريقة الاسترداد', receipt.refundLabel, fs, numeric: false),
        if (!receipt.isConfirmed)
          _kv('الحالة', 'ملغي — البضاعة رجعت للمخزن والمورد', fs,
              numeric: false),
      ],
    );
  }

  static pw.Widget _kv(
    String label,
    String value,
    double fontSize, {
    bool numeric = true,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: <pw.Widget>[
          pw.Text(
            PdfSharedFormat.norm(label),
            style: pw.TextStyle(fontSize: fontSize),
          ),
          pw.Flexible(
            child: pw.Text(
              PdfSharedFormat.norm(value),
              textAlign: pw.TextAlign.left,
              textDirection: numeric ? pw.TextDirection.ltr : null,
              style: pw.TextStyle(fontSize: fontSize),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _itemsTable(
    PurchaseReturnReceipt receipt,
    PrintStyleSettings style, {
    required bool isA4,
  }) {
    final double base = PdfSharedStyle.size(style, isA4 ? 9 : 7.4);

    pw.Widget cell(
      String text, {
      bool bold = false,
      bool ltr = false,
      pw.TextAlign? align,
    }) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: AppSpacing.s2, horizontal: AppSpacing.s2),
          child: pw.Text(
            PdfSharedFormat.norm(text),
            // الأرقام بتفضل LTR (عشان الإشارة والكسور) لكن بتتحاذى يمين
            // زي عنوان عمودها — غير كده الرقم بيقف بعيد تحت الفراغ بين
            // عمودين.
            textAlign: align ?? pw.TextAlign.right,
            textDirection: ltr ? pw.TextDirection.ltr : null,
            style: pw.TextStyle(
              fontSize: base,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        );

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: <pw.Widget>[
        pw.Text(
          PdfSharedFormat.norm('الأصناف المرتجعة (${receipt.lineCount})'),
          style: pw.TextStyle(
            fontSize: base + 1.5,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: AppSpacing.s3),
        pw.Table(
          columnWidths: const <int, pw.TableColumnWidth>{
            0: pw.FlexColumnWidth(3.4),
            1: pw.FlexColumnWidth(1.5),
            2: pw.FlexColumnWidth(1.9),
            3: pw.FlexColumnWidth(2.0),
          },
          children: <pw.TableRow>[
            pw.TableRow(
              repeat: true,
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: PdfColors.black, width: 0.6),
                ),
              ),
              children: <pw.Widget>[
                cell('الصنف', bold: true),
                cell('الكمية', bold: true),
                cell('التكلفة', bold: true),
                cell('الإجمالي', bold: true),
              ],
            ),
            for (final PurchaseReturnReceiptLine line in receipt.lines)
              pw.TableRow(
                children: <pw.Widget>[
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                      vertical: AppSpacing.s2,
                      horizontal: AppSpacing.s2,
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      mainAxisSize: pw.MainAxisSize.min,
                      children: <pw.Widget>[
                        pw.Text(
                          PdfSharedFormat.norm(line.productName),
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(fontSize: base),
                        ),
                        if (line.unitName.trim().isNotEmpty &&
                            line.unitName.trim() != '—')
                          pw.Text(
                            PdfSharedFormat.norm(line.unitName),
                            textAlign: pw.TextAlign.right,
                            style: pw.TextStyle(
                              fontSize: base - 1,
                              color: PdfColors.grey700,
                            ),
                          ),
                      ],
                    ),
                  ),
                  cell(PdfSharedFormat.quantity(line.quantity), ltr: true),
                  cell(_money(line.unitCost), ltr: true),
                  cell(_money(line.lineTotal), ltr: true),
                ],
              ),
          ],
        ),
      ],
    );
  }

  static pw.Widget _total(
    PurchaseReturnReceipt receipt,
    PrintStyleSettings style, {
    required bool isA4,
  }) {
    final double fs = PdfSharedStyle.size(style, isA4 ? 11 : 9);
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: AppSpacing.s2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: <pw.Widget>[
          pw.Text(
            PdfSharedFormat.norm('إجمالي المرتجع'),
            style: pw.TextStyle(
              fontSize: fs,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.Text(
            PdfSharedFormat.norm(_money(receipt.total)),
            textDirection: pw.TextDirection.ltr,
            style: pw.TextStyle(
              fontSize: fs,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  /// أثر المرتجع على رصيد المورد.
  ///
  /// المصدر `report_payables`. **تنبيه (١٧ ديسمبر):** الدالة الحالية
  /// (report_payables_core، تفريغ حي ١٦ ديسمبر) بتحسب مستحق المورد =
  /// مشتريات الفترة − دفعات الفترة، و**ما بتخصمش مرتجعات الشراء**. يعني
  /// الرقم المطبوع هنا لسه **مش** شامل أثر المرتجع اللي الإيصال بيتكلم عنه.
  /// الميجريشن `20261217_report_payables_returns_cumulative.sql` بتصلّح ده؛
  /// لحد ما تتطبّق، الكومنت القديم ده كان بيقول عكس الحقيقة.
  static pw.Widget _supplierImpact(
    PurchaseReturnReceipt receipt,
    PrintStyleSettings style, {
    required bool isA4,
  }) {
    final double fs = PdfSharedStyle.size(style, isA4 ? 9 : 8);
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: <pw.Widget>[
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: <pw.Widget>[
            pw.Text(
              PdfSharedFormat.norm('أثر المرتجع على رصيد المورد'),
              style: pw.TextStyle(fontSize: fs),
            ),
            pw.Text(
              PdfSharedFormat.norm(
                _signedMoney(-receipt.supplierBalanceImpact),
              ),
              textDirection: pw.TextDirection.ltr,
              style: pw.TextStyle(
                fontSize: fs,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ],
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 1),
          child: pw.Text(
            PdfSharedFormat.norm(
              PurchaseRefundMethod.movesCash(receipt.refundMethod)
                  ? 'بيتخصم من مستحق المورد، والمبلغ اترد لنا على الخزنة.'
                  : 'بيتخصم من مستحق المورد (مفيش حركة كاش).',
            ),
            textAlign: pw.TextAlign.right,
            style: pw.TextStyle(
              fontSize: fs - 1,
              color: PdfColors.grey700,
            ),
          ),
        ),
      ],
    );
  }
}
