// lib/features/sales/data/services/pdf_statement_builder.dart

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../../core/printing/pdf_shared_components.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../domain/entities/customer_statement.dart';
import '../../../../app/theme/app_colors.dart';

/// Builds a PDF document from a [CustomerStatement].
///
/// Two layouts, both oldest-first:
/// * [ReceiptPaperSize.a4] — full statement: company header, customer block,
///   opening row, movements, closing row, the three totals, signature and
///   stamp areas, page number and print date.
/// * [ReceiptPaperSize.mm80] / [ReceiptPaperSize.mm58] — compact thermal
///   receipt: no running-balance column, signed amounts, closing balance in
///   bold.
///
/// A credit balance (the shop owes the customer) is never printed as a
/// negative number: it renders as `له 200.00`.
abstract final class PdfStatementBuilder {
  // ---- palette (matches the on-screen statement) ---------------------------
  static final PdfColor _debitColor = PdfColor.fromInt(0xFFC0392B);
  static final PdfColor _creditColor = PdfColor.fromInt(0xFF1E8E63);
  static final PdfColor _muted = PdfColor.fromInt(0xFF5B6B68);
  static final PdfColor _lineColor = PdfColor.fromInt(0xFFCFDBD7);
  static final PdfColor _headBg = PdfColor.fromInt(0xFFEEF4F2);
  static final PdfColor _openBg = PdfColor.fromInt(0xFFF4F8F7);
  static final PdfColor _softBg = PdfColor.fromInt(0xFFFAFCFB);

  static Future<Uint8List> build({
    required CustomerStatement statement,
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
      title: 'كشف حساب - ${statement.customer.name}',
      author: 'Hesabi',
      creator: 'Hesabi',
    );

    if (size != ReceiptPaperSize.a4) {
      final double widthMm =
          size == ReceiptPaperSize.mm58 ? 58.0 : 80.0;
      // The thermal roll has no fixed length: size the page to the content so
      // a long statement never clips, and let MultiPage add a page if the
      // estimate runs short.
      final double heightMm =
          (105 + statement.entries.length * 13.0).clamp(150.0, 900.0).toDouble();
      document.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat(
            widthMm * PdfPageFormat.mm,
            heightMm * PdfPageFormat.mm,
            marginAll: 0,
          ),
          margin: const pw.EdgeInsets.fromLTRB(AppSpacing.s6, AppSpacing.s8, AppSpacing.s6, AppSpacing.s10),
          textDirection: pw.TextDirection.rtl,
          build: (pw.Context ctx) => _buildThermalContent(
            statement: statement,
            style: style,
            logoBytes: logoBytes,
            companyName: companyName,
            branchName: branchName,
            companyPhone: companyPhone,
          ),
        ),
      );
    } else {
      document.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(AppSpacing.s24, AppSpacing.s24, AppSpacing.s24, AppSpacing.s28),
          textDirection: pw.TextDirection.rtl,
          header: (pw.Context context) => PdfSharedHeader.build(
            title: 'كشف حساب عميل',
            subtitle: statement.customer.name,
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
              _a4Footer(context, style, statement),
          build: (pw.Context context) =>
              _buildA4Content(statement, style),
        ),
      );
    }

    return document.save();
  }

  // ===========================================================================
  // A4
  // ===========================================================================

  static List<pw.Widget> _buildA4Content(
    CustomerStatement statement,
    PrintStyleSettings style,
  ) {
    return <pw.Widget>[
      pw.SizedBox(height: AppSpacing.s10),
      _customerBlockA4(statement, style),
      pw.SizedBox(height: AppSpacing.s10),
      _tableA4(statement, style),
      pw.SizedBox(height: AppSpacing.s12),
      _totalsA4(statement, style),
      pw.SizedBox(height: 22),
      _signatureBlockA4(style),
    ];
  }

  static pw.Widget _customerBlockA4(
    CustomerStatement statement,
    PrintStyleSettings style,
  ) {
    final double labelSize = PdfSharedStyle.size(style, 8);
    final double valueSize = PdfSharedStyle.size(style, 9.5);
    final double closing = statement.closingBalance.toDouble();

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: AppSpacing.s10, vertical: 7),
      decoration: pw.BoxDecoration(
        color: _softBg,
        border: pw.Border.all(color: _lineColor, width: 0.6),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: <pw.Widget>[
              _kvA4('العميل', statement.customer.name, labelSize, valueSize,
                  flex: 3),
              _kvA4('الهاتف',
                  statement.customer.hasPhone ? statement.customer.phone! : '—',
                  labelSize, valueSize, flex: 2),
              _kvA4('رقم الحساب',
                  statement.customer.hasCode ? statement.customer.code! : '—',
                  labelSize, valueSize, flex: 2),
              _kvA4(
                'الرصيد الختامي',
                _money(closing),
                labelSize,
                valueSize + 2,
                flex: 2,
                color: _balanceColor(closing),
                bold: true,
                end: true,
              ),
            ],
          ),
          pw.SizedBox(height: AppSpacing.s6),
          pw.Row(
            children: <pw.Widget>[
              _kvA4('الفترة', _period(statement), labelSize, valueSize,
                  flex: 3),
              _kvA4('تاريخ الطباعة', _stamp(statement.generatedAt), labelSize,
                  valueSize,
                  flex: 2),
              _kvA4('عدد الحركات', statement.entryCount.toString(), labelSize,
                  valueSize,
                  flex: 2),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _kvA4(
    String label,
    String value,
    double labelSize,
    double valueSize, {
    int flex = 1,
    PdfColor? color,
    bool bold = false,
    bool end = false,
  }) {
    return pw.Expanded(
      flex: flex,
      child: pw.Column(
        crossAxisAlignment: end
            ? pw.CrossAxisAlignment.end
            : pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          pw.Text(
            PdfSharedFormat.norm(label),
            style: pw.TextStyle(fontSize: labelSize, color: _muted),
          ),
          pw.SizedBox(height: 1),
          pw.Text(
            PdfSharedFormat.norm(value),
            style: pw.TextStyle(
              fontSize: valueSize,
              color: color,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _tableA4(
    CustomerStatement statement,
    PrintStyleSettings style,
  ) {
    final double fontSize = PdfSharedStyle.size(style, 9);

    return pw.Table(
      border: pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _lineColor, width: 0.4),
        bottom: pw.BorderSide(color: _lineColor, width: 0.6),
      ),
      columnWidths: const <int, pw.TableColumnWidth>{
        0: pw.FlexColumnWidth(1.7),
        1: pw.FlexColumnWidth(3.6),
        2: pw.FlexColumnWidth(1.3),
        3: pw.FlexColumnWidth(1.3),
        4: pw.FlexColumnWidth(1.5),
      },
      children: <pw.TableRow>[
        pw.TableRow(
          repeat: true,
          decoration: pw.BoxDecoration(color: _headBg),
          children: <pw.Widget>[
            _headCellA4('التاريخ', fontSize),
            _headCellA4('البيان', fontSize, alignEnd: false),
            _headCellA4('مدين', fontSize),
            _headCellA4('دائن', fontSize),
            _headCellA4('الرصيد', fontSize),
          ],
        ),
        _openingRowA4(statement, fontSize),
        for (final CustomerStatementEntry entry in statement.entries)
          _entryRowA4(entry, fontSize),
        _closingRowA4(statement, fontSize),
      ],
    );
  }

  static pw.Widget _headCellA4(String text, double fontSize,
      {bool alignEnd = true}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
      child: pw.Text(
        PdfSharedFormat.norm(text),
        style: pw.TextStyle(
          fontSize: fontSize - 0.5,
          fontWeight: pw.FontWeight.bold,
          color: const PdfColor.fromInt(0xFF3C4B48),
        ),
        textAlign: alignEnd ? pw.TextAlign.left : pw.TextAlign.right,
      ),
    );
  }

  static pw.TableRow _openingRowA4(
    CustomerStatement statement,
    double fontSize,
  ) {
    final double opening = statement.openingBalance;
    return pw.TableRow(
      decoration: pw.BoxDecoration(color: _openBg),
      children: <pw.Widget>[
        _cellA4('—', fontSize, center: true),
        _cellA4('رصيد افتتاحي', fontSize, bold: true),
        _cellA4('—', fontSize, center: true),
        _cellA4('—', fontSize, center: true),
        _cellA4(_money(opening), fontSize,
            center: true, bold: true, color: _balanceColor(opening)),
      ],
    );
  }

  static pw.TableRow _entryRowA4(
    CustomerStatementEntry entry,
    double fontSize,
  ) {
    final String description = entryLabel(entry);
    final double balance = entry.balanceAfter ?? 0;

    return pw.TableRow(
      children: <pw.Widget>[
        _cellA4(_dateTime(entry.date), fontSize, center: true),
        _cellA4(description, fontSize),
        _cellA4(entry.isDebit ? _money(entry.debit) : '—', fontSize,
            center: true, color: entry.isDebit ? _debitColor : null),
        _cellA4(entry.isCredit ? _money(entry.credit) : '—', fontSize,
            center: true, color: entry.isCredit ? _creditColor : null),
        _cellA4(_balanceText(balance), fontSize,
            center: true, bold: true, color: _balanceColor(balance)),
      ],
    );
  }

  static pw.TableRow _closingRowA4(
    CustomerStatement statement,
    double fontSize,
  ) {
    final double closing = statement.closingBalance.toDouble();
    return pw.TableRow(
      decoration: pw.BoxDecoration(
        color: _headBg,
        border: pw.Border(
          top: pw.BorderSide(color: _lineColor, width: 0.6),
          bottom: pw.BorderSide(color: _creditColor, width: 1.2),
        ),
      ),
      children: <pw.Widget>[
        _cellA4('—', fontSize, center: true),
        _cellA4('رصيد ختامي', fontSize, bold: true),
        _cellA4('—', fontSize, center: true),
        _cellA4('—', fontSize, center: true),
        _cellA4(_balanceText(closing), fontSize,
            center: true, bold: true, color: _balanceColor(closing)),
      ],
    );
  }

  static pw.Widget _cellA4(
    String text,
    double fontSize, {
    bool center = false,
    bool bold = false,
    PdfColor? color,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: AppSpacing.s4),
      child: pw.Text(
        PdfSharedFormat.norm(text),
        style: pw.TextStyle(
          fontSize: fontSize,
          color: color,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
        textAlign: center ? pw.TextAlign.left : pw.TextAlign.right,
      ),
    );
  }

  static pw.Widget _totalsA4(
    CustomerStatement statement,
    PrintStyleSettings style,
  ) {
    final double closing = statement.closingBalance.toDouble();
    return pw.Row(
      children: <pw.Widget>[
        _totalBoxA4('إجمالي مدين', _money(statement.totalDebit), style,
            color: _debitColor),
        pw.SizedBox(width: AppSpacing.s8),
        _totalBoxA4('إجمالي دائن', _money(statement.totalCredit), style,
            color: _creditColor),
        pw.SizedBox(width: AppSpacing.s8),
        _totalBoxA4('الرصيد الختامي', _balanceText(closing), style,
            color: _balanceColor(closing)),
      ],
    );
  }

  static pw.Widget _totalBoxA4(
    String label,
    String value,
    PrintStyleSettings style, {
    required PdfColor color,
  }) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: AppSpacing.s6),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _lineColor, width: 0.6),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: <pw.Widget>[
            pw.Text(
              PdfSharedFormat.norm(label),
              style: pw.TextStyle(
                fontSize: PdfSharedStyle.size(style, 8),
                color: _muted,
              ),
            ),
            pw.SizedBox(height: AppSpacing.s2),
            pw.Text(
              PdfSharedFormat.norm(value),
              style: pw.TextStyle(
                fontSize: PdfSharedStyle.size(style, 11),
                fontWeight: pw.FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _signatureBlockA4(PrintStyleSettings style) {
    final double size = PdfSharedStyle.size(style, 8.5);
    pw.Widget column(String label) => pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: <pw.Widget>[
              pw.Container(
                height: 22 * PdfPageFormat.mm,
              ),
              pw.Container(
                padding: const pw.EdgeInsets.only(top: 5),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    top: pw.BorderSide(color: PdfColors.grey500, width: 0.6),
                  ),
                ),
                child: pw.Text(
                  PdfSharedFormat.norm(label),
                  style: pw.TextStyle(fontSize: size, color: _muted),
                ),
              ),
            ],
          ),
        );

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: <pw.Widget>[
        column('توقيع المحاسب'),
        pw.SizedBox(width: AppSpacing.s18),
        pw.Expanded(
          child: pw.Column(
            children: <pw.Widget>[
              pw.Container(
                width: 24 * PdfPageFormat.mm,
                height: 24 * PdfPageFormat.mm,
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(
                  shape: pw.BoxShape.circle,
                  border: pw.Border.all(color: _lineColor, width: 0.8),
                ),
                child: pw.Text(
                  PdfSharedFormat.norm('ختم الشركة'),
                  style: pw.TextStyle(fontSize: size - 1, color: _lineColor),
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(width: AppSpacing.s18),
        column('توقيع العميل'),
      ],
    );
  }

  static pw.Widget _a4Footer(
    pw.Context context,
    PrintStyleSettings style,
    CustomerStatement statement,
  ) {
    final double size = PdfSharedStyle.size(style, 8).clamp(6.0, 10.0);
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: AppSpacing.s10),
      padding: const pw.EdgeInsets.only(top: 5),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: PdfColors.grey400, width: 0.4),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: <pw.Widget>[
          pw.Text(
            PdfSharedFormat.norm('تاريخ الطباعة ${_stamp(statement.generatedAt)}'),
            style: pw.TextStyle(fontSize: size, color: _muted),
          ),
          pw.Text(
            PdfSharedFormat.norm(
              'صفحة ${context.pageNumber} من ${context.pagesCount}',
            ),
            style: pw.TextStyle(fontSize: size, color: _muted),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // Thermal (80mm / 58mm)
  // ===========================================================================

  static List<pw.Widget> _buildThermalContent({
    required CustomerStatement statement,
    required PrintStyleSettings style,
    Uint8List? logoBytes,
    String? companyName,
    String? branchName,
    String? companyPhone,
  }) {
    final double base = PdfSharedStyle.size(style, 8).clamp(6.5, 9.5);
    final bool multiDay = _spansDays(statement);

    return <pw.Widget>[
      pw.Center(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: <pw.Widget>[
            if (logoBytes != null && logoBytes.isNotEmpty) ...<pw.Widget>[
              pw.Image(pw.MemoryImage(logoBytes), width: 60),
              pw.SizedBox(height: AppSpacing.s4),
            ],
            if (companyName != null && companyName.trim().isNotEmpty)
              pw.Text(
                PdfSharedFormat.norm(companyName.trim()),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: base + 4,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ..._companySubtitleRow(
              branchName: branchName,
              companyPhone: companyPhone,
              base: base,
            ),
            pw.SizedBox(height: AppSpacing.s4),
            pw.Text(
              PdfSharedFormat.norm('كشف حساب عميل'),
              style: pw.TextStyle(
                fontSize: base + 2,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
      _dashedRule(),
      _thermRow('العميل', statement.customer.name, base),
      if (statement.customer.hasPhone)
        _thermRow('الهاتف', statement.customer.phone!, base, ltrValue: true),
      _thermRow('الفترة', _period(statement), base),
      _dashedRule(),
      _thermalTable(statement, base, multiDay),
      _dashedRule(),
      _thermRow('رصيد افتتاحي', _balanceText(statement.openingBalance), base),
      _thermRow('إجمالي مدين', _money(statement.totalDebit), base),
      _thermRow('إجمالي دائن', _money(statement.totalCredit), base),
      pw.SizedBox(height: AppSpacing.s6),
      _thermalClosingBox(statement, base),
      pw.SizedBox(height: AppSpacing.s8),
      pw.Text(
        PdfSharedFormat.norm('شكراً لتعاملكم معنا'),
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(fontSize: base - 0.5, color: _muted),
      ),
      pw.SizedBox(height: AppSpacing.s2),
      pw.Text(
        PdfSharedFormat.norm('طُبع في ${_stamp(statement.generatedAt)}'),
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(fontSize: base - 1, color: _muted),
      ),
    ];
  }

  static pw.Widget _thermalTable(
    CustomerStatement statement,
    double base,
    bool multiDay,
  ) {
    return pw.Table(
      columnWidths: const <int, pw.TableColumnWidth>{
        0: pw.FlexColumnWidth(1.9),
        1: pw.FlexColumnWidth(3.7),
        2: pw.FlexColumnWidth(2.0),
      },
      children: <pw.TableRow>[
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.black, width: 0.7),
            ),
          ),
          children: <pw.Widget>[
            _thermCell('الوقت', base - 0.5, bold: true, alignLeft: false),
            _thermCell('الحركة', base - 0.5, bold: true),
            _thermCell('مبلغ', base - 0.5, bold: true, alignLeft: true),
          ],
        ),
        for (final CustomerStatementEntry entry in statement.entries)
          pw.TableRow(
            children: <pw.Widget>[
              _thermCell(
                multiDay ? _dateTimeReceipt(entry.date) : _hhmm(entry.date),
                base - 0.5,
                alignLeft: false,
                ltr: true,
              ),
              _thermMovementCell(entry, base - 0.5),
              _thermCell(
                _signed(entry),
                base - 0.5,
                bold: true,
                alignLeft: true,
                ltr: true,
              ),
            ],
          ),
      ],
    );
  }

  /// خلية «الحركة» على الورق الحراري: الوصف في سطر، والمرجع في سطر تحته
  /// بخط أصغر. قبل كده كانوا ملزوقين في سطر واحد («فاتورة بيعINV-2026-0003»)
  /// لأن عمود 80 مم مابيشيلش الاتنين جنب بعض.
  static pw.Widget _thermMovementCell(
    CustomerStatementEntry entry,
    double fontSize,
  ) {
    final String description = entry.hasDescription
        ? entry.description!.trim()
        : _typeLabel(entry.type);
    final String? reference = entry.reference?.trim();
    final bool showReference = reference != null &&
        reference.isNotEmpty &&
        !description.contains(reference);

    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2.5, horizontal: AppSpacing.s3),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        mainAxisSize: pw.MainAxisSize.min,
        children: <pw.Widget>[
          pw.Text(
            PdfSharedFormat.norm(description),
            textAlign: pw.TextAlign.right,
            style: pw.TextStyle(fontSize: fontSize),
          ),
          // المرجع ممكن يبقى «INV-2026-0006 · نقدي»: سطر أطول من عمود
          // البيان على 80 مم، وكان بيتقص عند حد الخلية («نقدي» تطلع «نق»).
          // بنقسّمه على «·» لسطرين، وكل جزء بيدخل لوحده.
          if (showReference)
            for (final String part in _referenceParts(reference))
              pw.Text(
                PdfSharedFormat.norm(part),
                textAlign: pw.TextAlign.right,
                style: pw.TextStyle(
                  fontSize: fontSize - 1,
                  color: _muted,
                ),
              ),
        ],
      ),
    );
  }

  /// أجزاء المرجع: «INV-2026-0006 · نقدي» → سطرين.
  static List<String> _referenceParts(String reference) {
    final List<String> parts = reference
        .split('·')
        .map((String part) => part.trim())
        .where((String part) => part.isNotEmpty)
        .toList(growable: false);
    return parts.isEmpty ? <String>[reference] : parts;
  }

  static pw.Widget _thermCell(
    String text,
    double fontSize, {
    bool bold = false,
    bool alignLeft = false,
    bool ltr = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2.5, horizontal: AppSpacing.s3),
      child: pw.Text(
        PdfSharedFormat.norm(text),
        textAlign: alignLeft ? pw.TextAlign.left : pw.TextAlign.right,
        // Signed amounts are a single left-to-right run: without this the
        // sign jumps to the far side of the cell in the RTL paragraph.
        textDirection: ltr ? pw.TextDirection.ltr : null,
        style: pw.TextStyle(
          fontSize: fontSize,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  static pw.Widget _thermalClosingBox(
    CustomerStatement statement,
    double base,
  ) {
    final double closing = statement.closingBalance.toDouble();
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: AppSpacing.s6, vertical: AppSpacing.s6),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: PdfColors.black, width: 0.8),
          bottom: pw.BorderSide(color: PdfColors.black, width: 1.6),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: <pw.Widget>[
          pw.Text(
            PdfSharedFormat.norm('الرصيد الختامي'),
            style: pw.TextStyle(
              fontSize: base + 2,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.Text(
            PdfSharedFormat.norm(
              '${_balanceText(closing)} ${PdfSharedFormat.defaultCurrency}',
            ),
            style: pw.TextStyle(
              fontSize: base + 2,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  /// سطر «الفرع · الهاتف» تحت اسم الشركة على ورق ٨٠ مم.
  ///
  /// الرقم بيدخل `pw.Text` لوحده وباتجاه LTR: جوه سطر عربي محرك الـbidi
  /// بيفصل «0100 000 0000» عند المسافات ويعيد ترتيب الأجزاء، فالرقم بيطلع
  /// معكوس («0000 000 0100») والتاجر بياخده غلط. علامات العزل (U+2066)
  /// مش حل هنا — خط الـPDF مالوش glyph ليهم فبيطلعوا مربعات.
  static List<pw.Widget> _companySubtitleRow({
    required double base,
    String? branchName,
    String? companyPhone,
  }) {
    final List<pw.Widget> parts = _companySubtitle(
      branchName: branchName,
      companyPhone: companyPhone,
      base: base,
    );
    if (parts.isEmpty) return const <pw.Widget>[];
    return <pw.Widget>[
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        mainAxisSize: pw.MainAxisSize.min,
        children: parts,
      ),
    ];
  }

  static List<pw.Widget> _companySubtitle({
    required double base,
    String? branchName,
    String? companyPhone,
  }) {
    final String branch = (branchName ?? '').trim();
    final String phone = (companyPhone ?? '').trim();
    if (branch.isEmpty && phone.isEmpty) return const <pw.Widget>[];
    final pw.TextStyle style =
        pw.TextStyle(fontSize: base - 0.5, color: _muted);
    return <pw.Widget>[
      if (branch.isNotEmpty)
        pw.Text(PdfSharedFormat.norm(branch), style: style),
      if (branch.isNotEmpty && phone.isNotEmpty)
        pw.Text(' · ', style: style),
      if (phone.isNotEmpty)
        pw.Text(
          PdfSharedFormat.norm(phone),
          textDirection: pw.TextDirection.ltr,
          style: style,
        ),
    ];
  }

  /// صف «التسمية ← القيمة». [ltrValue] للأرقام اللي بتحتوي مسافات (تليفون):
  /// من غير LTR الأجزاء بتترتب بالعكس جوه السطر العربي.
  static pw.Widget _thermRow(
    String label,
    String value,
    double base, {
    bool ltrValue = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          pw.Text(
            PdfSharedFormat.norm(label),
            style: pw.TextStyle(fontSize: base - 0.5, color: _muted),
          ),
          pw.SizedBox(width: AppSpacing.s6),
          pw.Expanded(
            child: pw.Text(
              PdfSharedFormat.norm(value),
              textAlign: pw.TextAlign.left,
              textDirection:
                  ltrValue ? pw.TextDirection.ltr : null,
              style: pw.TextStyle(
                fontSize: base - 0.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _dashedRule() {
    return pw.Container(
      margin: const pw.EdgeInsets.symmetric(vertical: AppSpacing.s4),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: PdfColors.grey600, width: 0.5),
        ),
      ),
    );
  }

  // ===========================================================================
  // Formatting helpers
  // ===========================================================================

  static String _money(double value) =>
      PdfSharedFormat.money(value, showCurrency: false);

  /// A credit balance renders as `له 200.00`, never as a negative number.
  static String _balanceText(double value) =>
      value < -0.004 ? 'له ${_money(value.abs())}' : _money(value);

  static PdfColor _balanceColor(double value) {
    if (value < -0.004) {
      return _creditColor;
    }
    if (value > 0.004) {
      return _debitColor;
    }
    return _muted;
  }

  static String _signed(CustomerStatementEntry entry) {
    if (entry.isCredit) {
      return '-${_money(entry.credit)}';
    }
    if (entry.isDebit) {
      return '+${_money(entry.debit)}';
    }
    return _money(0);
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String _ddmmyyyy(DateTime value) {
    final DateTime local = value.toLocal();
    return '${_two(local.day)}/${_two(local.month)}/${local.year}';
  }

  static String _hhmm(DateTime value) {
    final DateTime local = value.toLocal();
    return '${_two(local.hour)}:${_two(local.minute)}';
  }

  /// `07/12 16:43` — one left-to-right run, so the receipt's narrow time
  /// column never reorders the date around the clock.
  static String _dateTimeReceipt(DateTime value) {
    final DateTime local = value.toLocal();
    return '${_two(local.day)}/${_two(local.month)} ${_hhmm(local)}';
  }

  static String _dateTime(DateTime value) {
    final DateTime local = value.toLocal();
    return '${_two(local.day)}/${_two(local.month)} · ${_hhmm(local)}';
  }

  static String _stamp(DateTime value) =>
      '${_ddmmyyyy(value)} · ${_hhmm(value)}';

  static String _period(CustomerStatement statement) {
    final DateTime? from = statement.fromDate;
    final DateTime? to = statement.toDate;
    if (from == null && to == null) {
      return 'من البداية حتى الآن';
    }
    if (from != null && to != null) {
      return '${_ddmmyyyy(from)} — ${_ddmmyyyy(to)}';
    }
    if (from != null) {
      return 'من ${_ddmmyyyy(from)}';
    }
    return 'حتى ${_ddmmyyyy(to!)}';
  }

  static bool _spansDays(CustomerStatement statement) {
    final DateTime? from = statement.fromDate;
    final DateTime? to = statement.toDate;
    if (from != null && to != null) {
      return from.toLocal().day != to.toLocal().day ||
          from.toLocal().month != to.toLocal().month ||
          from.toLocal().year != to.toLocal().year;
    }
    return false;
  }

  /// The movement column of a printed row: the entry's own description, with
  /// its reference appended when the description does not already carry it.
  ///
  /// A payment row carries the invoice number in its own description
  /// («دفعة — سداد فاتورة INV-2026-0007 · نقدي»), but a sale row only said
  /// «فاتورة بيع»: the invoice number sat in `reference`, which neither layout
  /// printed. Both layouts now show «فاتورة بيع INV-2026-0007».
  static String entryLabel(CustomerStatementEntry entry) {
    final String base = entry.hasDescription
        ? entry.description!.trim()
        : _typeLabel(entry.type);
    final String? reference = entry.reference?.trim();
    if (reference == null || reference.isEmpty || base.contains(reference)) {
      return base;
    }
    return '$base $reference';
  }

  static String _typeLabel(String type) {
    switch (type) {
      case StatementEntryType.sale:
        return 'فاتورة بيع';
      case StatementEntryType.saleReversal:
        return 'مرتجع مبيعات';
      case StatementEntryType.payment:
        return 'دفعة';
      case StatementEntryType.adjustment:
        return 'تسوية رصيد';
      default:
        return 'حركة';
    }
  }
}
