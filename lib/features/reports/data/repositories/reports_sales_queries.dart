// lib/features/reports/data/repositories/reports_sales_queries.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;
import '../../domain/entities/report_period.dart';
import '../../domain/entities/sales_reports.dart';
import '../../domain/repositories/reports_repository.dart';
import 'reports_aggregates.dart';
import 'reports_failure_mapping.dart';
import 'reports_queries_base.dart';
import 'reports_row_helpers.dart';

mixin SalesReportQueries on ReportsQueriesBase implements ReportsRepository {
  // ---------------------------------------------------------------------------
  // Sales summary
  // ---------------------------------------------------------------------------

  @override
  Future<SalesSummary> getSalesSummary({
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
        // نفس دالة كارت «متبقي» في شاشة الفواتير — تعريف واحد للرقم في
        // المكانين، وحسابه في القاعدة مش في التطبيق.
        remoteDataSource.fetchUncollectedTotal(
          companyId: companyId,
          fromDate: period.fromDate,
          toDate: period.toDate,
        ),
      ]);

      final List<Map<String, dynamic>> sales =
          (results[0] as List<Map<String, dynamic>>);
      final List<Map<String, dynamic>> returns =
          (results[1] as List<Map<String, dynamic>>);
      final Map<String, dynamic> uncollected =
          (results[2] as Map<String, dynamic>);

      int confirmedCount = 0;
      int draftCount = 0;
      int cancelledCount = 0;
      double totalSales = 0;
      double totalPaid = 0;
      double totalDiscount = 0;
      double totalTax = 0;

      for (final Map<String, dynamic> row in sales) {
        final String status = reportAsString(row['status']);
        switch (status) {
          case 'confirmed':
            confirmedCount++;
            final double total = reportAsDouble(row['total']);
            // «المدفوع» هنا = المتخصص للفواتير (`paid_amount`)، مش إجمالي
            // المحصل. تحصيل الأرصدة القديمة بيتسجل في `customer_payments`
            // ومش مبيعات، فمش داخل في الرقم ده. ده تعريف مقصود مش باج.
            final double paid = reportAsDouble(row['paid_amount']);
            totalSales += total;
            totalPaid += paid;
            totalDiscount += reportAsDouble(row['discount']);
            totalTax += reportAsDouble(row['tax_amount']);
          case 'draft':
            draftCount++;
          case 'cancelled':
            cancelledCount++;
        }
      }

      int returnCount = 0;
      double returnTotal = 0;
      for (final Map<String, dynamic> row in returns) {
        returnCount++;
        returnTotal += reportAsDouble(row['total']);
      }

      // «غير محصَّل» بييجي من `sales_uncollected_total` — نفس رقم كارت «متبقي»
      // في شاشة الفواتير بالحرف.
      //
      // قبل كده كان بيتحسب هنا: مجموع مستحق الفواتير ناقص **كل** إشعارات
      // الفترة الدائنة. ده كان بيخلي إشعار دائن لعميل يقلل دين عميل تاني: في
      // شركة اختبار طلع 0.00 وفيه 3 فواتير عليها 64.00، لأن 450.00 إشعارات
      // لأصحابها أرصدة دائنة ومش عليهم الفواتير دي. الإشعار الدائن بقى بيخصم
      // من فاتورته هو (نفس معادلة عمود «صافي المستحق» في جدول الفواتير).
      final double totalDue =
          reportAsDouble(uncollected['uncollected_total']);
      final double creditNotesTotal =
          reportAsDouble(uncollected['credit_notes_total']);

      return SalesSummary(
        period: period,
        confirmedCount: confirmedCount,
        draftCount: draftCount,
        cancelledCount: cancelledCount,
        totalSales: totalSales,
        totalPaid: totalPaid,
        totalDue: totalDue,
        totalDiscount: totalDiscount,
        totalTax: totalTax,
        returnCount: returnCount,
        returnTotal: returnTotal,
        creditNotesTotal: creditNotesTotal,
      );
    } on ReportException {
      rethrow;
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw mapReportPostgrest(error, stackTrace, operation: 'getSalesSummary');
    } on supabase.AuthException catch (error, stackTrace) {
      throw mapReportAuth(error, stackTrace, operation: 'getSalesSummary');
    } on Object catch (error, stackTrace) {
      throw mapReportUnknown(error, stackTrace, operation: 'getSalesSummary');
    }
  }

  // ---------------------------------------------------------------------------
  // Top products
  // ---------------------------------------------------------------------------

  @override
  Future<List<TopProduct>> getTopProducts({
    required String companyId,
    required ReportPeriod period,
    int limit = 20,
    required Map<String, String> productNames,
  }) async {
    try {
      final List<String> saleIds =
          await remoteDataSource.fetchConfirmedSaleIds(
        companyId: companyId,
        fromDate: period.fromDate,
        toDate: period.toDate,
      );

      if (saleIds.isEmpty) {
        return const <TopProduct>[];
      }

      final List<Map<String, dynamic>> items =
          await remoteDataSource.fetchSaleItems(saleIds: saleIds);

      final Map<String, ProductAgg> byProduct = <String, ProductAgg>{};
      for (final Map<String, dynamic> row in items) {
        final String productId = reportAsString(row['product_id']);
        if (productId.isEmpty) continue;
        final double qty = reportAsDouble(row['quantity']);
        final double revenue = reportAsDouble(row['line_total']);
        final String saleId = reportAsString(row['sale_id']);

        byProduct
            .putIfAbsent(productId, () => ProductAgg())
            .add(qty, revenue, saleId);
      }

      final List<TopProduct> all = byProduct.entries.map(
        (MapEntry<String, ProductAgg> e) {
          return TopProduct(
            productId: e.key,
            productName: productNames[e.key] ?? 'منتج محذوف',
            totalQuantity: e.value.quantity,
            totalRevenue: e.value.revenue,
            invoiceCount: e.value.saleIds.length,
          );
        },
      ).toList();

      all.sort((TopProduct a, TopProduct b) =>
          b.totalRevenue.compareTo(a.totalRevenue));

      return all.take(limit).toList(growable: false);
    } on ReportException {
      rethrow;
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw mapReportPostgrest(error, stackTrace, operation: 'getTopProducts');
    } on supabase.AuthException catch (error, stackTrace) {
      throw mapReportAuth(error, stackTrace, operation: 'getTopProducts');
    } on Object catch (error, stackTrace) {
      throw mapReportUnknown(error, stackTrace, operation: 'getTopProducts');
    }
  }

  // ---------------------------------------------------------------------------
  // Top customers
  // ---------------------------------------------------------------------------

    @override
  Future<List<TopCustomer>> getTopCustomers({
    required String companyId,
    required ReportPeriod period,
    int limit = 20,
    required Map<String, String> customerNames,
  }) async {
    try {
      final List<Map<String, dynamic>> rows =
          await remoteDataSource.reportTopCustomers(
        companyId: companyId,
        fromDate: period.fromDate,
        toDate: period.toDate,
        limit: limit,
      );

      final List<TopCustomer> items = <TopCustomer>[];
      for (final Map<String, dynamic> row in rows) {
        final String cid = reportAsString(row['customer_id']);
        if (cid.isEmpty) continue;
        final String name = customerNames[cid] ?? '';
        items.add(
          TopCustomer(
            customerId: cid,
            customerName: name.isNotEmpty ? name : 'عميل محذوف',
            invoiceCount: (row['invoice_count'] as num?)?.toInt() ?? 0,
            totalSpent: reportAsDouble(row['total_spent']),
            totalPaid: reportAsDouble(row['total_paid']),
            totalDue: reportAsDouble(row['total_due']),
          ),
        );
      }
      return items;
    } on ReportException {
      rethrow;
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw mapReportPostgrest(error, stackTrace, operation: 'getTopCustomers');
    } on supabase.AuthException catch (error, stackTrace) {
      throw mapReportAuth(error, stackTrace, operation: 'getTopCustomers');
    } on Object catch (error, stackTrace) {
      throw mapReportUnknown(error, stackTrace, operation: 'getTopCustomers');
    }
  }


  // ---------------------------------------------------------------------------
  // Sales by cashier
  // ---------------------------------------------------------------------------

  @override
  Future<List<CashierSales>> getSalesByCashier({
    required String companyId,
    required ReportPeriod period,
    required Map<String, String> cashierNames,
  }) async {
    try {
      final List<Map<String, dynamic>> sales =
          await remoteDataSource.fetchSales(
        companyId: companyId,
        fromDate: period.fromDate,
        toDate: period.toDate,
      );

      final Map<String, CashierAgg> byCashier = <String, CashierAgg>{};

      for (final Map<String, dynamic> row in sales) {
        if (reportAsString(row['status']) != 'confirmed') continue;
        final String? createdBy =
            row['created_by'] is String ? row['created_by'] as String : null;
        final String key = createdBy ?? '__unknown__';
        final double total = reportAsDouble(row['total']);
        // «المدفوع» هنا = المتخصص للفواتير (`paid_amount`)، مش إجمالي
        // المحصل. تحصيل الأرصدة القديمة بيتسجل في `customer_payments`
        // ومش مبيعات، فمش داخل في الرقم ده. ده تعريف مقصود مش باج.
        final double paid = reportAsDouble(row['paid_amount']);
        byCashier.putIfAbsent(key, () => CashierAgg()).add(total, paid);
      }

      final List<CashierSales> all = byCashier.entries.map(
        (MapEntry<String, CashierAgg> e) {
          final String name = e.key == '__unknown__'
              ? 'غير معروف'
              : (cashierNames[e.key] ?? reportShortCashierId(e.key));
          return CashierSales(
            cashierId: e.key,
            cashierName: name,
            invoiceCount: e.value.count,
            totalSales: e.value.sales,
            totalPaid: e.value.paid,
            totalDue: e.value.sales - e.value.paid,
          );
        },
      ).toList();

      all.sort((CashierSales a, CashierSales b) =>
          b.totalSales.compareTo(a.totalSales));

      return all;
    } on ReportException {
      rethrow;
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw mapReportPostgrest(error, stackTrace, operation: 'getSalesByCashier');
    } on supabase.AuthException catch (error, stackTrace) {
      throw mapReportAuth(error, stackTrace, operation: 'getSalesByCashier');
    } on Object catch (error, stackTrace) {
      throw mapReportUnknown(error, stackTrace, operation: 'getSalesByCashier');
    }
  }
}
