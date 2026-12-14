// lib/features/dashboard/data/services/dashboard_pdf_builder.dart

import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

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
                    style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 3),
                pw.Text(
                  '$companyName · $branchLabel · $cashierLabel',
                  style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'تاريخ التصدير: ${AppFormatters.dateTime(DateTime.now())}',
                  style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                ),
              ],
            ),
          ),
          _sectionTitle('المؤشرات'),
          _keyValueTable(<List<String>>[
            <String>['مبيعات الفترة', AppFormatters.money(snapshot.salesTotal)],
            <String>['فواتير الفترة', '${snapshot.invoiceCount}'],
            <String>[
              'نقدية الدرج',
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
          pw.SizedBox(height: 12),
          _sectionTitle('مبيعات آخر ٧ أيام'),
          _table(
            header: <String>['اليوم', 'الإجمالي'],
            rows: <List<String>>[
              for (final DailySalesPoint point in snapshot.daily)
                <String>[
                  '${AppFormatters.dayName(point.day)} ${AppFormatters.date(point.day)}',
                  AppFormatters.money(point.total),
                ],
            ],
          ),
          pw.SizedBox(height: 12),
          _sectionTitle('طرق الدفع'),
          _table(
            header: <String>['الطريقة', 'المبلغ', 'النسبة'],
            rows: paymentRows(snapshot),
          ),
          pw.SizedBox(height: 12),
          _sectionTitle('أفضل الأصناف بالإيراد'),
          _table(
            header: <String>['الصنف', 'الإيراد'],
            rows: <List<String>>[
              for (final TopProductRow product in snapshot.topProducts)
                <String>[product.name, AppFormatters.money(product.revenue)],
            ],
          ),
          pw.SizedBox(height: 12),
          _sectionTitle('أحدث الفواتير'),
          _table(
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
            pw.SizedBox(height: 12),
            _sectionTitle('ملخص الوردية'),
            _keyValueTable(<List<String>>[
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

  static pw.Widget _sectionTitle(String title) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 5),
        child: pw.Text(
          title,
          style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold),
        ),
      );

  static pw.Widget _table({
    required List<String> header,
    required List<List<String>> rows,
  }) {
    if (rows.isEmpty) {
      return pw.Text('لا توجد بيانات', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700));
    }
    return pw.TableHelper.fromTextArray(
      headers: header,
      data: rows,
      headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
      cellStyle: const pw.TextStyle(fontSize: 8.5),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      cellAlignment: pw.Alignment.centerRight,
      headerAlignment: pw.Alignment.centerRight,
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
    );
  }

  static pw.Widget _keyValueTable(List<List<String>> rows) {
    return pw.TableHelper.fromTextArray(
      headers: const <String>['البند', 'القيمة'],
      data: rows,
      headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
      cellStyle: const pw.TextStyle(fontSize: 8.5),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      cellAlignment: pw.Alignment.centerRight,
      headerAlignment: pw.Alignment.centerRight,
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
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
