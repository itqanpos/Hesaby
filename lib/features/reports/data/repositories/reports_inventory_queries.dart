// lib/features/reports/data/repositories/reports_inventory_queries.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;
import '../../domain/entities/inventory_reports.dart';
import '../../domain/repositories/reports_repository.dart';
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
          await remoteDataSource.reportStockValuation(
        companyId: companyId,
        branchId: branchId,
      );

      if (rows.isEmpty) {
        return const StockValuationReport(
          items: <StockValuationItem>[],
          totalValue: 0,
          totalQuantity: 0,
        );
      }

      double totalValue = 0;
      double totalQuantity = 0;
      final List<StockValuationItem> items = <StockValuationItem>[];
      for (final Map<String, dynamic> row in rows) {
        final String pid = reportAsString(row['product_id']);
        if (pid.isEmpty) continue;
        final double qty = reportAsDouble(row['quantity_on_hand']);
        final double cost = reportAsDouble(row['average_cost']);
        final double value = row['total_value'] == null
            ? qty * cost
            : reportAsDouble(row['total_value']);
        totalQuantity += qty;
        totalValue += value;

        final String name = productNames[pid] ?? '';
        items.add(
          StockValuationItem(
            productId: pid,
            productName: name.isNotEmpty ? name : 'منتج محذوف',
            quantityOnHand: qty,
            warehouseQty: reportAsDouble(row['warehouse_qty']),
            custodyQty: reportAsDouble(row['custody_qty']),
            averageCost: cost,
            totalValue: value,
            unitName: unitNames[pid],
          ),
        );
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
      final List<Map<String, dynamic>> rows =
          await remoteDataSource.reportLowStock(
        companyId: companyId,
        branchId: branchId,
      );

      final List<LowStockItem> items = <LowStockItem>[];
      for (final Map<String, dynamic> row in rows) {
        final String pid = reportAsString(row['product_id']);
        if (pid.isEmpty) continue;
        final String fallbackName = reportAsString(row['product_name']);
        final String name = productNames[pid] ?? fallbackName;
        final double minStock = reportAsDouble(row['min_stock']);
        // الصنف اللي مالوش حد أدنى (null أو صفر) مش «مخزون منخفض»: مفيش حد
        // اتعداه. الدالة على السيرفر بترجّعه لأنه رصيده صفر، فالفلتر هنا
        // عشان التقرير والعدّاد في اللوحة يقولا حاجة لها معنى.
        if (minStock <= 0) continue;
        items.add(
          LowStockItem(
            productId: pid,
            productName: name.isNotEmpty ? name : 'منتج محذوف',
            quantityOnHand: reportAsDouble(row['quantity_on_hand']),
            minStock: minStock,
            unitName: unitNames[pid],
          ),
        );
      }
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
      final DateTime cutoff =
          DateTime.now().toUtc().subtract(Duration(days: window.days));
      final List<Map<String, dynamic>> rows =
          await remoteDataSource.reportDeadStock(
        companyId: companyId,
        branchId: branchId,
        cutoff: cutoff,
      );

      final List<DeadStockItem> items = <DeadStockItem>[];
      for (final Map<String, dynamic> row in rows) {
        final String pid = reportAsString(row['product_id']);
        if (pid.isEmpty) continue;
        final String name = productNames[pid] ?? '';
        final String? lastSoldRaw = row['last_sold_at'] is String
            ? row['last_sold_at'] as String
            : null;
        items.add(
          DeadStockItem(
            productId: pid,
            productName: name.isNotEmpty ? name : 'منتج محذوف',
            quantityOnHand: reportAsDouble(row['quantity_on_hand']),
            stockValue: reportAsDouble(row['stock_value']),
            lastSoldAt:
                lastSoldRaw == null ? null : DateTime.tryParse(lastSoldRaw),
            unitName: unitNames[pid],
          ),
        );
      }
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
