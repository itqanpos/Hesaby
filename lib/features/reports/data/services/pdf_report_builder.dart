// lib/features/reports/data/services/pdf_report_builder.dart

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../../core/printing/pdf_shared_components.dart';
import '../../../../core/utils/formatters.dart';
import '../../../pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import '../../../settings/domain/entities/print_style_settings.dart';
import '../../domain/entities/report_document.dart';

/// Builds a PDF document from a [ReportDocument].
///
/// **Unified Template:** uses `PdfSharedHeader`, `PdfSharedFooter`, and
/// `PdfSharedFormat` for visual consistency across the app.
///
/// **Supports:**
/// * `ReceiptPaperSize.a4` — Full detailed report (multi-page).
/// * `ReceiptPaperSize.mm80` / `mm58` — Thermal summary (KPIs + Lines).
abstract final class PdfReportBuilder {
  /// النسخة الحرارية بتطبع الملخص (KPIs والسطور) من غير جداول التفصيل.
  static const bool _thermalSummarisesOnly = true;

  static Future<Uint8List> build({
    required ReportDocument document,
    PrintStyleSettings style = const PrintStyleSettings.defaults(),
    Uint8List? logoBytes,
    ReceiptPaperSize size = ReceiptPaperSize.a4,
  }) async {
    final pw.ThemeData theme = await PdfSharedFonts.loadTheme();
    final bool compact =
        document.headerStyle == ReportHeaderStyle.companyAndTitle;

    final pw.Document pdf = pw.Document(
      theme: theme,
      title: document.title,
      author: document.companyName,
      creator: 'Hesabi',
    );

    if (size != ReceiptPaperSize.a4 && _thermalPrintsTable(document)) {
      // 🔴 80 مم بجدول: نفس أعمدة A4، والرأس بيتكرر على كل صفحة.
      //
      // ارتفاع الورقة بيتبع المحتوى: عرض أسعار قصير بيطلع في ورقة على قدّه
      // بدل ما يسيب نص رول فاضي، والطويل بياخد صفحات كاملة ويتقسّم عليها.
      final int tableRows = _thermalTableRowCount(document);
      // الأرقام مقيسة من رندرات حقيقية على 130dpi: السطر ≈ 7.2 مم، والهيدر
      // والفوتر والهوامش ≈ 46 مم. التقدير القصير بيقسّم الفاتورة على صفحتين
      // ويسيب سطرين في ورقة تانية، ففيه هامش صغير فوقها.
      final double pageHeightMm = (60 + tableRows * 7.0)
          .clamp(120.0, PdfSharedThermalPage.maxHeightMm)
          .toDouble();
      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat(
            PdfSharedThermalPage.widthMm * PdfPageFormat.mm,
            pageHeightMm * PdfPageFormat.mm,
            marginAll: 0,
          ),
          margin: PdfSharedThermalPage.margin,
          textDirection: pw.TextDirection.rtl,
          header: (pw.Context ctx) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: <pw.Widget>[
              PdfSharedHeader.build(
                title: document.title,
                companyName: document.companyName,
                style: style,
                logoBytes: logoBytes,
                logoWidth: 80,
                titleFontSize: 12,
              ),
              pw.Divider(thickness: 0.5),
            ],
          ),
          footer: (pw.Context ctx) => PdfSharedFooter.build(ctx, style),
          build: (pw.Context ctx) => _buildThermalTableContent(document, style),
        ),
      );
    } else if (size != ReceiptPaperSize.a4) {
      // 🔴 طباعة حرارية: ملخص
      // The receipt is one long page: grow it with the content instead of
      // clipping everything past a fixed 250mm.
      int tableRows = 0;
      int otherLines = 0;
      int sectionTitles = 0;
      for (final ReportSection section in document.sections) {
        // الجداول مش بتتطبع في النسخة الحرارية، فما تحسبش مساحتها.
        if (!_thermalSummarisesOnly) {
          tableRows += section.table?.rows.length ?? 0;
        }
        otherLines += (section.lines?.length ?? 0) + (section.kpis?.length ?? 0);
        if (section.title != null) sectionTitles += 1;
      }
      // A table row is taller than a plain line: it carries a border, padding
      // and usually a product name that wraps at 80mm.
      //
      // The estimate used to run short and `pw.Page` **clips** whatever passes
      // the page bottom without an error: a shift report lost every movement
      // row while its section title stayed visible. It is deliberately
      // generous now — a little white space at the end of a thermal receipt
      // costs nothing, a missing row costs the report.
      final double heightMm =
          (60 + tableRows * 12 + otherLines * 7 + sectionTitles * 10 + 40)
              .clamp(150.0, 1400.0)
              .toDouble();
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat(
            PdfSharedThermalPage.widthMm * PdfPageFormat.mm,
            heightMm * PdfPageFormat.mm,
            marginAll: 0,
          ),
          margin: PdfSharedThermalPage.margin,
          textDirection: pw.TextDirection.rtl,
          build: (pw.Context ctx) => _buildThermalContent(
            document: document,
            style: style,
            logoBytes: logoBytes,
            context: ctx,
          ),
        ),
      );
    } else {
      // 🟢 A4: تفصيل كامل
      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          textDirection: pw.TextDirection.rtl,
          header: (pw.Context context) => compact
              ? PdfSharedHeader.build(
                  title: document.title,
                  companyName: document.companyName,
                  style: style,
                  logoBytes: logoBytes,
                  logoWidth: 70,
                  titleFontSize: 16,
                )
              : PdfSharedHeader.build(
                  // العنوان بييجي في بلوك العنوان تحت (مع الفترة والتاريخ)،
                  // فمنكررهوش هنا. كان بيطلع مرتين ورا بعض: «تقرير» +
                  // «تقييم المخزون» في الهيدر، وبعدها «تقييم المخزون» تاني.
                  title: 'تقرير',
                  companyName: document.companyName,
                  branchName: document.branchName,
                  style: style,
                  logoBytes: logoBytes,
                  logoWidth: 70,
                  titleFontSize: 16,
                ),
          footer: (pw.Context context) =>
              PdfSharedFooter.build(context, style),
          build: (pw.Context context) =>
              _buildA4Content(document, style, compact: compact),
        ),
      );
    }

    return pdf.save();
  }

  // ---------------------------------------------------------------------------
  // A4 Content
  // ---------------------------------------------------------------------------

  static List<pw.Widget> _buildA4Content(
    ReportDocument document,
    PrintStyleSettings style, {
    bool compact = false,
  }) {
    return <pw.Widget>[
      if (!compact) ...<pw.Widget>[
        _buildTitleBlock(document, style),
        pw.SizedBox(height: 12),
      ],
      for (int i = 0; i < document.sections.length; i++) ...<pw.Widget>[
        ..._buildSectionWidgets(document.sections[i], style),
        if (i < document.sections.length - 1) pw.SizedBox(height: 14),
      ],
    ];
  }

  static pw.Widget _buildTitleBlock(
    ReportDocument document,
    PrintStyleSettings style,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          pw.Text(
            PdfSharedFormat.norm(document.title),
            style: pw.TextStyle(
              fontSize: PdfSharedStyle.size(style, 16),
              fontWeight:
                  PdfSharedStyle.weight(style, emphasized: true),
            ),
            textAlign: pw.TextAlign.center,
          ),
          pw.SizedBox(height: 4),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: <pw.Widget>[
              pw.Text(
                document.periodLabel != null
                    ? PdfSharedFormat.norm('الفترة: ${document.periodLabel}')
                    : 'الفترة: الكل',
                style: pw.TextStyle(
                  fontSize: PdfSharedStyle.size(style, 9),
                  fontWeight: PdfSharedStyle.weight(style,
                      emphasized: false),
                ),
              ),
              pw.Text(
                PdfSharedFormat.norm(
                  // تنسيق واحد مع التطبيق: 2026/12/14 مش 14-12-2026.
                  'تاريخ الإصدار: ${AppFormatters.date(document.generatedAt)}',
                ),
                style: pw.TextStyle(
                  fontSize: PdfSharedStyle.size(style, 9),
                  fontWeight: PdfSharedStyle.weight(style,
                      emphasized: false),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// A section as a flat list of widgets.
  ///
  /// Flat, because `pw.MultiPage` can only break a page between the widgets it
  /// is given. A table wrapped in a `Column` is one unbreakable block, and a
  /// block taller than a page hangs the layout in release builds.
  static List<pw.Widget> _buildSectionWidgets(
    ReportSection section,
    PrintStyleSettings style,
  ) {
    final List<pw.Widget> children = <pw.Widget>[];

    final bool titleGoesWithTable =
        section.title != null && section.table != null && section.table!.rows.isNotEmpty;

    if (section.title != null && !titleGoesWithTable) {
      children.add(
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(vertical: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(
                width: 0.5,
                color: PdfColors.grey500,
              ),
            ),
          ),
          child: pw.Text(
            PdfSharedFormat.norm(section.title!),
            style: pw.TextStyle(
              fontSize: PdfSharedStyle.size(style, 12),
              fontWeight:
                  PdfSharedStyle.weight(style, emphasized: true),
            ),
          ),
        ),
      );
      children.add(pw.SizedBox(height: 8));
    }

    if (section.kpis != null && section.kpis!.isNotEmpty) {
      children.add(_buildKpiGrid(section.kpis!, style));
      children.add(pw.SizedBox(height: 8));
    }

    if (section.lines != null && section.lines!.isNotEmpty) {
      for (final ReportLine line in section.lines!) {
        children.add(_buildLine(line, style));
      }
      children.add(pw.SizedBox(height: 4));
    }

    if (section.table != null && section.table!.rows.isNotEmpty) {
      // العنوان بيدخل جوّه أول بلوك للجدول: `MultiPage` بيقدر يقسم الصفحة
      // بين أي عنصرين، فالعنوان لوحده كان ممكن يقع آخر صفحة والبيانات تبدأ
      // في اللي بعدها («المرتجعات»).
      final bool titleAlreadyEmitted = section.title != null && children.isNotEmpty;
      children.addAll(_buildTableWidgets(
        section.table!,
        style,
        title: titleAlreadyEmitted ? section.title : null,
      ));
    }

    return children;
  }

  static pw.Widget _buildKpiGrid(
    List<ReportKpi> kpis,
    PrintStyleSettings style,
  ) {
    const int columns = 2;
    final List<pw.Widget> rows = <pw.Widget>[];

    for (int i = 0; i < kpis.length; i += columns) {
      final List<pw.Widget> cells = <pw.Widget>[];
      final int remaining = kpis.length - i;
      final int inRow = remaining < columns ? remaining : columns;
      for (int j = 0; j < inRow; j++) {
        if (j > 0) cells.add(pw.SizedBox(width: 8));
        // الكارت بياخد عرضه من عدد الكروت الفعلي في الصف: كارت أخير
        // لوحده بياخد الصف كله، ومفيش خلية فاضية بتطلع مستطيل أبيض.
        cells.add(pw.Expanded(child: _buildKpiCard(kpis[i + j], style)));
      }
      rows.add(pw.Row(children: cells));
      if (i + columns < kpis.length) rows.add(pw.SizedBox(height: 8));
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: rows,
    );
  }

  static pw.Widget _buildKpiCard(
    ReportKpi kpi,
    PrintStyleSettings style,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
        border: pw.Border.all(
          color: kpi.emphasized
              ? PdfColors.blueGrey600
              : PdfColors.grey400,
          width: kpi.emphasized ? 0.8 : 0.4,
        ),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          pw.Text(
            PdfSharedFormat.norm(kpi.label),
            style: pw.TextStyle(
              fontSize: PdfSharedStyle.size(style, 9),
              color: PdfColors.grey700,
              fontWeight:
                  PdfSharedStyle.weight(style, emphasized: false),
            ),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            PdfSharedFormat.norm(kpi.value),
            style: pw.TextStyle(
              fontSize:
                  PdfSharedStyle.size(style, kpi.emphasized ? 12 : 11),
              fontWeight:
                  PdfSharedStyle.weight(style, emphasized: true),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildLine(
    ReportLine line,
    PrintStyleSettings style,
  ) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      // التسمية يمين والقيمة جنبها. قبل كده كان `Expanded` على التسمية
      // فالقيمة كانت بتترمي على أقصى شمال الصفحة، وبينهم فراغ كبير.
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.end,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          pw.Text(
            PdfSharedFormat.norm(line.label),
            style: pw.TextStyle(
              fontSize: PdfSharedStyle.size(style, 10),
              fontWeight: PdfSharedStyle.weight(style, emphasized: false),
            ),
          ),
          pw.SizedBox(width: 10),
          pw.Text(
            PdfSharedFormat.norm(line.value),
            style: pw.TextStyle(
              fontSize:
                  PdfSharedStyle.size(style, line.emphasized ? 11 : 10),
              fontWeight:
                  PdfSharedStyle.weight(style, emphasized: line.emphasized),
            ),
          ),
        ],
      ),
    );
  }

  /// A table emitted one row at a time, with the column header repeated at the
  /// top of every page the table runs onto.
  ///
  /// `pw.Table` cannot split across pages, and `pw.MultiPage` only notices an
  /// unbreakable child that is too tall inside an `assert`. Release builds (the
  /// deployed web app) have no asserts, so a long table made the layout loop
  /// forever: the export future never completed and the print dialog spun with
  /// no file. Rows are emitted one by one so the layout can break between them,
  /// and the break is taken explicitly so a continuation page always starts with
  /// the header instead of a bare row.
  static List<pw.Widget> _buildTableWidgets(
    ReportTable table,
    PrintStyleSettings style, {
    double baseFontSize = 9,
    bool paginate = true,
    String? title,
  }) {
    final double fontSize = PdfSharedStyle.size(style, baseFontSize);

    final Map<int, pw.TableColumnWidth> columnWidths =
        <int, pw.TableColumnWidth>{};
    for (int i = 0; i < table.columnCount; i++) {
      final double flex = (table.flex != null && i < table.flex!.length)
          ? table.flex![i]
          : 1;
      columnWidths[i] = pw.FlexColumnWidth(flex);
    }

    /// صف عنوان القسم جوّه الجدول (بيمتد على كل الأعمدة).
    pw.TableRow titleRow() => pw.TableRow(
          children: <pw.Widget>[
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 6),
              child: pw.Text(
                PdfSharedFormat.norm(title!),
                style: pw.TextStyle(
                  fontSize: PdfSharedStyle.size(style, 12),
                  fontWeight:
                      PdfSharedStyle.weight(style, emphasized: true),
                ),
              ),
            ),
            for (int i = 1; i < table.columnCount; i++) pw.SizedBox(),
          ],
        );

    pw.Widget headerRow({bool withTitle = false}) => pw.Table(
          border: PdfSharedTable.border,
          columnWidths: columnWidths,
          children: <pw.TableRow>[
            if (withTitle) titleRow(),
            pw.TableRow(
              decoration: PdfSharedTable.headerDecoration,
              children: <pw.Widget>[
                for (final String h in table.headers)
                  _cell(h,
                      fontSize: fontSize,
                      style: style,
                      emphasized: true,
                      align: pw.TextAlign.center),
              ],
            ),
          ],
        );

    pw.Widget bodyRow(int r) => pw.Table(
          border: PdfSharedTable.border,
          columnWidths: columnWidths,
          children: <pw.TableRow>[
            pw.TableRow(
              decoration: PdfSharedTable.zebraDecoration(r.isOdd),
              children: <pw.Widget>[
                for (int i = 0; i < table.columnCount; i++)
                  _cell(
                    i < table.rows[r].length ? table.rows[r][i] : '',
                    fontSize: fontSize,
                    style: style,
                    align: _alignFor(table, i),
                  ),
              ],
            ),
          ],
        );

    // Rows per page, deliberately conservative: A4 height minus the page
    // margins, the running page header and the footer, divided by a row that
    // may wrap to two lines. Fewer rows than fit leaves white space at the
    // bottom of a page; more rows would push a row past the break with no
    // header above it.
    const double usable = 662;
    final double rowHeight = fontSize * 3.2;
    final int perPage = (usable / rowHeight).floor().clamp(8, 40);
    final int firstPageRows = (perPage * 0.7).floor();

    if (!paginate) {
      return <pw.Widget>[
        headerRow(withTitle: title != null),
        for (int r = 0; r < table.rows.length; r++) bodyRow(r),
      ];
    }

    final List<pw.Widget> widgets = <pw.Widget>[];
    int row = 0;
    bool first = true;
    while (row < table.rows.length) {
      final int take = first ? firstPageRows : perPage;
      if (!first) widgets.add(pw.NewPage());
      if (first) {
        // العنوان + الهيدر + أول صف في جدول واحد: بلوك قصير ما بيتقسمش،
        // فمستحيل الصفحة تقف بعد العنوان.
        widgets.add(pw.Table(
          border: PdfSharedTable.border,
          columnWidths: columnWidths,
          children: <pw.TableRow>[
            if (title != null) titleRow(),
            pw.TableRow(
              decoration: PdfSharedTable.headerDecoration,
              children: <pw.Widget>[
                for (final String h in table.headers)
                  _cell(h,
                      fontSize: fontSize,
                      style: style,
                      emphasized: true,
                      align: pw.TextAlign.center),
              ],
            ),
            pw.TableRow(
              decoration: PdfSharedTable.zebraDecoration(row.isOdd),
              children: <pw.Widget>[
                for (int i = 0; i < table.columnCount; i++)
                  _cell(
                    i < table.rows[row].length ? table.rows[row][i] : '',
                    fontSize: fontSize,
                    style: style,
                    align: _alignFor(table, i),
                  ),
              ],
            ),
          ],
        ));
        row++;
        for (int i = 1; i < take && row < table.rows.length; i++, row++) {
          widgets.add(bodyRow(row));
        }
      } else {
        widgets.add(headerRow());
        for (int i = 0; i < take && row < table.rows.length; i++, row++) {
          widgets.add(bodyRow(row));
        }
      }
      first = false;
    }
    return widgets;
  }

  static pw.Widget _cell(
    String text, {
    required double fontSize,
    required PrintStyleSettings style,
    bool emphasized = false,
    pw.TextAlign align = pw.TextAlign.right,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: pw.Text(
        PdfSharedFormat.norm(text),
        style: pw.TextStyle(
          fontSize: fontSize,
          fontWeight:
              PdfSharedStyle.weight(style, emphasized: emphasized),
        ),
        textAlign: align,
        softWrap: true,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Thermal Content (Summary)
  // ---------------------------------------------------------------------------

  static pw.Widget _buildThermalContent({
    required ReportDocument document,
    required PrintStyleSettings style,
    Uint8List? logoBytes,
    required pw.Context context,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: <pw.Widget>[
        if (document.headerStyle == ReportHeaderStyle.companyAndTitle)
          PdfSharedHeader.build(
            title: document.title,
            companyName: document.companyName,
            style: style,
            logoBytes: logoBytes,
            logoWidth: 80,
            titleFontSize: 12,
          )
        else ...<pw.Widget>[
          PdfSharedHeader.build(
            title: 'تقرير',
            subtitle: document.title,
            companyName: document.companyName,
            branchName: document.branchName,
            style: style,
            logoBytes: logoBytes,
            logoWidth: 80,
            titleFontSize: 12,
          ),
          pw.Divider(thickness: 0.5),
          _thermRow('الفترة', document.periodLabel ?? 'الكل', style),
          _thermRow(
              'التاريخ', AppFormatters.date(document.generatedAt), style),
        ],
        pw.Divider(thickness: 0.5),
        for (final ReportSection section in document.sections)
          if (_thermalHasContent(section)) ...<pw.Widget>[
          if (section.title != null) ...<pw.Widget>[
            pw.SizedBox(height: 4),
            pw.Text(
              PdfSharedFormat.norm(section.title!),
              style: pw.TextStyle(
                fontSize: 11,
                fontWeight:
                    PdfSharedStyle.weight(style, emphasized: true),
              ),
            ),
            pw.SizedBox(height: 2),
          ],
          if (section.kpis != null)
            for (final ReportKpi kpi in section.kpis!)
              _thermRow(kpi.label, kpi.value, style),
          if (section.lines != null)
            for (final ReportLine line in section.lines!)
              _thermRow(line.label, line.value, style),
          // النسخة الحرارية ملخص بس: النص في الشاشة بيوعد بـ«ملخص KPIs
          // والجدول التفصيلي في نسخة A4». قبل كده كانت بتطبع الجدول كامل
          // (27 صف على 80مم) بأعمدة مش مقروءة.
          if (section.table != null &&
              section.table!.rows.isNotEmpty &&
              !_thermalSummarisesOnly) ...<pw.Widget>[
            pw.SizedBox(height: 4),
            ..._buildTableWidgets(
              section.table!,
              style,
              baseFontSize: 7,
              paginate: false,
            ),
          ],
          if (_thermalHasFollowingContent(document.sections, section))
            pw.Divider(thickness: 0.3, color: PdfColors.grey400),
        ],
        pw.SizedBox(height: 8),
        PdfSharedFooter.build(context, style, showPageNumber: false),
      ],
    );
  }

  /// هل القسم ده فيه حاجة تتنشر على الحراري؟
  ///
  /// قسم فيه جدول تفصيل بس (زي «تفاصيل المخزون») بيتشال بالكامل — عنوان
  /// فاضي من غير بيانات أسوأ من مفيش قسم.
  /// هل فيه قسم تاني بعد ده هيظهر على الحراري؟ الفاصل في الآخر بيفضل
  /// خط/مستطيل فاضي تحت آخر سطر.
  static bool _thermalHasFollowingContent(
    List<ReportSection> sections,
    ReportSection current,
  ) {
    final int index = sections.indexOf(current);
    for (int i = index + 1; i < sections.length; i++) {
      if (_thermalHasContent(sections[i])) return true;
    }
    return false;
  }

  static bool _thermalHasContent(ReportSection section) {
    final bool hasKpis = section.kpis != null && section.kpis!.isNotEmpty;
    final bool hasLines = section.lines != null && section.lines!.isNotEmpty;
    if (hasKpis || hasLines) return true;
    final bool hasTable = section.table != null && section.table!.rows.isNotEmpty;
    if (!hasTable) return false;
    return section.table!.thermalTable || !_thermalSummarisesOnly;
  }

  /// محاذاة خلية في جدول: العمود الأول يمين، والباقي في الوسط، إلا اللي
  /// التقرير حدّد له يمين أو شمال صريح.
  static pw.TextAlign _alignFor(ReportTable table, int column) {
    if (table.leftAlignedColumns.contains(column)) return pw.TextAlign.left;
    if (table.rightAlignedColumns.contains(column)) return pw.TextAlign.right;
    return column > 0 ? pw.TextAlign.center : pw.TextAlign.right;
  }

  /// عدد سطور الجداول اللي هتتطبع على 80 مم — أساس ارتفاع الورقة.
  static int _thermalTableRowCount(ReportDocument document) {
    int rows = 0;
    for (final ReportSection section in document.sections) {
      final ReportTable? table = section.table;
      if (table != null && table.thermalTable) rows += table.rows.length;
    }
    return rows;
  }

  /// هل المستند فيه جدول مطلوب طبعه على 80 مم كجدول؟
  static bool _thermalPrintsTable(ReportDocument document) {
    for (final ReportSection section in document.sections) {
      final ReportTable? table = section.table;
      if (table != null && table.thermalTable && table.rows.isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  /// محتوى 80 مم لما المستند فيه جدول: نفس أعمدة A4، رؤوس بتتكرر على كل
  /// صفحة (`TableRow.repeat`)، وخطوط زي A4.
  static List<pw.Widget> _buildThermalTableContent(
    ReportDocument document,
    PrintStyleSettings style,
  ) {
    return <pw.Widget>[
      for (int i = 0; i < document.sections.length; i++) ...<pw.Widget>[
        if (document.sections[i].table != null &&
            document.sections[i].table!.rows.isNotEmpty &&
            document.sections[i].table!.thermalTable)
          _thermalTable(document.sections[i].table!, style)
        else ...<pw.Widget>[
          if (document.sections[i].kpis != null)
            for (final ReportKpi kpi in document.sections[i].kpis!)
              _thermRow(kpi.label, kpi.value, style),
          if (document.sections[i].lines != null)
            for (final ReportLine line in document.sections[i].lines!)
              _thermRow(line.label, line.value, style),
        ],
      ],
    ];
  }

  /// الجدول على ورق 80 مم: عرض الأعمدة من التقرير (مليمتر، والصفر = الباقي)،
  /// واسم الصنف في يمين خانته زي A4.
  static pw.Widget _thermalTable(ReportTable table, PrintStyleSettings style) {
    const double fontSize = 7;
    final Map<int, pw.TableColumnWidth> widths =
        <int, pw.TableColumnWidth>{};
    final List<double>? mm = table.thermalColumnWidths;
    for (int i = 0; i < table.columnCount; i++) {
      final double width = (mm != null && i < mm.length) ? mm[i] : 0;
      widths[i] = width > 0
          ? pw.FixedColumnWidth(width * PdfPageFormat.mm)
          : pw.FlexColumnWidth(
              (table.flex != null && i < table.flex!.length)
                  ? table.flex![i]
                  : 1,
            );
    }

    return pw.Table(
      border: PdfSharedTable.border,
      columnWidths: widths,
      children: <pw.TableRow>[
        // repeat: الرأس بيتكرر لو الجدول كمل على صفحة تانية.
        pw.TableRow(
          repeat: true,
          decoration: PdfSharedTable.headerDecoration,
          children: <pw.Widget>[
            for (final String header in table.headers)
              _cell(header,
                  fontSize: fontSize,
                  style: style,
                  emphasized: true,
                  align: pw.TextAlign.center),
          ],
        ),
        for (int r = 0; r < table.rows.length; r++)
          pw.TableRow(
            decoration: PdfSharedTable.zebraDecoration(r.isOdd),
            children: <pw.Widget>[
              for (int i = 0; i < table.columnCount; i++)
                _cell(
                  i < table.rows[r].length ? table.rows[r][i] : '',
                  fontSize: fontSize,
                  style: style,
                  align: _alignFor(table, i),
                ),
            ],
          ),
      ],
    );
  }

  static pw.Widget _thermRow(
      String label, String value, PrintStyleSettings style) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: <pw.Widget>[
          pw.Expanded(
            child: pw.Text(
              PdfSharedFormat.norm(label),
              style:
                  pw.TextStyle(fontSize: PdfSharedStyle.size(style, 9)),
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
}
