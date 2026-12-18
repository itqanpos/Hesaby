// lib/features/reports/data/repositories/reports_financial_queries.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;
import '../../domain/entities/financial_reports.dart';
import '../../domain/entities/report_period.dart';
import '../../domain/repositories/reports_repository.dart';
import 'reports_failure_mapping.dart';
import 'reports_queries_base.dart';
import 'reports_row_helpers.dart';

mixin FinancialReportQueries on ReportsQueriesBase implements ReportsRepository {
  // ---------------------------------------------------------------------------
  // Receivables
  // ---------------------------------------------------------------------------

    @override
  Future<ReceivablesReport> getReceivables({
    required String companyId,
  }) async {
    try {
      final List<Map<String, dynamic>> rows =
          await remoteDataSource.reportReceivables(companyId: companyId);

      if (rows.isEmpty) {
        return ReceivablesReport.empty();
      }

      double totalBalance = 0;
      final List<ReceivableItem> items = <ReceivableItem>[];
      for (final Map<String, dynamic> row in rows) {
        final String cid = reportAsString(row['customer_id']);
        if (cid.isEmpty) continue;
        final double balance = reportAsDouble(row['balance']);
        if (balance <= 0) continue;
        totalBalance += balance;

        final String name = reportAsString(row['customer_name']);
        final String phoneRaw = reportAsString(row['phone']).trim();
        items.add(
          ReceivableItem(
            customerId: cid,
            customerName: name.isNotEmpty ? name : 'عميل محذوف',
            balance: balance,
            phone: phoneRaw.isEmpty ? null : phoneRaw,
          ),
        );
      }

      return ReceivablesReport(
        items: items,
        totalBalance: totalBalance,
        customerCount: items.length,
      );
    } on ReportException {
      rethrow;
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw mapReportPostgrest(error, stackTrace, operation: 'getReceivables');
    } on supabase.AuthException catch (error, stackTrace) {
      throw mapReportAuth(error, stackTrace, operation: 'getReceivables');
    } on Object catch (error, stackTrace) {
      throw mapReportUnknown(error, stackTrace, operation: 'getReceivables');
    }
  }


  // ---------------------------------------------------------------------------
  // Payables
  // ---------------------------------------------------------------------------

    @override
  Future<PayablesReport> getPayables({
    required String companyId,
    required ReportPeriod period,
    required Map<String, String> supplierNames,
  }) async {
    try {
      final List<Map<String, dynamic>> rows =
          await remoteDataSource.reportPayables(
        companyId: companyId,
        fromDate: period.fromDate,
        toDate: period.toDate,
      );

      if (rows.isEmpty) {
        return PayablesReport.empty(period);
      }

      double totalPurchases = 0;
      double totalPaid = 0;
      double totalReturned = 0;
      double totalDue = 0;
      final List<PayableItem> items = <PayableItem>[];
      for (final Map<String, dynamic> row in rows) {
        final String sid = reportAsString(row['supplier_id']);
        if (sid.isEmpty) continue;
        final double purchases = reportAsDouble(row['total_purchases']);
        final double paid = reportAsDouble(row['total_paid']);
        // `total_returned` عمود جديد في `report_payables`. لو النسخة القديمة
        // من الدالة لسه على السيرفر بيرجع null، وده بيتقرا صفر.
        final double returned = reportAsDouble(row['total_returned']);
        final double due = reportAsDouble(row['total_due']);
        totalPurchases += purchases;
        totalPaid += paid;
        totalReturned += returned;
        totalDue += due;

        final String name = supplierNames[sid] ?? '';
        items.add(
          PayableItem(
            supplierId: sid,
            supplierName: name.isNotEmpty ? name : 'مورد محذوف',
            invoiceCount: (row['invoice_count'] as num?)?.toInt() ?? 0,
            totalPurchases: purchases,
            totalPaid: paid,
            totalReturned: returned,
            totalDue: due,
          ),
        );
      }

      return PayablesReport(
        period: period,
        items: items,
        totalPurchases: totalPurchases,
        totalPaid: totalPaid,
        totalReturned: totalReturned,
        totalDue: totalDue,
      );
    } on ReportException {
      rethrow;
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw mapReportPostgrest(error, stackTrace, operation: 'getPayables');
    } on supabase.AuthException catch (error, stackTrace) {
      throw mapReportAuth(error, stackTrace, operation: 'getPayables');
    } on Object catch (error, stackTrace) {
      throw mapReportUnknown(error, stackTrace, operation: 'getPayables');
    }
  }

}
