// lib/features/reports/data/repositories/reports_financial_queries.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;
import '../../domain/entities/financial_reports.dart';
import '../../domain/entities/report_period.dart';
import '../../domain/repositories/reports_repository.dart';
import 'reports_aggregates.dart';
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
          await remoteDataSource.fetchCustomersWithBalance(
        companyId: companyId,
      );

      if (rows.isEmpty) {
        return ReceivablesReport.empty();
      }

      double totalBalance = 0;
      final List<ReceivableItem> items = <ReceivableItem>[];
      for (final Map<String, dynamic> row in rows) {
        final String cid = reportAsString(row['id']);
        if (cid.isEmpty) continue;
        final double balance = reportAsDouble(row['balance']);
        if (balance <= 0) continue;
        totalBalance += balance;

        final String? phone = row['phone'] is String
            ? (row['phone'] as String).trim()
            : null;

        items.add(
          ReceivableItem(
            customerId: cid,
            customerName: reportAsString(row['name']).isNotEmpty
                ? reportAsString(row['name'])
                : 'عميل محذوف',
            balance: balance,
            phone: (phone == null || phone.isEmpty) ? null : phone,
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
      // Fetch purchases AND standalone supplier payments in parallel.
      //
      // NOTE: `purchases` does NOT have a `paid_amount` column. Every
      // payment (whether tied to a purchase via `purchase_id` or
      // standalone) lives in `supplier_payments`. The invoice count comes
      // from `purchases`; the paid amount comes from `supplier_payments`.
      final List<Object> results = await Future.wait<Object>(<Future<Object>>[
        remoteDataSource.fetchPurchases(
          companyId: companyId,
          fromDate: period.fromDate,
          toDate: period.toDate,
        ),
        remoteDataSource.fetchSupplierPayments(
          companyId: companyId,
          fromDate: period.fromDate,
          toDate: period.toDate,
        ),
      ]);

      final List<Map<String, dynamic>> rows =
          (results[0] as List<Map<String, dynamic>>);
      final List<Map<String, dynamic>> payments =
          (results[1] as List<Map<String, dynamic>>);

      if (rows.isEmpty && payments.isEmpty) {
        return PayablesReport.empty(period);
      }

      final Map<String, SupplierAgg> bySupplier =
          <String, SupplierAgg>{};

      // Purchases: bump invoice count + add total.
      // Paid = 0 here; payment rows add the money separately.
      for (final Map<String, dynamic> row in rows) {
        final String? sid = row['supplier_id'] is String
            ? row['supplier_id'] as String
            : null;
        if (sid == null || sid.isEmpty) continue;

        bySupplier
            .putIfAbsent(sid, () => SupplierAgg())
            .add(reportAsDouble(row['total']), 0);
      }

      // Payments: only add to the paid bucket.
      for (final Map<String, dynamic> row in payments) {
        final String? sid = row['supplier_id'] is String
            ? row['supplier_id'] as String
            : null;
        if (sid == null || sid.isEmpty) continue;
        final double amount = reportAsDouble(row['amount']);
        bySupplier
            .putIfAbsent(sid, () => SupplierAgg())
            .addStandalonePayment(amount);
      }

      final List<PayableItem> items = bySupplier.entries.map(
        (MapEntry<String, SupplierAgg> e) {
          return PayableItem(
            supplierId: e.key,
            supplierName: supplierNames[e.key] ?? 'مورد محذوف',
            invoiceCount: e.value.count,
            totalPurchases: e.value.purchases,
            totalPaid: e.value.paid,
            totalDue: e.value.purchases - e.value.paid,
          );
        },
      ).toList();

      items.sort((PayableItem a, PayableItem b) =>
          b.totalDue.compareTo(a.totalDue));

      double totalPurchases = 0;
      double totalPaid = 0;
      for (final PayableItem it in items) {
        totalPurchases += it.totalPurchases;
        totalPaid += it.totalPaid;
      }

      return PayablesReport(
        period: period,
        items: items,
        totalPurchases: totalPurchases,
        totalPaid: totalPaid,
        totalDue: totalPurchases - totalPaid,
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
