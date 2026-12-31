// lib/features/pos/data/services/pdf_receipt_builder.dart

import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:pdf/pdf.dart';
import 'package:flutter/widgets.dart' show TextDirection;
import 'package:pdf/widgets.dart' as pw;

import '../../../../core/printing/pdf_shared_components.dart';
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../domain/entities/receipt.dart';
import '../../domain/services/receipt_balance_lines.dart';
import '../../domain/services/receipt_number_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../app/theme/app_colors.dart';

enum ReceiptPaperSize {
  mm58,
  mm80,
  a4;

  /// عرض ورق الرول بالمليمتر، و`null` للورق الكامل (A4).
  ///
  /// المتصفح بيطبع مستند الـPDF بمقاس صفحته، فالرقم ده هو اللي بيخلي
  /// الإيصال يطلع ٨٠ مم مش A4.
  double? get rollWidthMm => switch (this) {
        ReceiptPaperSize.mm58 => 58,
        ReceiptPaperSize.mm80 => 80,
        ReceiptPaperSize.a4 => null,
      };
}

abstract final class PdfReceiptBuilder {
  /// ارتفاع ورق الرول: بيتبع المحتوى مش صفحة ثابتة.
  ///
  /// كان `200mm + 20mm لكل سطر` — أي 623pt لفاتورة صنف واحد، والطباعة
  /// بتخلص عند 40% من الورق. دلوقتي: هوامش ثابتة (هيدر + ملخص + فوتر + QR)
  /// + عدد السطور × ارتفاع السطر الحقيقي، بحد أدنى معقول.
  /// ارتفاع الرول = المحتوى الفعلي، مش رقم ثابت لكل صنف.
  ///
  /// الأرقام هنا **مقيسة** من رندرات حقيقية بـ100dpi: ولّدت إيصالات
  /// (1، 2، 5، 10 أصناف + خصم + ضريبة + دفعتين + 3 دفعات + رصيد سابق)
  /// وقست آخر سطر حبر في كل واحد. النتيجة:
  ///   * سطر صنف / خصم / ضريبة = 12.7mm
  ///   * سطر إضافي في صندوق الإجماليات = 8.75mm
  ///   * بلوك الرصيد السابق (رصيد + فاصل + المستحق) = 26.5mm
  ///   * أساس 58مم أطول من 80مم بـ14.9mm (هيدر بيلف على سطور أكتر)
  ///
  /// الفورمولا القديمة كانت `200mm + 20mm لكل صنف` وبعدها `168mm +
  /// 4.6mm لكل سطر` — الاتنين كانوا بيقصّوا الـQR والفوتر لما الفاتورة
  /// فيها خصم أو دفعات أو أكتر من صنفين.
  static Future<Uint8List> build({
    required Receipt receipt,
    required ReceiptPaperSize size,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
  }) async {
    final pw.ThemeData theme = await PdfSharedFonts.loadTheme();

    final double width;
    final double padding;
    switch (size) {
      case ReceiptPaperSize.mm58:
        width = 58 * PdfPageFormat.mm;
        padding = 4;
      case ReceiptPaperSize.mm80:
        width = 80 * PdfPageFormat.mm;
        padding = 6;
      case ReceiptPaperSize.a4:
        width = PdfPageFormat.a4.width;
        padding = 28;
    }

    // Blank paper under the footer so the sheet can be cut or filed without
    // clipping the last line: 2.5cm on A4, a little on the roll formats.
    final double bottomMargin = switch (size) {
      ReceiptPaperSize.a4 => padding + 71,
      _ => padding + 20,
    };

    final pw.Document document = pw.Document(
      theme: theme,
      title: receipt.invoiceNumber ?? receipt.saleId,
      author: receipt.companyName,
      creator: 'Hesabi',
    );

    final List<pw.Widget> children = _buildContent(
      receipt: receipt,
      paperSize: size,
      style: style,
      logoBytes: logoBytes,
    );

    // الطول مش تقدير بأرقام مكتوبة بالإيد (كان بيفشل: ورقة فيها ٥ أصناف +
    // خصم + ضريبة + رصيد سابق + دفعة كانت بتطلع أقصر من محتواها، وpdf
    // بيرمي صندوق الإجماليات كله بدل ما يقصّه). بنقيس كل عنصر بنفس
    // الـlayout اللي بيترسم بيه ونجمع الارتفاعات، فالورقة تطلع على قد
    // المحتوى بالظبط.
    final double contentHeight = _measureContentHeight(
      document: document,
      theme: theme,
      children: children,
      width: width - padding * 2,
    );

    final PdfPageFormat pageFormat = size == ReceiptPaperSize.a4
        ? PdfPageFormat.a4
        : PdfPageFormat(
            width,
            contentHeight + padding + bottomMargin,
          );

    document.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: pw.EdgeInsets.fromLTRB(padding, padding, padding, bottomMargin),
        textDirection: L10n.current.direction == TextDirection.rtl
            ? pw.TextDirection.rtl
            : pw.TextDirection.ltr,
        build: (pw.Context context) => pw.Container(
          color: PdfColors.white,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );

    return document.save();
  }

  /// ارتفاع المحتوى الفعلي: كل عنصر بيتقاس بنفس الـlayout اللي بيترسم بيه
  /// على نفس عرض الورقة، والمجموع هو الطول المطلوب. مفيدة للاختبار كمان.
  static double _measureContentHeight({
    required pw.Document document,
    required pw.ThemeData theme,
    required List<pw.Widget> children,
    required double width,
  }) {
    final pw.Context context = pw.Context(document: document.document);
    // الـTheme لازم يبقى حوالين الشجرة وقت القياس، زي ما بيحصل وقت الرسم
    // جوه pw.Page — من غيره RichText بيفشل في Theme.of.
    final pw.Widget root = pw.Theme(
      data: theme,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: children,
      ),
    );
    root.layout(
      context,
      pw.BoxConstraints(minWidth: 0, maxWidth: width),
    );
    return root.box?.size.y ?? 0;
  }

  /// الطول الكلي للورقة لنفس محتوى الإيصال — للاختبار.
  static Future<double> measurePageHeight({
    required Receipt receipt,
    required ReceiptPaperSize size,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
  }) async {
    final pw.ThemeData theme = await PdfSharedFonts.loadTheme();
    final pw.Document document = pw.Document(theme: theme);
    final List<pw.Widget> children = _buildContent(
      receipt: receipt,
      paperSize: size,
      style: style,
      logoBytes: logoBytes,
    );
    final double width = switch (size) {
      ReceiptPaperSize.mm58 => 58 * PdfPageFormat.mm,
      ReceiptPaperSize.mm80 => 80 * PdfPageFormat.mm,
      ReceiptPaperSize.a4 => PdfPageFormat.a4.width,
    };
    final double padding = switch (size) {
      ReceiptPaperSize.mm58 => 4,
      ReceiptPaperSize.mm80 => 6,
      ReceiptPaperSize.a4 => 28,
    };
    return _measureContentHeight(
      document: document,
      theme: theme,
      children: children,
      width: width - padding * 2,
    );
  }

  static List<pw.Widget> _buildContent({
    required Receipt receipt,
    required ReceiptPaperSize paperSize,
    required PrintStyleSettings style,
    Uint8List? logoBytes,
  }) {
    final bool isThermal = paperSize != ReceiptPaperSize.a4;
    final _Sizes s = _Sizes.forSize(paperSize);

    final double logoWidth = isThermal ? 70 : 140;
    final double titleBase = isThermal ? 10.0 : 16.0;

    return <pw.Widget>[
      PdfSharedHeader.build(
        title: L10n.current.salesInvoice,
        companyName: receipt.companyName,
        branchName: receipt.branchName,
        address: receipt.companyAddress,
        phone: receipt.companyPhone,
        // رقم التليفون لوحده من غير «هاتف:» — زي ورق محمد المطبوع.
        phoneLabel: null,
        taxNumber: receipt.hasTaxNumberToPrint
            ? receipt.companyTaxNumber
            : null,
        commercialRegister: receipt.hasCommercialRegisterToPrint
            ? receipt.companyCommercialRegister
            : null,
        style: style,
        logoBytes: logoBytes,
        logoWidth: logoWidth,
        titleFontSize: titleBase,
      ),
      pw.SizedBox(height: s.sectionGap),
      _metaBlock(receipt, s, style),
      pw.SizedBox(height: s.sectionGap),
      _divider(double: true),
      pw.SizedBox(height: s.sectionGap),
      _itemsTable(receipt, s, style),
      pw.SizedBox(height: s.sectionGap),
      _totalsSection(receipt, s, style),
      pw.SizedBox(height: s.sectionGap * 1.5),
      _divider(),
      if (receipt.showQrOnPrint) ...<pw.Widget>[
        pw.SizedBox(height: s.sectionGap),
        _qrBlock(receipt, s),
      ],
      pw.SizedBox(height: s.sectionGap),
      _footer(receipt, s, style),
    ];
  }

  static pw.Widget _metaBlock(
    Receipt receipt,
    _Sizes s,
    PrintStyleSettings style,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: <pw.Widget>[
        _metaRow(L10n.current.invoiceNumber, receipt.invoiceNumber ?? '—', s, style,
            emphasized: true),
        _metaRow(L10n.current.date2, PdfSharedFormat.dayDate(receipt.dateTime), s, style),
        if (receipt.cashierName != null &&
            receipt.cashierName!.trim().isNotEmpty)
          _metaRow(L10n.current.cashier, receipt.cashierName!, s, style),
        if (receipt.hasCustomer) ...<pw.Widget>[
          _metaRow(L10n.current.customer2, receipt.customerName!, s, style),
          if (receipt.hasCustomerAddress)
            _metaRow(L10n.current.customerAddress, receipt.customerAddress!, s, style),
          if (receipt.hasCustomerPhone)
            _metaRow(L10n.current.customerPhone, receipt.customerPhone!, s, style),
        ],
      ],
    );
  }

  static pw.Widget _metaRow(
    String label,
    String value,
    _Sizes s,
    PrintStyleSettings style, {
    bool emphasized = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          // العنوان على أقصى اليمين والقيمة على أقصى الشمال — زي ورق
          // محمد المطبوع، مش لازقين في بعض.
          pw.Text(
            PdfSharedFormat.norm('$label:'),
            style: pw.TextStyle(
              wordSpacing: PdfSharedFonts.wordSpacing,
              fontSize: s.meta,
              color: PdfColors.black,
              fontWeight: PdfSharedStyle.weight(style, emphasized: true),
            ),
            textAlign: pw.TextAlign.right,
          ),
          pw.SizedBox(width: AppSpacing.s4),
          pw.Expanded(
            child: pw.Text(
              PdfSharedFormat.norm(value),
              style: pw.TextStyle(
                wordSpacing: PdfSharedFonts.wordSpacing,
                fontSize: s.meta,
                color: PdfColors.black,
                fontWeight:
                    PdfSharedStyle.weight(style, emphasized: emphasized),
              ),
              // القيمة على أقصى شمال الورقة قصاد عنوانها.
              textAlign: pw.TextAlign.left,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _itemsTable(
    Receipt receipt,
    _Sizes s,
    PrintStyleSettings style,
  ) {
    final Map<int, pw.TableColumnWidth> columnWidths =
        <int, pw.TableColumnWidth>{
      // عرض الأعمدة مضبوط على «100.00 ج.م» كامل في سطر واحد: عمود السعر
      // بقى أوسع وعمود الصنف أضيق شوية، وإلا المبلغ بيلف سطرين.
      0: pw.FlexColumnWidth(1.5),
      1: pw.FlexColumnWidth(1.7),
      2: pw.FlexColumnWidth(1.0),
      3: pw.FlexColumnWidth(2.1),
      // ✅ زيادة عرض عمود رقم المسلسل من 16 إلى 24
      4: pw.FixedColumnWidth(24), 
    };

    double totalQuantity = 0;
    for (final line in receipt.lines) {
      totalQuantity += line.quantity;
    }

    final List<pw.TableRow> rows = <pw.TableRow>[
      pw.TableRow(
        decoration: PdfSharedTable.headerDecoration,
        children: <pw.Widget>[
          _cell(L10n.current.total,
              fontSize: s.tableHeader,
              emphasized: true,
              center: true,
              s: s,
              style: style),
          _cell(L10n.current.price,
              fontSize: s.tableHeader,
              emphasized: true,
              center: true,
              s: s,
              style: style),
          _cell(L10n.current.quantity,
              fontSize: s.tableHeader,
              emphasized: true,
              center: true,
              s: s,
              style: style),
          _cell(L10n.current.item,
              fontSize: s.tableHeader,
              emphasized: true,
              s: s,
              style: style),
          _cell(L10n.current.text,
              fontSize: s.tableHeader,
              emphasized: true,
              center: true,
              s: s,
              style: style),
        ],
      ),
    ];

    for (int i = 0; i < receipt.lines.length; i++) {
      final ReceiptLine line = receipt.lines[i];
      rows.add(pw.TableRow(
        children: <pw.Widget>[
          _cell(_money(line.lineTotal, receipt),
              fontSize: s.tableRow,
              emphasized: true,
              center: true,
              s: s,
              style: style),
          _cell(_money(line.unitPrice, receipt),
              fontSize: s.tableRow, center: true, s: s, style: style),
          _cell(
              '${PdfSharedFormat.quantity(line.quantity)} ${line.unitName}',
              fontSize: s.tableRow,
              center: true,
              s: s,
              style: style),
          // اسم الصنف، وتحته محتويات الكرتونة المشكّلة بخط أصغر — العميل
          // لازم يعرف إيه اللي جوه الكرتونة اللي دفع تمنها.
          pw.Padding(
            padding: pw.EdgeInsets.symmetric(
                horizontal: AppSpacing.s2, vertical: AppSpacing.s3),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: <pw.Widget>[
                pw.Text(
                  PdfSharedFormat.norm(line.productName),
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(
                    wordSpacing: PdfSharedFonts.wordSpacing,
                    fontSize: s.tableRow,
                    color: PdfColors.black,
                    fontWeight: PdfSharedStyle.weight(style, emphasized: false),
                  ),
                ),
                if ((line.contentsLabel ?? '').trim().isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(top: AppSpacing.s2),
                    child: pw.Text(
                      PdfSharedFormat.norm(
                          'داخل الكرتونة: ${line.contentsLabel}'),
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                        wordSpacing: PdfSharedFonts.wordSpacing,
                        fontSize: s.tableRow - 2,
                        color: PdfColors.grey800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _cell('${i + 1}',
              fontSize: s.tableRow, center: true, s: s, style: style),
        ],
      ));
    }

    // سطر قفل الجدول: المجموع الفرعي ومجموع الكمية في سطر واحد (طلب
    // محمد)، والخصم والضريبة بقوا في صندوق الإجماليات تحته.
    //
    // السطر بيظهر بس لما المجموع الفرعي يختلف عن الإجمالي (خصم/ضريبة):
    // فاتورة عادية كان بيطلع فيها «المجموع الفرعي 55» و«إجمالي الفاتورة 55»
    // سطرين بنفس الرقم، والشاشة بتعرض واحد — فالاتنين بقوا واحد.
    if (hasArithmeticTotals(receipt)) rows.add(pw.TableRow(
      decoration: PdfSharedTable.totalsDecoration,
      children: <pw.Widget>[
        _cell(_money(receipt.subtotal, receipt),
            fontSize: s.tableRow,
            emphasized: true,
            center: true,
            s: s,
            style: style),
        _cell('', fontSize: s.tableRow, s: s, style: style),
        _cell(PdfSharedFormat.quantity(totalQuantity),
            fontSize: s.tableRow, center: true, s: s, style: style),
        _cell(L10n.current.subtotal,
            fontSize: s.tableRow, emphasized: true, s: s, style: style),
        _cell('', fontSize: s.tableRow, s: s, style: style),
      ],
    ));

    return pw.Table(
      border: PdfSharedTable.border,
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
      columnWidths: columnWidths,
      children: rows,
    );
  }

  static pw.Widget _cell(
    String text, {
    required double fontSize,
    required _Sizes s,
    required PrintStyleSettings style,
    bool emphasized = false,
    bool center = false,
  }) {
    return pw.Padding(
      padding: pw.EdgeInsets.symmetric(horizontal: AppSpacing.s2, vertical: AppSpacing.s3),
      child: pw.Text(
        PdfSharedFormat.norm(text),
        style: pw.TextStyle(
            wordSpacing: PdfSharedFonts.wordSpacing,
            fontSize: fontSize,
            color: PdfColors.black,
            fontWeight: PdfSharedStyle.weight(style, emphasized: emphasized)),
        textAlign: center ? pw.TextAlign.center : pw.TextAlign.right,
      ),
    );
  }

  /// فاتورة فيها خصم أو ضريبة أو مجموع فرعي مختلف عن الإجمالي: دي اللي
  /// محتاجة سطر «المجموع الفرعي» في الجدول وسطور الخصم والضريبة في الصندوق.
  static bool hasArithmeticTotals(Receipt receipt) =>
      receipt.hasDiscountToPrint ||
      receipt.hasTaxToPrint ||
      (receipt.subtotal - receipt.total).abs() > 0.005;

  static pw.Widget _totalsSection(
      Receipt receipt, _Sizes s, PrintStyleSettings style) {
    final double newBalance = receipt.newBalance ?? 0;
    final bool hasPrev =
        receipt.hasCustomer && (receipt.previousBalance ?? 0) != 0;

    final List<pw.Widget> children = <pw.Widget>[];

    // ترتيب محمد: المجموع الفرعي ← الخصم ← الضريبة ← الإجمالي ← الرصيد
    // السابق ← المطلوب. فاتورة بلا خصم ولا ضريبة
    // (المجموع الفرعي = الإجمالي) بتفضل سطر واحد زي الأول.
    final bool hasArithmetic = hasArithmeticTotals(receipt);

    if (hasArithmetic) {
      if (receipt.hasDiscountToPrint) {
        // الخصم بيتطبع كرقم سالب (`-16.00`) بدل لزق «- » بالإيد: في سياق
        // RTL الشرطة كانت بتقف على الناحية الغلط والسطر بيلف سطرين.
        children.add(_pdfRow(
          L10n.current.discount,
          _money(-receipt.discount, receipt),
          s,
          style,
        ));
      }
      if (receipt.hasTaxToPrint) {
        children.add(_pdfRow(
          L10n.current.tax,
          _money(receipt.taxAmount, receipt),
          s,
          style,
        ));
      }
      children.add(_pdfDivider(s));
      // نفس عنوان سطر الإجمالي في الحالتين: «إجمالي الفاتورة».
      // كان «الإجمالي» هنا و«إجمالي الفاتورة» في إيصال الطابعة الحرارية
      // والشاشة، فصفحة الـPDF اللي بتنزل من الويب بتختلف في الاسم عن
      // المعاينة اللي الكاشير شافها.
      children.add(_pdfRow(
        L10n.current.invoiceTotal,
        _money(receipt.total, receipt),
        s,
        style,
        emphasized: !hasPrev,
      ));
    } else {
      children.add(_pdfRow(
        L10n.current.invoiceTotal,
        _money(receipt.total, receipt),
        s,
        style,
        emphasized: !hasPrev,
      ));
    }

    if (hasPrev) {
      // نفس دالة الإيصال الحراري: الرصيد السابق باتجاهه.
      final ReceiptMoneyLine? prevLine = receiptPreviousBalanceLine(
        receipt.previousBalance,
        (double v) => _money(v, receipt),
      );
      if (prevLine != null) {
        children.add(_pdfRow(prevLine.label, prevLine.amount, s, style));
      }
      children.add(_pdfDivider(s));
      final ReceiptMoneyLine dueLine = receiptDueLine(
        receipt.total,
        receipt.previousBalance,
        (double v) => _money(v, receipt),
      );
      children.add(
          _pdfRow(dueLine.label, dueLine.amount, s, style, emphasized: true));
    }

    children.add(_pdfDivider(s));

    if (receipt.hasPayments) {
      if (receipt.payments.length == 1) {
        children.add(_pdfRow(
          L10n.current.paymentMethod,
          _methodLabel(receipt.payments.first.method),
          s,
          style,
        ));
      } else {
        for (final ReceiptPayment p in receipt.payments) {
          children.add(_pdfRow(
            _methodLabel(p.method),
            _money(p.amount, receipt),
            s,
            style,
          ));
        }
      }
    } else if (receipt.paidAmount <= 0) {
      // مفيش سطور دفع ومدفوع صفر: دي فاتورة آجل فعلاً.
      children.add(_pdfRow(
        L10n.current.paymentMethod,
        L10n.current.credit,
        s,
        style,
      ));
    }
    // مفيش سطور دفع بس فيه مدفوع: البيانات ناقصة، ومانطبعش «آجل» على
    // فاتورة مدفوعة — بنسيب سطر المدفوع هو اللي بيتكلم.

    children.add(_pdfDivider(s));

    children.add(_pdfRow(
      L10n.current.paid,
      _money(receipt.paidAmount, receipt),
      s,
      style,
      emphasized: true,
    ));

    if (receipt.hasBalanceChange) {
      children.add(_pdfDivider(s));
      final String label;
      final String value;
      if (newBalance > 0) {
        label = L10n.current.newCustomerBalance;
        value = _money(newBalance, receipt);
      } else if (newBalance < 0) {
        label = L10n.current.newBalanceInHisFavour;
        value = _money(newBalance.abs(), receipt);
      } else {
        label = L10n.current.newBalance;
        value = _money(0, receipt);
      }
      children.add(_pdfRow(label, value, s, style, emphasized: true));
    }

    return pw.Container(
      padding: const pw.EdgeInsets.all(AppSpacing.s10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.black, width: 1.2),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  static pw.Widget _pdfRow(
    String label,
    String value,
    _Sizes s,
    PrintStyleSettings style, {
    bool emphasized = false,
  }) {
    final double fontSize = emphasized ? s.kvValueLarge : s.kvValue;

    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: AppSpacing.s4),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          // العنوان بعرض نصه على اليمين، والقيمة بتاخد الباقي وتلزق على
          // أقصى الشمال.
          pw.Text(
            PdfSharedFormat.norm(label),
            style: pw.TextStyle(
              wordSpacing: PdfSharedFonts.wordSpacing,
              fontSize: fontSize,
              color: PdfColors.black,
              fontWeight:
                  PdfSharedStyle.weight(style, emphasized: emphasized),
            ),
            textAlign: pw.TextAlign.right,
          ),
          pw.SizedBox(width: AppSpacing.s6),
          pw.Expanded(
            child: pw.Text(
              PdfSharedFormat.norm(value),
              style: pw.TextStyle(
                wordSpacing: PdfSharedFonts.wordSpacing,
                fontSize: fontSize,
                color: PdfColors.black,
                fontWeight:
                    PdfSharedStyle.weight(style, emphasized: emphasized),
              ),
              textAlign: pw.TextAlign.left,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _pdfDivider(_Sizes s) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: AppSpacing.s4),
      child: pw.Container(height: 0.5, color: PdfColors.grey600),
    );
  }

  /// Printed under the company's own footer line: which program made the
  /// paper. Small and faint, never competing with the invoice itself.
  static const String systemCredit = 'بواسطة شركة إتقان — نظام حسابي';


  /// نص الـQR على الإيصال: رقم الفاتورة، التاريخ، الإجمالي، واسم الشركة.
  ///
  /// ده محتوى للعميل بس — مش فاتورة إلكترونية ولا أي ادعاء ضريبي.
  @visibleForTesting
  static String qrPayload(Receipt receipt) {
    final List<String> parts = <String>[
      if (receipt.invoiceNumber != null && receipt.invoiceNumber!.isNotEmpty)
        'فاتورة: ${receipt.invoiceNumber}',
      'التاريخ: ${PdfSharedFormat.dayDate(receipt.dateTime)}',
      'الإجمالي: ${ReceiptNumberFormat.money(receipt.total, currency: receipt.showCurrencySymbol ? PdfSharedFormat.defaultCurrency : '')}',
      'الشركة: ${receipt.companyName}',
    ];
    return parts.join('\n');
  }

  static pw.Widget _qrBlock(Receipt receipt, _Sizes s) {
    return pw.Center(
      child: pw.BarcodeWidget(
        barcode: pw.Barcode.qrCode(),
        data: qrPayload(receipt),
        width: 60,
        height: 60,
      ),
    );
  }

  static pw.Widget _footer(
      Receipt receipt, _Sizes s, PrintStyleSettings style) {
    final String message = _footerText(receipt);
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: <pw.Widget>[
        if (message.isNotEmpty) ...<pw.Widget>[
          pw.Text(
            PdfSharedFormat.norm(message),
            style: pw.TextStyle(
                wordSpacing: PdfSharedFonts.wordSpacing,
                fontSize: s.footer,
                color: PdfColors.black,
                fontStyle: pw.FontStyle.italic),
            textAlign: pw.TextAlign.center,
          ),
          pw.SizedBox(height: AppSpacing.s3),
        ],
        pw.Text(
          PdfSharedFormat.norm(systemCredit),
          style: pw.TextStyle(
            wordSpacing: PdfSharedFonts.wordSpacing,
            fontSize: s.footer - 2,
            color: PdfColors.grey600,
          ),
          textAlign: pw.TextAlign.center,
        ),
      ],
    );
  }

  static String _footerText(Receipt receipt) {
    // Empty stays empty: the company either wrote a footer or it did not.
    final String? custom = receipt.footer;
    return custom == null ? '' : custom.trim();
  }

  static pw.Widget _divider({bool double = false}) {
    if (double) {
      return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: <pw.Widget>[
            _singleRule(),
            pw.SizedBox(height: AppSpacing.s2),
            _singleRule()
          ]);
    }
    return _singleRule();
  }

  static pw.Widget _singleRule() =>
      pw.Container(height: 0.6, color: PdfColors.grey600);

  /// كل مبلغ في الإيصال: منزلتين عشريتين + رمز العملة حسب إعداد الشركة.
  ///
  /// كان الرمز بيتبعت فاضي على طول، فالإيصال ماكانش بيوري «ج.م» حتى لو
  /// الإعداد مفعّل — باج اتشاف في مراجعة إيصال 80مم.
  static String _money(double value, Receipt receipt) => ReceiptNumberFormat.money(
        value,
        currency: receipt.showCurrencySymbol
            ? PdfSharedFormat.defaultCurrency
            : '',
      );

  static String _methodLabel(String method) => switch (method) {
        'cash' => L10n.current.cash,
        'card' => L10n.current.card,
        'instapay' => 'InstaPay',
        'bank_transfer' => L10n.current.bankTransfer,
        _ => L10n.current.other,
      };
}

class _Sizes {
  const _Sizes({
    required this.meta,
    required this.tableHeader,
    required this.tableRow,
    required this.grandTotal,
    required this.kvLabel,
    required this.kvValue,
    required this.kvValueLarge,
    required this.footer,
    required this.sectionGap,
  });

  factory _Sizes.forSize(ReceiptPaperSize size) {
    if (size == ReceiptPaperSize.a4) {
      return const _Sizes(
          meta: 10,
          tableHeader: 10,
          tableRow: 10,
          grandTotal: 14,
          kvLabel: 11,
          kvValue: 11,
          kvValueLarge: 13,
          footer: 10,
          sectionGap: 10);
    }
    return const _Sizes(
        meta: 8,
        tableHeader: 8,
        tableRow: 8,
        grandTotal: 11,
        kvLabel: 9,
        kvValue: 9,
        kvValueLarge: 10,
        footer: 8,
        sectionGap: 6);
  }

  final double meta;
  final double tableHeader;
  final double tableRow;
  final double grandTotal;
  final double kvLabel;
  final double kvValue;
  final double kvValueLarge;
  final double footer;
  final double sectionGap;
}
