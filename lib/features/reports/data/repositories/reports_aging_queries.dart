// lib/features/reports/data/repositories/reports_aging_queries.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;
import '../../domain/entities/aging_reports.dart';
import '../../domain/repositories/reports_repository.dart';
import 'reports_aggregates.dart';
import 'reports_failure_mapping.dart';
import 'reports_queries_base.dart';
import 'reports_row_helpers.dart';

mixin AgingReportQueries on ReportsQueriesBase implements ReportsRepository {
  // ---------------------------------------------------------------------------
  // Customer aging
  // ---------------------------------------------------------------------------

  @override
  Future<AgingReport> getCustomerAging({
    required String companyId,
  }) async {
    try {
      final List<Map<String, dynamic>> customerRows =
          await remoteDataSource.fetchCustomersWithBalance(
        companyId: companyId,
      );

      if (customerRows.isEmpty) {
        return AgingReport.empty();
      }

      final Map<String, AgingCustomer> customers =
          <String, AgingCustomer>{};
      for (final Map<String, dynamic> row in customerRows) {
        final String id = reportAsString(row['id']);
        if (id.isEmpty) continue;
        customers[id] = AgingCustomer(
          id: id,
          name: reportAsString(row['name']),
          phone: reportAsNullableString(row['phone']),
          balance: reportAsDouble(row['balance']),
        );
      }

      if (customers.isEmpty) {
        return AgingReport.empty();
      }

      final List<Map<String, dynamic>> saleRows =
          await remoteDataSource.fetchConfirmedSalesForCustomers(
        companyId: companyId,
        customerIds: customers.keys.toList(growable: false),
      );

      final Map<String, List<AgingSale>> salesByCustomer =
          <String, List<AgingSale>>{};
      for (final Map<String, dynamic> row in saleRows) {
        final String? cid = reportAsNullableString(row['customer_id']);
        if (cid == null) continue;
        salesByCustomer
            .putIfAbsent(cid, () => <AgingSale>[])
            .add(
              AgingSale(
                date: reportAsDate(row['sale_date']),
                total: reportAsDouble(row['total']),
              ),
            );
      }
      for (final List<AgingSale> list in salesByCustomer.values) {
        list.sort((AgingSale a, AgingSale b) => a.date.compareTo(b.date));
      }

      final DateTime now = DateTime.now().toUtc();
      final List<CustomerAgingRow> rows = <CustomerAgingRow>[];

      for (final AgingCustomer customer in customers.values) {
        final List<AgingSale> sales =
            salesByCustomer[customer.id] ?? const <AgingSale>[];

        double remaining = customer.balance;
        double b0to30 = 0;
        double b31to60 = 0;
        double b61to90 = 0;
        double b90plus = 0;

        for (final AgingSale sale in sales) {
          if (remaining <= 0) break;
          final double allocated =
              remaining < sale.total ? remaining : sale.total;
          remaining -= allocated;

          final int days = now.difference(sale.date).inDays;
          if (days <= 30) {
            b0to30 += allocated;
          } else if (days <= 60) {
            b31to60 += allocated;
          } else if (days <= 90) {
            b61to90 += allocated;
          } else {
            b90plus += allocated;
          }
        }

        if (remaining > 0) {
          b90plus += remaining;
        }

        rows.add(
          CustomerAgingRow(
            customerId: customer.id,
            customerName:
                customer.name.isEmpty ? 'عميل محذوف' : customer.name,
            phone: customer.phone,
            balance: customer.balance,
            buckets: AgingBuckets(
              days0to30: b0to30,
              days31to60: b31to60,
              days61to90: b61to90,
              days90plus: b90plus,
            ),
          ),
        );
      }

      rows.sort((CustomerAgingRow a, CustomerAgingRow b) =>
          b.balance.compareTo(a.balance));

      double t0to30 = 0;
      double t31to60 = 0;
      double t61to90 = 0;
      double t90plus = 0;
      for (final CustomerAgingRow r in rows) {
        t0to30 += r.buckets.days0to30;
        t31to60 += r.buckets.days31to60;
        t61to90 += r.buckets.days61to90;
        t90plus += r.buckets.days90plus;
      }

      return AgingReport(
        rows: rows,
        totals: AgingBuckets(
          days0to30: t0to30,
          days31to60: t31to60,
          days61to90: t61to90,
          days90plus: t90plus,
        ),
        customerCount: rows.length,
      );
    } on ReportException {
      rethrow;
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw mapReportPostgrest(error, stackTrace, operation: 'getCustomerAging');
    } on supabase.AuthException catch (error, stackTrace) {
      throw mapReportAuth(error, stackTrace, operation: 'getCustomerAging');
    } on Object catch (error, stackTrace) {
      throw mapReportUnknown(error, stackTrace, operation: 'getCustomerAging');
    }
  }

  // ---------------------------------------------------------------------------
  // Supplier aging
  // ---------------------------------------------------------------------------

  @override
  Future<SupplierAgingReport> getSupplierAging({
    required String companyId,
  }) async {
    try {
      final List<Map<String, dynamic>> supplierRows =
          await remoteDataSource.fetchAllSuppliers(companyId: companyId);

      if (supplierRows.isEmpty) {
        return SupplierAgingReport.empty();
      }

      final Map<String, AgingSupplier> suppliers =
          <String, AgingSupplier>{};
      for (final Map<String, dynamic> row in supplierRows) {
        final String id = reportAsString(row['id']);
        if (id.isEmpty) continue;
        suppliers[id] = AgingSupplier(
          id: id,
          name: reportAsString(row['name']),
          phone: reportAsNullableString(row['phone']),
        );
      }

      if (suppliers.isEmpty) {
        return SupplierAgingReport.empty();
      }

      final List<String> ids = suppliers.keys.toList(growable: false);

      final List<Object> results = await Future.wait<Object>(<Future<Object>>[
        remoteDataSource.fetchConfirmedPurchasesForSuppliers(
          companyId: companyId,
          supplierIds: ids,
        ),
        remoteDataSource.fetchPaymentsForSuppliers(
          companyId: companyId,
          supplierIds: ids,
        ),
      ]);

      final List<Map<String, dynamic>> purchases =
          (results[0] as List<Map<String, dynamic>>);
      final List<Map<String, dynamic>> payments =
          (results[1] as List<Map<String, dynamic>>);

      final Map<String, List<AgingSale>> purchasesBySupplier =
          <String, List<AgingSale>>{};
      for (final Map<String, dynamic> row in purchases) {
        final String? sid = reportAsNullableString(row['supplier_id']);
        if (sid == null) continue;
        purchasesBySupplier
            .putIfAbsent(sid, () => <AgingSale>[])
            .add(
              AgingSale(
                date: reportAsDate(row['purchase_date']),
                total: reportAsDouble(row['total']),
              ),
            );
      }
      for (final List<AgingSale> list in purchasesBySupplier.values) {
        list.sort((AgingSale a, AgingSale b) => a.date.compareTo(b.date));
      }

      final Map<String, double> totalPaidBySupplier = <String, double>{};
      for (final Map<String, dynamic> row in payments) {
        final String? sid = reportAsNullableString(row['supplier_id']);
        if (sid == null) continue;
        totalPaidBySupplier[sid] =
            (totalPaidBySupplier[sid] ?? 0) + reportAsDouble(row['amount']);
      }

      final DateTime now = DateTime.now().toUtc();
      final List<SupplierAgingRow> rows = <SupplierAgingRow>[];

      for (final AgingSupplier supplier in suppliers.values) {
        final List<AgingSale> list =
            purchasesBySupplier[supplier.id] ?? const <AgingSale>[];
        double totalPurchased = 0;
        for (final AgingSale s in list) {
          totalPurchased += s.total;
        }
        final double totalPaid = totalPaidBySupplier[supplier.id] ?? 0;
        double remaining = totalPurchased - totalPaid;

        if (remaining <= 0 || list.isEmpty) {
          continue;
        }

        double b0to30 = 0;
        double b31to60 = 0;
        double b61to90 = 0;
        double b90plus = 0;

        for (final AgingSale sale in list) {
          if (remaining <= 0) break;
          final double allocated =
              remaining < sale.total ? remaining : sale.total;
          remaining -= allocated;

          final int days = now.difference(sale.date).inDays;
          if (days <= 30) {
            b0to30 += allocated;
          } else if (days <= 60) {
            b31to60 += allocated;
          } else if (days <= 90) {
            b61to90 += allocated;
          } else {
            b90plus += allocated;
          }
        }

        if (remaining > 0) {
          b90plus += remaining;
        }

        final double balance = b0to30 + b31to60 + b61to90 + b90plus;

        rows.add(
          SupplierAgingRow(
            supplierId: supplier.id,
            supplierName:
                supplier.name.isEmpty ? 'مورد محذوف' : supplier.name,
            phone: supplier.phone,
            balance: balance,
            buckets: AgingBuckets(
              days0to30: b0to30,
              days31to60: b31to60,
              days61to90: b61to90,
              days90plus: b90plus,
            ),
          ),
        );
      }

      rows.sort((SupplierAgingRow a, SupplierAgingRow b) =>
          b.balance.compareTo(a.balance));

      double t0to30 = 0;
      double t31to60 = 0;
      double t61to90 = 0;
      double t90plus = 0;
      for (final SupplierAgingRow r in rows) {
        t0to30 += r.buckets.days0to30;
        t31to60 += r.buckets.days31to60;
        t61to90 += r.buckets.days61to90;
        t90plus += r.buckets.days90plus;
      }

      return SupplierAgingReport(
        rows: rows,
        totals: AgingBuckets(
          days0to30: t0to30,
          days31to60: t31to60,
          days61to90: t61to90,
          days90plus: t90plus,
        ),
        supplierCount: rows.length,
      );
    } on ReportException {
      rethrow;
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw mapReportPostgrest(error, stackTrace, operation: 'getSupplierAging');
    } on supabase.AuthException catch (error, stackTrace) {
      throw mapReportAuth(error, stackTrace, operation: 'getSupplierAging');
    } on Object catch (error, stackTrace) {
      throw mapReportUnknown(error, stackTrace, operation: 'getSupplierAging');
    }
  }
}
