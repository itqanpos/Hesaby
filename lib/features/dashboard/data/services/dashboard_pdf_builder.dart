// lib/features/dashboard/data/services/dashboard_pdf_builder.dart

import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/printing/pdf_shared_components.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/dashboard_models.dart';

/// تصدير أرقام اللوحة كملف PDF يتبعت أو يتطبع.
abstract final class DashboardPdfBuilder {
  static Future<Uint8List> build({
    required DashboardSnapshot snapshot,
    required String companyName,
    required String branchLabel,
    required String cashierLabel,
  }) async {
    final pw.ThemeData theme = await PdfSharedFonts.loadTheme();
    final pw.Document document = pw.Document(theme: theme);

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(28),
        build: (pw.Context context) => <pw.Widget>[
          pw.Header(
            level: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: <pw.Widget>[
                pw.Text('لوحة التحكم — ${snapshot.period.label}',
                    style: pw.TextStyle(fontSize: AppFontSize.f16, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: AppSpacing.s3),
                pw.Text(
                  '$companyName · $branchLabel · $cashierLabel',
                  style: const pw.TextStyle(fontSize: AppFontSize.f9, color: PdfColors.grey700),
                ),
                pw.SizedBox(height: AppSpacing.s2),
                pw.Text(
                  'تاريخ التصدير: ${AppFormatters.dateTime(DateTime.now())}',
                  style: const pw.TextStyle(fontSize: AppFontSize.f9, color: PdfColors.grey700),
                ),
              ],
            ),
          ),
          _keyValueTable(
            title: 'المؤشرات',
            <List<String>>[
            <String>['مبيعات الفترة', AppFormatters.money(snapshot.salesTotal)],
            <String>['فواتير الفترة', '${snapshot.invoiceCount}'],
            <String>[
              'المتوقع في الدرج',
              snapshot.drawer == null
                  ? 'مفيش وردية مفتوحة'
                  : AppFormatters.money(snapshot.drawer!.expected),
            ],
            <String>['مخزون منخفض', '${snapshot.lowStockCount} (منها ${snapshot.outOfStockCount} نفد)'],
            <String>[
              'مستحق العملاء',
              '${AppFormatters.money(snapshot.receivables)} على ${snapshot.receivablesCustomers} عميل',
            ],
          ]),
          pw.SizedBox(height: AppSpacing.s12),
          _table(
            title: 'مبيعات آخر ٧ أيام',
            header: <String>['اليوم', 'الإجمالي'],
              rows: <List<String>>[
                for (final DailySalesPoint point in snapshot.daily)
                  <String>[
                    '${AppFormatters.dayName(point.day)} ${AppFormatters.date(point.day)}',
                    AppFormatters.money(point.total),
                  ],
              ],
          ),
          pw.SizedBox(height: AppSpacing.s12),
          _table(
            title: 'طرق الدفع',
            header: <String>['الطريقة', 'المبلغ', 'النسبة'],
            rows: paymentRows(snapshot),
          ),
          pw.SizedBox(height: AppSpacing.s12),
          _table(
            title: 'أفضل الأصناف بالإيراد',
            header: <String>['الصنف', 'الإيراد'],
              rows: <List<String>>[
                for (final TopProductRow product in snapshot.topProducts)
                  <String>[product.name, AppFormatters.money(product.revenue)],
              ],
          ),
          pw.SizedBox(height: AppSpacing.s12),
          _table(
            title: 'أحدث الفواتير',
            header: <String>['الفاتورة', 'العميل', 'الوقت', 'الدفع', 'الحالة', 'الإجمالي'],
              rows: <List<String>>[
                for (final RecentInvoiceRow invoice in snapshot.recent)
                  <String>[
                    invoice.number,
                    invoice.customerName,
                    AppFormatters.time(invoice.at),
                    invoice.methodLabel,
                    invoice.statusLabel,
                    AppFormatters.moneyPlain(invoice.total),
                  ],
              ],
          ),
          if (snapshot.drawer != null) ...<pw.Widget>[
            pw.SizedBox(height: AppSpacing.s12),
            _keyValueTable(
              title: 'ملخص الوردية',
              <List<String>>[
              <String>['الكاشير', snapshot.drawer!.cashierName],
              <String>['بداية الوردية', AppFormatters.time(snapshot.drawer!.openedAt)],
              <String>['فتح الخزنة', AppFormatters.money(snapshot.drawer!.openingBalance)],
              <String>['داخل الوردية', AppFormatters.money(snapshot.drawer!.cashIn)],
              <String>['خارج الوردية', AppFormatters.money(snapshot.drawer!.cashOut)],
              <String>['المتوقع في الدرج', AppFormatters.money(snapshot.drawer!.expected)],
              if (snapshot.drawer!.counted != null)
                <String>['المالي المعدود', AppFormatters.money(snapshot.drawer!.counted!)],
              if (snapshot.drawer!.difference != null)
                <String>['الفرق', AppFormatters.money(snapshot.drawer!.difference!)],
            ]),
          ],
        ],
      ),
    );

    return document.save();
  }

  /// صف عنوان القسم فوق جدوله، جوّه نفس الجدول.
  ///
  /// pdf 3.12 مفيهاش `KeepTogether`، والبديل الصح إن العنوان يبقى **صف في
  /// الجدول** ومعاه `repeat: true`: صف الجدول ما بيتقسمش على صفحتين،
  /// فالجدول ما يبدأش صفحة جديدة من غير عنوانه، والعنوان بيتكرر لو الجدول
  /// امتد لصفحة تانية. قبل كده كان عنوان منفصل، فوقع آخر صفحة والبيانات
  /// بدأت في اللي بعدها («أحدث الفواتير» و«المرتجعات»).
  static pw.TableRow? _titleRow(String? title, int columnCount) {
    if (title == null) return null;
    return pw.TableRow(
      repeat: true,
      children: <pw.Widget>[
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 8, bottom: 4),
          child: pw.Text(
            title,
            style: pw.TextStyle(fontSize: AppFontSize.f11_5, fontWeight: pw.FontWeight.bold),
          ),
        ),
        for (int i = 1; i < columnCount; i++) pw.SizedBox(),
      ],
    );
  }

  static pw.Widget _sectionTitle(String title) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 5),
        child: pw.Text(
          title,
          style: pw.TextStyle(fontSize: AppFontSize.f11_5, fontWeight: pw.FontWeight.bold),
        ),
      );

  static pw.Widget _table({
    String? title,
    required List<String> header,
    required List<List<String>> rows,
  }) {
    if (rows.isEmpty) {
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          if (title != null) _sectionTitle(title),
          pw.Text('لا توجد بيانات',
              style: const pw.TextStyle(fontSize: AppFontSize.f9, color: PdfColors.grey700)),
        ],
      );
    }
    final pw.TableRow? titleRow = _titleRow(title, header.length);
    return pw.Table(
      columnWidths: null,
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(width: 0.4, color: PdfColors.grey400),
        bottom: pw.BorderSide(width: 0.4, color: PdfColors.grey400),
      ),
      children: <pw.TableRow>[
        if (titleRow != null) titleRow,
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: <pw.Widget>[
            for (final String cell in header) _cell(cell, bold: true),
          ],
        ),
        for (final List<String> row in rows)
          pw.TableRow(
            children: <pw.Widget>[
              for (final String cell in row) _cell(cell),
            ],
          ),
      ],
    );
  }

  static pw.Widget _cell(String text, {bool bold = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        child: pw.Text(
          text,
          style: pw.TextStyle(
            fontSize: AppFontSize.f8_5,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      );

  static pw.Widget _keyValueTable(List<List<String>> rows, {String? title}) {
    return _table(
      title: title,
      header: const <String>['البند', 'القيمة'],
      rows: rows,
    );
  }

  /// صفوف جدول «طرق الدفع» في التصدير.
  ///
  /// بيستخدم [DashboardSnapshot.paymentSlices] — نفس اللي الشاشة بتعرضه:
  /// طرق الدفع الفعلية **زائد** شريحة «آجل» بقيمة `creditTotal`. قبل كده كان
  /// بيستخدم `payments` لوحدها، فصف الآجل كان بيختفي والنسبة تطلع 100% لنقدي.
  @visibleForTesting
  static List<List<String>> paymentRows(DashboardSnapshot snapshot) {
    final List<PaymentSlice> slices = snapshot.paymentSlices;
    final double total = slices.fold<double>(
        0, (double sum, PaymentSlice s) => sum + s.amount);
    return <List<String>>[
      for (final PaymentSlice slice in slices)
        <String>[
          slice.label,
          AppFormatters.money(slice.amount),
          total <= 0 ? '0%' : '${(slice.amount / total * 100).round()}%',
        ],
    ];
  }
}
