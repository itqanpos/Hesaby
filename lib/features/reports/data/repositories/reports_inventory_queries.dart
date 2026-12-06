// lib/features/reports/data/repositories/reports_inventory_queries.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;
import '../../domain/entities/inventory_reports.dart';
import '../../domain/repositories/reports_repository.dart';
import 'reports_aggregates.dart';
import 'reports_failure_mapping.dart';
import 'reports_queries_base.dart';
import 'reports_row_helpers.dart';

mixin InventoryReportQueries on ReportsQueriesBase implements ReportsRepository {
  // ---------------------------------------------------------------------------
  // Stock valuation
  // ---------------------------------------------------------------------------

  @override
  Future<StockValuationReport> getStockValuation({
    required String companyId,
    String? branchId,
    required Map<String, String> productNames,
    required Map<String, String> unitNames,
  }) async {
    try {
      final List<Map<String, dynamic>> rows =
          await remoteDataSource.fetchInventoryBalances(
        companyId: companyId,
        branchId: branchId,
      );

      if (rows.isEmpty) {
        return StockValuationReport.empty();
      }

      final Map<String, ValuationAgg> byProduct =
          <String, ValuationAgg>{};

      for (final Map<String, dynamic> row in rows) {
        final String productId = reportAsString(row['product_id']);
        if (productId.isEmpty) continue;
        final double qty = reportAsDouble(row['quantity_on_hand']);
        final double cost = reportAsDouble(row['average_cost']);
        byProduct
            .putIfAbsent(productId, () => ValuationAgg())
            .add(qty, cost * qty);
      }

      final List<StockValuationItem> items = byProduct.entries.map(
        (MapEntry<String, ValuationAgg> e) {
          final ValuationAgg agg = e.value;
          final double weightedCost =
              agg.quantity > 0 ? agg.costValue / agg.quantity : 0;
          return StockValuationItem(
            productId: e.key,
            productName: productNames[e.key] ?? 'منتج محذوف',
            quantityOnHand: agg.quantity,
            averageCost: weightedCost,
            totalValue: agg.costValue,
            unitName: unitNames[e.key],
          );
        },
      ).toList();

      items.sort((StockValuationItem a, StockValuationItem b) =>
          b.totalValue.compareTo(a.totalValue));

      double totalValue = 0;
      double totalQuantity = 0;
      for (final StockValuationItem it in items) {
        totalValue += it.totalValue;
        totalQuantity += it.quantityOnHand;
      }

      return StockValuationReport(
        items: items,
        totalValue: totalValue,
        totalQuantity: totalQuantity,
      );
    } on ReportException {
      rethrow;
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw mapReportPostgrest(error, stackTrace, operation: 'getStockValuation');
    } on supabase.AuthException catch (error, stackTrace) {
      throw mapReportAuth(error, stackTrace, operation: 'getStockValuation');
    } on Object catch (error, stackTrace) {
      throw mapReportUnknown(error, stackTrace, operation: 'getStockValuation');
    }
  }

  // ---------------------------------------------------------------------------
  // Low stock
  // ---------------------------------------------------------------------------

  @override
  Future<List<LowStockItem>> getLowStockItems({
    required String companyId,
    String? branchId,
    required Map<String, String> productNames,
    required Map<String, String> unitNames,
  }) async {
    try {
      final List<Object> results = await Future.wait<Object>(<Future<Object>>[
        remoteDataSource.fetchProductsWithMinStock(companyId: companyId),
        remoteDataSource.fetchInventoryBalances(
          companyId: companyId,
          branchId: branchId,
        ),
      ]);

      final List<Map<String, dynamic>> products =
          (results[0] as List<Map<String, dynamic>>);
      final List<Map<String, dynamic>> balances =
          (results[1] as List<Map<String, dynamic>>);

      final Map<String, double> quantityByProduct = <String, double>{};
      for (final Map<String, dynamic> row in balances) {
        final String pid = reportAsString(row['product_id']);
        if (pid.isEmpty) continue;
        quantityByProduct[pid] =
            (quantityByProduct[pid] ?? 0) + reportAsDouble(row['quantity_on_hand']);
      }

      final List<LowStockItem> items = <LowStockItem>[];
      for (final Map<String, dynamic> p in products) {
        final String pid = reportAsString(p['id']);
        if (pid.isEmpty) continue;
        final double minStock = reportAsDouble(p['min_stock']);
        if (minStock <= 0) continue;

        final double onHand = quantityByProduct[pid] ?? 0;
        if (onHand > minStock) continue;

        final String rawName = reportAsString(p['name']);
        items.add(
          LowStockItem(
            productId: pid,
            productName: productNames[pid] ??
                (rawName.isNotEmpty ? rawName : 'منتج محذوف'),
            quantityOnHand: onHand,
            minStock: minStock,
            unitName: unitNames[pid],
          ),
        );
      }

      items.sort((LowStockItem a, LowStockItem b) =>
          b.deficit.compareTo(a.deficit));

      return items;
    } on ReportException {
      rethrow;
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw mapReportPostgrest(error, stackTrace, operation: 'getLowStockItems');
    } on supabase.AuthException catch (error, stackTrace) {
      throw mapReportAuth(error, stackTrace, operation: 'getLowStockItems');
    } on Object catch (error, stackTrace) {
      throw mapReportUnknown(error, stackTrace, operation: 'getLowStockItems');
    }
  }

  // ---------------------------------------------------------------------------
  // Dead stock
  // ---------------------------------------------------------------------------

  @override
  Future<List<DeadStockItem>> getDeadStockItems({
    required String companyId,
    String? branchId,
    required DeadStockWindow window,
    required Map<String, String> productNames,
    required Map<String, String> unitNames,
  }) async {
    try {
      final List<Map<String, dynamic>> balances =
          await remoteDataSource.fetchInventoryBalances(
        companyId: companyId,
        branchId: branchId,
      );

      if (balances.isEmpty) {
        return const <DeadStockItem>[];
      }

      final Map<String, ValuationAgg> byProduct =
          <String, ValuationAgg>{};
      for (final Map<String, dynamic> row in balances) {
        final String pid = reportAsString(row['product_id']);
        if (pid.isEmpty) continue;
        final double qty = reportAsDouble(row['quantity_on_hand']);
        final double cost = reportAsDouble(row['average_cost']);
        byProduct
            .putIfAbsent(pid, () => ValuationAgg())
            .add(qty, cost * qty);
      }

      final Map<String, DateTime> lastSold =
          await remoteDataSource.fetchLastSoldDateByProduct(
        companyId: companyId,
        productIds: byProduct.keys.toList(growable: false),
      );

      final DateTime cutoff = window.cutoff;

      final List<DeadStockItem> items = <DeadStockItem>[];
      byProduct.forEach((String pid, ValuationAgg agg) {
        final DateTime? last = lastSold[pid];
        final bool dead = last == null || last.isBefore(cutoff);
        if (!dead) return;

        items.add(
          DeadStockItem(
            productId: pid,
            productName: productNames[pid] ?? 'منتج محذوف',
            quantityOnHand: agg.quantity,
            stockValue: agg.costValue,
            lastSoldAt: last,
            unitName: unitNames[pid],
          ),
        );
      });

      items.sort((DeadStockItem a, DeadStockItem b) =>
          b.stockValue.compareTo(a.stockValue));

      return items;
    } on ReportException {
      rethrow;
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw mapReportPostgrest(error, stackTrace, operation: 'getDeadStockItems');
    } on supabase.AuthException catch (error, stackTrace) {
      throw mapReportAuth(error, stackTrace, operation: 'getDeadStockItems');
    } on Object catch (error, stackTrace) {
      throw mapReportUnknown(error, stackTrace, operation: 'getDeadStockItems');
    }
  }
}
