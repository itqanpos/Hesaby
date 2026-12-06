// lib/features/admin/data/services/admin_report_csv.dart

import 'package:intl/intl.dart' hide TextDirection;

import '../models/admin_report_rows.dart';

/// Builds the CSV bodies the admin reports copy to the clipboard.
///
/// Pure functions on purpose: the tab used to build these strings inline, so
/// escaping and date formatting could only be checked by opening the screen.
String companiesCsv(List<AdminCompanyReportRow> rows) {
  final StringBuffer buffer = StringBuffer();
  buffer.writeln('اسم الشركة,الهاتف,الحالة,حالة الاشتراك,تاريخ التسجيل');
  for (final AdminCompanyReportRow row in rows) {
    buffer.writeln(
      '${escapeCsv(row.name)},${escapeCsv(row.phone)},'
      '${row.isActive ? "نشطة" : "موقوفة"},'
      '${escapeCsv(row.subscriptionStatus)},${formatReportDate(row.createdAt)}',
    );
  }
  return buffer.toString();
}

String revenueCsv(List<AdminRevenueReportRow> rows) {
  final StringBuffer buffer = StringBuffer();
  // No "الخطة" column: subscription_payments has no plan column, so it would
  // be empty on every row. The plan sold is inside the note.
  buffer.writeln('التاريخ,الشركة,المبلغ,ملاحظات');
  for (final AdminRevenueReportRow row in rows) {
    buffer.writeln(
      '${formatReportDate(row.paidAt)},${escapeCsv(row.companyName)},'
      '${formatReportAmount(row.amount)},${escapeCsv(row.notes)}',
    );
  }
  return buffer.toString();
}

String usersCsv(List<AdminUserReportRow> rows) {
  final StringBuffer buffer = StringBuffer();
  buffer.writeln('الاسم,البريد الإلكتروني,أدمن منصة,تاريخ التسجيل,حالة الحساب');
  for (final AdminUserReportRow row in rows) {
    buffer.writeln(
      '${escapeCsv(row.fullName)},${escapeCsv(row.email)},'
      '${row.isPlatformAdmin ? "نعم" : "لا"},'
      '${formatReportDate(row.createdAt)},'
      '${row.isBanned ? "محظور" : "نشط"}',
    );
  }
  return buffer.toString();
}

/// Quotes a value when it contains a comma, a quote or a newline, which is
/// what keeps a company named `أحمد, محمد` in one column in Excel.
String escapeCsv(Object? value) {
  if (value == null) return '';
  final String text = value.toString();
  if (text.contains(',') || text.contains('"') || text.contains('\n')) {
    return '"${text.replaceAll('"', '""')}"';
  }
  return text;
}

/// `yyyy/MM/dd HH:mm` in local time, blank when there is no date.
String formatReportDate(DateTime? value) {
  if (value == null) return '';
  return DateFormat('yyyy/MM/dd HH:mm').format(value);
}

/// Amount without a trailing `.0`, so a whole pound prints as `150`.
String formatReportAmount(double? value) {
  if (value == null) return '0';
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  return value.toString();
}
