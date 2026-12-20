// lib/features/suppliers/data/services/pdf_supplier_statement_builder.dart

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../../core/printing/pdf_shared_components.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../domain/entities/supplier_statement.dart';
import '../../../../app/theme/app_colors.dart';

/// Builds a PDF document from a [SupplierStatement].
///
/// **Unified Template:** uses `PdfSharedHeader`, `PdfSharedFooter`, and
/// `PdfSharedFormat` for visual consistency across the app.
///
/// **Supports:**
/// * `ReceiptPaperSize.a4` — Full detailed table (multi-page).
/// * `ReceiptPaperSize.mm80` / `mm58` — Thermal summary (KPIs only).
abstract final class PdfSupplierStatementBuilder {
  static Future<Uint8List> build({
    required SupplierStatement statement,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
    ReceiptPaperSize size = ReceiptPaperSize.a4,
    String? companyName,
    String? branchName,
    String? companyAddress,
    String? companyPhone,
    String? taxNumber,
    String? commercialRegister,
  }) async {
    final pw.ThemeData theme = await PdfSharedFonts.loadTheme();

    final pw.Document document = pw.Document(
      theme: theme,
      title: 'كشف حساب مورد - ${statement.supplier.name}',
      author: 'Hesabi',
      creator: 'Hesabi',
    );

    if (size != ReceiptPaperSize.a4) {
      // 🔴 طباعة حرارية: ملخص فقط
      // الورق الحراري مالهوش طول ثابت: بنحسب الطول من عدد الحركات عشان
      // جدول الحركات مايتقطعش. قبل كده كانت صفحة ثابتة 160 مم بتعرض الملخص
      // بس، فالكشف كان بيطلع من غير ولا سطر حركة.
      final double heightMm =
          (170 + statement.entries.length * 14.0).clamp(200.0, 900.0).toDouble();
      document.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat(
            80 * PdfPageFormat.mm,
            heightMm * PdfPageFormat.mm,
            marginAll: 0,
          ),
          margin: const pw.EdgeInsets.fromLTRB(AppSpacing.s6, AppSpacing.s8, AppSpacing.s6, AppSpacing.s10),
          textDirection: pw.TextDirection.rtl,
          build: (pw.Context ctx) => <pw.Widget>[_buildThermalContent(
            statement: statement,
            style: style,
            logoBytes: logoBytes,
            companyName: companyName,
            branchName: branchName,
            companyAddress: companyAddress,
            companyPhone: companyPhone,
            taxNumber: taxNumber,
            commercialRegister: commercialRegister,
            context: ctx,
          )],
        ),
      );
    } else {
      // 🟢 A4: تفصيل كامل
      document.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(AppSpacing.s24),
          textDirection: pw.TextDirection.rtl,
          header: (pw.Context context) => PdfSharedHeader.build(
            title: 'كشف حساب مورد',
            subtitle: statement.supplier.name,
            companyName: companyName,
            branchName: branchName,
            address: companyAddress,
            phone: companyPhone,
            taxNumber: taxNumber,
            commercialRegister: commercialRegister,
            style: style,
            logoBytes: logoBytes,
            logoWidth: 130,
            titleFontSize: 16,
          ),
          footer: (pw.Context context) =>
              PdfSharedFooter.build(context, style),
          build: (pw.Context context) => _buildA4Content(statement, style),
        ),
      );
    }

    return document.save();
  }

  // ---------------------------------------------------------------------------
  // A4 Content
  // ---------------------------------------------------------------------------

  static List<pw.Widget> _buildA4Content(
    SupplierStatement statement,
    PrintStyleSettings style,
  ) {
    return <pw.Widget>[
      _buildInfoBlockA4(statement, style),
      pw.SizedBox(height: AppSpacing.s12),
      _buildTableA4(statement, style),
      pw.SizedBox(height: AppSpacing.s12),
      _buildSummaryBlockA4(statement, style),
    ];
  }

  static pw.Widget _buildInfoBlockA4(
    SupplierStatement statement,
    PrintStyleSettings style,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(AppSpacing.s8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          _infoRowA4('المورد', statement.supplier.name, style),
          if (statement.supplier.hasPhone)
            _infoRowA4('الهاتف', statement.supplier.phone!, style),
          if (statement.supplier.hasCode)
            _infoRowA4('الكود', statement.supplier.code!, style),
          _infoRowA4(
            'الفترة',
            PdfSharedFormat.period(statement.fromDate, statement.toDate),
            style,
          ),
          _infoRowA4(
            'تاريخ الإصدار',
            PdfSharedFormat.date(statement.generatedAt),
            style,
          ),
        ],
      ),
    );
  }

  static pw.Widget _infoRowA4(
    String label,
    String value,
    PrintStyleSettings style,
  ) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: <pw.Widget>[
          pw.Text(
            PdfSharedFormat.norm(label),
            style: pw.TextStyle(
              fontSize: PdfSharedStyle.size(style, 9),
              fontWeight:
                  PdfSharedStyle.weight(style, emphasized: false),
            ),
          ),
          pw.Text(
            PdfSharedFormat.norm(value),
            style: pw.TextStyle(
              fontSize: PdfSharedStyle.size(style, 9),
              fontWeight:
                  PdfSharedStyle.weight(style, emphasized: true),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildTableA4(
    SupplierStatement statement,
    PrintStyleSettings style,
  ) {
    final double fontSize = PdfSharedStyle.size(style, 9);

    return pw.Table(
      border: PdfSharedTable.border,
      columnWidths: const <int, pw.TableColumnWidth>{
        0: pw.FlexColumnWidth(1.6),
        1: pw.FlexColumnWidth(3.4),
        2: pw.FlexColumnWidth(1.4),
        3: pw.FlexColumnWidth(1.4),
        4: pw.FlexColumnWidth(1.6),
      },
      children: <pw.TableRow>[
        _headerRowA4(fontSize: fontSize, style: style),
        _openingBalanceRowA4(statement, fontSize, style),
        for (final SupplierStatementEntry entry in statement.entries)
          _entryRowA4(entry, fontSize, style),
      ],
    );
  }

  static pw.TableRow _headerRowA4({
    required double fontSize,
    required PrintStyleSettings style,
  }) {
    return pw.TableRow(
      decoration: PdfSharedTable.headerDecoration,
      children: <pw.Widget>[
        _cellA4('التاريخ',
            fontSize: fontSize,
            style: style,
            emphasized: true,
            center: true),
        _cellA4('البيان',
            fontSize: fontSize,
            style: style,
            emphasized: true,
            center: true),
        _cellA4('مدين',
            fontSize: fontSize,
            style: style,
            emphasized: true,
            center: true),
        _cellA4('دائن',
            fontSize: fontSize,
            style: style,
            emphasized: true,
            center: true),
        _cellA4('الرصيد',
            fontSize: fontSize,
            style: style,
            emphasized: true,
            center: true),
      ],
    );
  }

  static pw.TableRow _openingBalanceRowA4(
    SupplierStatement statement,
    double fontSize,
    PrintStyleSettings style,
  ) {
    return pw.TableRow(
      decoration: PdfSharedTable.totalsDecoration,
      children: <pw.Widget>[
        _cellA4('—', fontSize: fontSize, style: style, center: true),
        _cellA4('رصيد افتتاحي',
            fontSize: fontSize, style: style, emphasized: true),
        _cellA4('', fontSize: fontSize, style: style),
        _cellA4('', fontSize: fontSize, style: style),
        _cellA4(
          PdfSharedFormat.money(statement.openingBalance),
          fontSize: fontSize,
          style: style,
          emphasized: true,
          center: true,
        ),
      ],
    );
  }

  static pw.TableRow _entryRowA4(
    SupplierStatementEntry entry,
    double fontSize,
    PrintStyleSettings style,
  ) {
    final String description = entry.hasDescription
        ? entry.description!
        : _typeLabel(entry.type);

    return pw.TableRow(
      children: <pw.Widget>[
        _cellA4(
          PdfSharedFormat.date(entry.date),
          fontSize: fontSize,
          style: style,
          center: true,
        ),
        _cellA4(description, fontSize: fontSize, style: style),
        _cellA4(
          entry.isDebit ? PdfSharedFormat.money(entry.debit) : '—',
          fontSize: fontSize,
          style: style,
          center: true,
        ),
        _cellA4(
          entry.isCredit ? PdfSharedFormat.money(entry.credit) : '—',
          fontSize: fontSize,
          style: style,
          center: true,
        ),
        _cellA4(
          PdfSharedFormat.money(entry.balanceAfter ?? 0),
          fontSize: fontSize,
          style: style,
          emphasized: true,
          center: true,
        ),
      ],
    );
  }

  static pw.Widget _cellA4(
    String text, {
    required double fontSize,
    required PrintStyleSettings style,
    bool emphasized = false,
    bool center = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: AppSpacing.s4, vertical: AppSpacing.s3),
      child: pw.Text(
        PdfSharedFormat.norm(text),
        style: pw.TextStyle(
          fontSize: fontSize,
          fontWeight:
              PdfSharedStyle.weight(style, emphasized: emphasized),
        ),
        textAlign: center ? pw.TextAlign.center : pw.TextAlign.right,
      ),
    );
  }

  static pw.Widget _buildSummaryBlockA4(
    SupplierStatement statement,
    PrintStyleSettings style,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(AppSpacing.s10),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          _summaryRowA4('عدد الحركات', statement.entryCount.toString(), style),
          _summaryRowA4('إجمالي المدين',
              PdfSharedFormat.money(statement.totalDebit), style),
          // الجانب الدائن مش دفعات بس: بيتضمن مرتجعات الشراء كمان، فالتسمية
          // بقت زي الشاشة (مدين/دائن) بدل «دفعات» اللي كانت بتسمّي المرتجع
          // دفعة للمورد.
          _summaryRowA4('إجمالي الدائن',
              PdfSharedFormat.money(statement.totalCredit), style),
          pw.Divider(height: 8, thickness: 0.4),
          _summaryRowA4(
            'الرصيد النهائي',
            PdfSharedFormat.money(statement.closingBalance.toDouble()),
            style,
            emphasized: true,
          ),
        ],
      ),
    );
  }

  static pw.Widget _summaryRowA4(
    String label,
    String value,
    PrintStyleSettings style, {
    bool emphasized = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: <pw.Widget>[
          pw.Text(
            PdfSharedFormat.norm(label),
            style: pw.TextStyle(
              fontSize: PdfSharedStyle.size(style, emphasized ? 11 : 9),
              fontWeight:
                  PdfSharedStyle.weight(style, emphasized: emphasized),
            ),
          ),
          pw.Text(
            PdfSharedFormat.norm(value),
            style: pw.TextStyle(
              fontSize: PdfSharedStyle.size(style, emphasized ? 11 : 9),
              fontWeight:
                  PdfSharedStyle.weight(style, emphasized: emphasized),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Thermal Content (Summary)
  // ---------------------------------------------------------------------------

  static pw.Widget _buildThermalContent({
    required SupplierStatement statement,
    required PrintStyleSettings style,
    Uint8List? logoBytes,
    String? companyName,
    String? branchName,
    String? companyAddress,
    String? companyPhone,
    String? taxNumber,
    String? commercialRegister,
    required pw.Context context,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: <pw.Widget>[
        PdfSharedHeader.build(
          title: 'كشف حساب مورد',
          subtitle: statement.supplier.name,
          companyName: companyName,
          branchName: branchName,
          address: companyAddress,
          phone: companyPhone,
          taxNumber: taxNumber,
          commercialRegister: commercialRegister,
          style: style,
          logoBytes: logoBytes,
          logoWidth: 80,
          titleFontSize: 12,
        ),
        pw.Divider(thickness: 0.5),
        _thermRow('الفترة',
            PdfSharedFormat.period(statement.fromDate, statement.toDate),
            style),
        _thermRow('التاريخ', PdfSharedFormat.date(statement.generatedAt),
            style),
        pw.Divider(thickness: 0.5),
        _thermRow('رصيد افتتاحي',
            PdfSharedFormat.money(statement.openingBalance), style),
        _thermRow('إجمالي المدين',
            PdfSharedFormat.money(statement.totalDebit), style),
        _thermRow('إجمالي الدائن',
            PdfSharedFormat.money(statement.totalCredit), style),
        _thermRow('عدد الحركات', statement.entryCount.toString(), style),
        pw.Divider(thickness: 0.5),
        pw.SizedBox(height: AppSpacing.s4),
        _thermalEntriesTable(statement, style),
        pw.SizedBox(height: AppSpacing.s4),
        pw.Divider(thickness: 0.5),
        pw.SizedBox(height: AppSpacing.s8),
        pw.Container(
          padding: const pw.EdgeInsets.all(AppSpacing.s6),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.black, width: 1),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: <pw.Widget>[
              pw.Text('الرصيد الختامي',
                  style: pw.TextStyle(
                    fontSize: AppFontSize.f12,
                    fontWeight:
                        PdfSharedStyle.weight(style, emphasized: true),
                  )),
              pw.Text(PdfSharedFormat.money(statement.closingBalance.toDouble()),
                  style: pw.TextStyle(
                    fontSize: AppFontSize.f12,
                    fontWeight:
                        PdfSharedStyle.weight(style, emphasized: true),
                  )),
            ],
          ),
        ),
        pw.SizedBox(height: AppSpacing.s8),
        PdfSharedFooter.build(context, style, showPageNumber: false),
      ],
    );
  }

  /// جدول الحركات على الورق الحراري — ٣ أعمدة بس.
  ///
  /// ٦ أعمدة (تاريخ/نوع/مرجع/مدين/دائن/رصيد) مستحيلة على 80 مم: التاريخ
  /// والمرجع بيتكسروا سطرين والمبالغ بتتداخل. فالأعمدة: التاريخ، والحركة
  /// (النوع وتحته المرجع)، والمبلغ بإشارة — مدين بالموجب ودائن بالسالب،
  /// زي كشف العميل. الإجماليات لسه فوق في الملخص، فمفيش معلومة ضايعة.
  static pw.Widget _thermalEntriesTable(
    SupplierStatement statement,
    PrintStyleSettings style,
  ) {
    final double base = 6.5;
    // `left` بيحرّك المحاذاة بس. `ltr` للاتجاه — ولازم يبقى للأرقام لوحدها:
    // نص عربي جوّه paragraph اتجاهه LTR بيتقطع حروف منفصلة، وده اللي كان
    // بيطلع «المبلغ» و«الحركة» فوق بعض في هيدر الجدول.
    pw.Widget cell(
      String text, {
      bool bold = false,
      bool left = false,
      bool ltr = false,
      bool endBorder = false,
    }) =>
        pw.Container(
          decoration: endBorder
              ? const pw.BoxDecoration(
                  border: pw.Border(
                    right: pw.BorderSide(color: PdfColors.grey500, width: 0.4),
                  ),
                )
              : null,
          padding: const pw.EdgeInsets.symmetric(vertical: AppSpacing.s2, horizontal: AppSpacing.s3),
          child: pw.Text(
            PdfSharedFormat.norm(text),
            textAlign: left ? pw.TextAlign.left : pw.TextAlign.right,
            textDirection: ltr ? pw.TextDirection.ltr : null,
            style: pw.TextStyle(
              fontSize: base,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        );

    return pw.Table(
      columnWidths: const <int, pw.TableColumnWidth>{
        0: pw.FlexColumnWidth(1.4),
        1: pw.FlexColumnWidth(3.6),
        2: pw.FlexColumnWidth(2.4),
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
            cell('التاريخ', bold: true, endBorder: true),
            cell('الحركة', bold: true, endBorder: true),
            cell('المبلغ', bold: true, left: true),
          ],
        ),
        for (final SupplierStatementEntry entry in statement.entries)
          pw.TableRow(
            children: <pw.Widget>[
              cell(_thermalDate(entry.date)),
              pw.Padding(
                padding:
                    const pw.EdgeInsets.symmetric(vertical: AppSpacing.s2, horizontal: AppSpacing.s2),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  mainAxisSize: pw.MainAxisSize.min,
                  children: <pw.Widget>[
                    pw.Text(
                      PdfSharedFormat.norm(_thermalTypeLabel(entry.type)),
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(fontSize: base),
                    ),
                    if (entry.reference?.trim().isNotEmpty == true)
                      pw.Text(
                        PdfSharedFormat.norm(entry.reference!.trim()),
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                          fontSize: base - 1,
                          color: PdfColors.grey700,
                        ),
                      ),
                  ],
                ),
              ),
              cell(_thermalSignedAmount(entry),
                  bold: true, left: true, ltr: true),
            ],
          ),
      ],
    );
  }

  /// dd/MM — السنة في هيدر الكشف، والسنة كاملة في عمود ضيق بتتكسر سطرين.
  ///
  /// `toLocal()` مش تفصيلة: تواريخ الحركات بتيجي من القاعدة بـUTC، وبدونها
  /// كانت بتتطبع بيوم ورا الشاشة (21/11 على الشاشة و20/11 على الورق).
  static String _thermalDate(DateTime at) {
    final DateTime local = at.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}';
  }

  static String _thermalSignedAmount(SupplierStatementEntry entry) {
    if (entry.debit > 0) {
      return '+${PdfSharedFormat.money(entry.debit)}';
    }
    if (entry.credit > 0) {
      return '-${PdfSharedFormat.money(entry.credit)}';
    }
    return '';
  }

  static String _thermalTypeLabel(String type) {
    switch (type) {
      case SupplierStatementEntryType.purchase:
        return 'مشتريات';
      case SupplierStatementEntryType.purchaseReturn:
        return 'مرتجع';
      case SupplierStatementEntryType.payment:
        return 'دفعة';
      default:
        return 'حركة';
    }
  }

  static pw.Widget _thermRow(
      String label, String value, PrintStyleSettings style) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: AppSpacing.s2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: <pw.Widget>[
          pw.Text(PdfSharedFormat.norm(label),
              style:
                  pw.TextStyle(fontSize: PdfSharedStyle.size(style, 9))),
          pw.Text(PdfSharedFormat.norm(value),
              // من غير فرض LTR: الفاتورة المطبوعة (اللي محمد وافق عليها)
              // بتطلع «م.ج 19,060.00»، والكشف لازم يطابقها بالحرف.
              style: pw.TextStyle(
                fontSize: PdfSharedStyle.size(style, 9),
                fontWeight:
                    PdfSharedStyle.weight(style, emphasized: true),
              )),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  static String _typeLabel(String type) {
    switch (type) {
      case SupplierStatementEntryType.purchase:
        return 'فاتورة مشتريات';
      case SupplierStatementEntryType.purchaseReturn:
        return 'مرتجع شراء';
      case SupplierStatementEntryType.payment:
        return 'دفعة للمورد';
      default:
        return 'حركة';
    }
  }
}
