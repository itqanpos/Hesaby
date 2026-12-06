// lib/features/reports/data/repositories/reports_profit_queries.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;
import '../../domain/entities/financial_reports.dart';
import '../../domain/entities/profit_reports.dart';
import '../../domain/entities/report_period.dart';
import '../../domain/repositories/reports_repository.dart';
import 'reports_aggregates.dart';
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
      final List<Object> results = await Future.wait<Object>(<Future<Object>>[
        remoteDataSource.fetchSales(
          companyId: companyId,
          fromDate: period.fromDate,
          toDate: period.toDate,
        ),
        remoteDataSource.fetchReturns(
          companyId: companyId,
          fromDate: period.fromDate,
          toDate: period.toDate,
        ),
        remoteDataSource.fetchSaleCostMovements(
          companyId: companyId,
          fromDate: period.fromDate,
          toDate: period.toDate,
        ),
        remoteDataSource.fetchExpenses(
          companyId: companyId,
          fromDate: period.fromDate,
          toDate: period.toDate,
        ),
      ]);

      final List<Map<String, dynamic>> sales =
          (results[0] as List<Map<String, dynamic>>);
      final List<Map<String, dynamic>> returns =
          (results[1] as List<Map<String, dynamic>>);
      final List<Map<String, dynamic>> movements =
          (results[2] as List<Map<String, dynamic>>);
      final List<Map<String, dynamic>> expenseRows =
          (results[3] as List<Map<String, dynamic>>);

      double grossRevenue = 0;
      for (final Map<String, dynamic> row in sales) {
        if (reportAsString(row['status']) == 'confirmed') {
          grossRevenue += reportAsDouble(row['total']);
        }
      }

      double returnTotal = 0;
      for (final Map<String, dynamic> row in returns) {
        returnTotal += reportAsDouble(row['total']);
      }

      // Cost of goods sold, net of returns.
      // `movement_type` decides the sign of the contribution; the sign of
      // `quantity` is ignored (see reports_remote_datasource.dart).
      double cogs = 0;
      for (final Map<String, dynamic> row in movements) {
        final String type = reportAsString(row['movement_type']);
        final double qty = reportAsDouble(row['quantity']);
        final double cost = reportAsDouble(row['unit_cost']);
        final double absQty = qty < 0 ? -qty : qty;
        if (type == 'return_in') {
          cogs -= absQty * cost;
        } else {
          cogs += absQty * cost;
        }
      }

      double operatingExpenses = 0;
      for (final Map<String, dynamic> row in expenseRows) {
        operatingExpenses += reportAsDouble(row['amount']);
      }

      final double netRevenue = grossRevenue - returnTotal;
      final double grossProfit = netRevenue - cogs;

      return ProfitLossSummary(
        period: period,
        grossRevenue: grossRevenue,
        returnTotal: returnTotal,
        netRevenue: netRevenue,
        costOfGoodsSold: cogs,
        grossProfit: grossProfit,
        operatingExpenses: operatingExpenses,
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
      final List<String> saleIds =
          await remoteDataSource.fetchConfirmedSaleIds(
        companyId: companyId,
        fromDate: period.fromDate,
        toDate: period.toDate,
      );

      final List<Map<String, dynamic>> movements =
          await remoteDataSource.fetchSaleCostMovements(
        companyId: companyId,
        fromDate: period.fromDate,
        toDate: period.toDate,
      );

      if (saleIds.isEmpty && movements.isEmpty) {
        return ProductProfitReport.empty();
      }

      final Map<String, ProfitAgg> byProduct = <String, ProfitAgg>{};

      if (saleIds.isNotEmpty) {
        final List<Map<String, dynamic>> items =
            await remoteDataSource.fetchSaleItems(saleIds: saleIds);

        for (final Map<String, dynamic> row in items) {
          final String productId = reportAsString(row['product_id']);
          if (productId.isEmpty) continue;
          final double qty = reportAsDouble(row['quantity']);
          final double revenue = reportAsDouble(row['line_total']);
          final String saleId = reportAsString(row['sale_id']);
          byProduct
              .putIfAbsent(productId, () => ProfitAgg())
              .addSale(qty, revenue, saleId);
        }
      }

      for (final Map<String, dynamic> row in movements) {
        final String productId = reportAsString(row['product_id']);
        if (productId.isEmpty) continue;
        final String type = reportAsString(row['movement_type']);
        final double qty = reportAsDouble(row['quantity']);
        final double unitCost = reportAsDouble(row['unit_cost']);
        final double absQty = qty < 0 ? -qty : qty;
        final double signedCost = type == 'return_in'
            ? -(absQty * unitCost)
            : (absQty * unitCost);
        byProduct
            .putIfAbsent(productId, () => ProfitAgg())
            .addCost(signedCost);
      }

      final List<ProductProfit> items = <ProductProfit>[];
      double totalRevenue = 0;
      double totalCost = 0;
      int productsWithLoss = 0;

      byProduct.forEach((String pid, ProfitAgg agg) {
        final ProductProfit p = ProductProfit(
          productId: pid,
          productName: productNames[pid] ?? 'منتج محذوف',
          quantitySold: agg.quantity,
          revenue: agg.revenue,
          cost: agg.cost,
          invoiceCount: agg.saleIds.length,
        );
        items.add(p);
        totalRevenue += p.revenue;
        totalCost += p.cost;
        if (p.profit < 0) productsWithLoss++;
      });

      items.sort((ProductProfit a, ProductProfit b) =>
          b.profit.compareTo(a.profit));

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
