// lib/features/cash/data/services/pdf_shift_report_thermal_builder.dart

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/printing/pdf_shared_components.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../domain/entities/cash_entities.dart';
import '../../domain/shift_totals.dart';

/// تقرير الوردية على الورق الحراري (58/80 مم) — مستند خاص بيه.
///
/// ليه مش `PdfReportBuilder`؟ لأن الفرع الحراري هناك بيرسم الـKPIs بس، فأي
/// تقرير يتطبع على 80 مم بيطلع ملخص من غير جداول. تقرير وردية من غير حركات
/// مش تقرير، وتغيير `PdfReportBuilder` كان هيمس كل التقارير مرة واحدة.
///
/// التخطيط: هيدر، ملخص (بأرقام اتجاهها LTR عشان علامة السالب تفضل قبل
/// الرقم)، وجدول حركات ٣ أعمدة زي كشف المورد: الوقت / الحركة وتحتها الحساب
/// / المبلغ بإشارة.
abstract final class PdfShiftReportThermalBuilder {
  static String _money(double value) => PdfSharedFormat.money(value);

  /// الأرقام بإشارة لازم تترسم LTR: في خلية RTL علامة السالب بتقفز لآخر
  /// الرقم («8.00-») بدل أوله.
  static String _signedMoney(double value) {
    final String plain = PdfSharedFormat.money(value.abs());
    if (value < 0) {
      return '-$plain';
    }
    return plain;
  }

  static Future<Uint8List> build({
    required Shift shift,
    required List<CashTransaction> transactions,
    required String cashierName,
    required double expected,
    required double? actual,
    required double? diff,
    required ShiftTotals totals,
    required ReceiptPaperSize size,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    String? companyName,
    String? branchName,
    Uint8List? logoBytes,
  }) async {
    final pw.ThemeData theme = await PdfSharedFonts.loadTheme();
    final pw.Document document = pw.Document(
      theme: theme,
      title: 'تقرير وردية',
      author: 'Hesabi',
      creator: 'Hesabi',
    );

    final double widthMm = size == ReceiptPaperSize.mm58 ? 58.0 : 80.0;
    final double heightMm =
        (180 + transactions.length * 14.0).clamp(210.0, 900.0).toDouble();

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat(
          widthMm * PdfPageFormat.mm,
          heightMm * PdfPageFormat.mm,
          marginAll: 0,
        ),
        margin: const pw.EdgeInsets.fromLTRB(6, 8, 6, 10),
        textDirection: pw.TextDirection.rtl,
        build: (pw.Context ctx) => <pw.Widget>[
          PdfSharedHeader.build(
            title: 'تقرير وردية',
            subtitle: 'وردية ${PdfSharedFormat.dayDate(shift.openedAt)}',
            companyName: companyName,
            branchName: branchName,
            style: style,
            logoBytes: logoBytes,
            logoWidth: 80,
            titleFontSize: 12,
          ),
          pw.Divider(thickness: 0.5),
          _row('الكاشير', cashierName, style, numeric: false),
          _row('الافتتاحي', _money(shift.openingBalance), style),
          // نفس تفصيل الشاشة وشيت القفل: بنود الدرج، صافي النقد، المتوقع.
          for (final ShiftCashLine line in totals.cashLines)
            _row(
              line.label,
              _signedMoney(line.signedAmount),
              style,
            ),
          _row('صافي النقد', _money(totals.netCash), style, emphasized: true),
          if (totals.cardIn != 0)
            _row('بطاقة (مش في الدرج)', _money(totals.cardIn), style),
          _row('المتوقع', _money(expected), style),
          _row('الفعلي (المعدود)',
              actual == null ? '—' : _money(actual), style),
          _row('الفرق', diff == null ? '—' : _signedMoney(diff), style,
              emphasized: true),
          pw.Divider(thickness: 0.5),
          pw.SizedBox(height: AppSpacing.s4),
          _entriesTable(transactions),
          pw.SizedBox(height: AppSpacing.s6),
          PdfSharedFooter.build(ctx, style, showPageNumber: false),
        ],
      ),
    );

    return document.save();
  }

  static pw.Widget _row(
    String label,
    String value,
    PrintStyleSettings style, {
    bool numeric = true,
    bool emphasized = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: <pw.Widget>[
          pw.Text(
            PdfSharedFormat.norm(label),
            style: pw.TextStyle(fontSize: PdfSharedStyle.size(style, 9)),
          ),
          pw.Text(
            PdfSharedFormat.norm(value),
            textDirection: numeric ? pw.TextDirection.ltr : null,
            style: pw.TextStyle(
              fontSize: PdfSharedStyle.size(style, 9),
              fontWeight: emphasized
                  ? PdfSharedStyle.weight(style, emphasized: true)
                  : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _entriesTable(List<CashTransaction> transactions) {
    const double base = 6.5;
    pw.Widget cell(String text, {bool bold = false, bool ltr = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2, horizontal: 2),
          child: pw.Text(
            PdfSharedFormat.norm(text),
            textAlign: ltr ? pw.TextAlign.left : pw.TextAlign.right,
            textDirection: ltr ? pw.TextDirection.ltr : null,
            style: pw.TextStyle(
              fontSize: base,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        );

    String time(DateTime at) =>
        '${at.hour.toString().padLeft(2, '0')}:'
        '${at.minute.toString().padLeft(2, '0')}';

    String signed(CashTransaction tx) => tx.direction == CashDirection.inFlow
        ? '+${PdfSharedFormat.money(tx.amount)}'
        : '-${PdfSharedFormat.money(tx.amount)}';

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: <pw.Widget>[
        pw.Text(
          PdfSharedFormat.norm('تفاصيل الحركات (${transactions.length})'),
          style: pw.TextStyle(
            fontSize: base + 1.5,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: AppSpacing.s3),
        pw.Table(
          columnWidths: const <int, pw.TableColumnWidth>{
            0: pw.FlexColumnWidth(1.3),
            1: pw.FlexColumnWidth(3.9),
            2: pw.FlexColumnWidth(2.2),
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
                cell('الوقت', bold: true),
                cell('الحركة', bold: true),
                cell('المبلغ', bold: true),
              ],
            ),
            for (final CashTransaction tx in transactions)
              pw.TableRow(
                children: <pw.Widget>[
                  cell(time(tx.transactionDate)),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                        vertical: 2, horizontal: 2),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      mainAxisSize: pw.MainAxisSize.min,
                      children: <pw.Widget>[
                        pw.Text(
                          PdfSharedFormat.norm(
                            tx.direction == CashDirection.inFlow
                                ? 'وارد'
                                : 'صادر',
                          ),
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(fontSize: base),
                        ),
                        if (tx.accountName.trim().isNotEmpty)
                          pw.Text(
                            PdfSharedFormat.norm(tx.accountName),
                            textAlign: pw.TextAlign.right,
                            style: pw.TextStyle(
                              fontSize: base - 1,
                              color: PdfColors.grey700,
                            ),
                          ),
                      ],
                    ),
                  ),
                  cell(signed(tx), bold: true, ltr: true),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
