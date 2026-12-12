// lib/features/reports/data/repositories/reports_profit_queries.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;
import '../../domain/entities/financial_reports.dart';
import '../../domain/entities/profit_reports.dart';
import '../../domain/entities/report_period.dart';
import '../../domain/repositories/reports_repository.dart';
import 'reports_failure_mapping.dart';
import 'reports_queries_base.dart';
import 'reports_row_helpers.dart';

mixin ProfitReportQueries on ReportsQueriesBase implements ReportsRepository {
  // ---------------------------------------------------------------------------
  // Profit & Loss
  // ---------------------------------------------------------------------------

    @override
  Future<ProfitLossSummary> getProfitLoss({
    required String companyId,
    required ReportPeriod period,
  }) async {
    try {
      // One row, aggregated inside the database. This used to read every
      // sale, return, movement and expense row into the app and sum them,
      // bounded by a 5,000-row safety cap: past that the totals shrank
      // without any warning.
      final List<Map<String, dynamic>> rows =
          await remoteDataSource.reportProfitLoss(
        companyId: companyId,
        fromDate: period.fromDate,
        toDate: period.toDate,
      );

      if (rows.isEmpty) {
        return ProfitLossSummary.empty(period);
      }

      final Map<String, dynamic> row = rows.first;
      return ProfitLossSummary(
        period: period,
        grossRevenue: reportAsDouble(row['gross_revenue']),
        returnTotal: reportAsDouble(row['return_total']),
        netRevenue: reportAsDouble(row['net_revenue']),
        costOfGoodsSold: reportAsDouble(row['cost_of_goods_sold']),
        grossProfit: reportAsDouble(row['gross_profit']),
        operatingExpenses: reportAsDouble(row['operating_expenses']),
        salariesExpense: reportAsDouble(row['salaries_expense']),
      );
    } on ReportException {
      rethrow;
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw mapReportPostgrest(error, stackTrace, operation: 'getProfitLoss');
    } on supabase.AuthException catch (error, stackTrace) {
      throw mapReportAuth(error, stackTrace, operation: 'getProfitLoss');
    } on Object catch (error, stackTrace) {
      throw mapReportUnknown(error, stackTrace, operation: 'getProfitLoss');
    }
  }


  // ---------------------------------------------------------------------------
  // Per-product profit
  // ---------------------------------------------------------------------------

    @override
  Future<ProductProfitReport> getProductProfit({
    required String companyId,
    required ReportPeriod period,
    required Map<String, String> productNames,
  }) async {
    try {
      final List<Map<String, dynamic>> rows =
          await remoteDataSource.reportProductProfit(
        companyId: companyId,
        fromDate: period.fromDate,
        toDate: period.toDate,
      );

      if (rows.isEmpty) {
        return ProductProfitReport.empty();
      }

      double totalRevenue = 0;
      double totalCost = 0;
      int productsWithLoss = 0;
      final List<ProductProfit> items = <ProductProfit>[];
      for (final Map<String, dynamic> row in rows) {
        final String pid = reportAsString(row['product_id']);
        if (pid.isEmpty) continue;
        final double revenue = reportAsDouble(row['revenue']);
        final double cost = reportAsDouble(row['cost']);
        final double profit = row['profit'] == null
            ? revenue - cost
            : reportAsDouble(row['profit']);
        totalRevenue += revenue;
        totalCost += cost;
        if (profit < 0) productsWithLoss++;

        final String name = productNames[pid] ?? '';
        items.add(
          ProductProfit(
            productId: pid,
            productName: name.isNotEmpty ? name : 'منتج محذوف',
            quantitySold: reportAsDouble(row['quantity_sold']),
            revenue: revenue,
            cost: cost,
            invoiceCount:
                (row['invoice_count'] as num?)?.toInt() ?? 0,
          ),
        );
      }

      return ProductProfitReport(
        items: items,
        totalRevenue: totalRevenue,
        totalCost: totalCost,
        productsWithLoss: productsWithLoss,
      );
    } on ReportException {
      rethrow;
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw mapReportPostgrest(error, stackTrace, operation: 'getProductProfit');
    } on supabase.AuthException catch (error, stackTrace) {
      throw mapReportAuth(error, stackTrace, operation: 'getProductProfit');
    } on Object catch (error, stackTrace) {
      throw mapReportUnknown(error, stackTrace, operation: 'getProductProfit');
    }
  }

}
