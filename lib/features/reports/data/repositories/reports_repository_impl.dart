// lib/features/reports/data/repositories/reports_repository_impl.dart

import '../../domain/repositories/reports_repository.dart';
import 'reports_aging_queries.dart';
import 'reports_financial_queries.dart';
import 'reports_inventory_queries.dart';
import 'reports_profit_queries.dart';
import 'reports_queries_base.dart';
import 'reports_sales_queries.dart';

/// Concrete implementation of [ReportsRepository] backed by Supabase.
class ReportsRepositoryImpl extends ReportsQueriesBase
    with
        SalesReportQueries,
        InventoryReportQueries,
        ProfitReportQueries,
        FinancialReportQueries,
        AgingReportQueries
    implements ReportsRepository {
  const ReportsRepositoryImpl(super.remoteDataSource);
}
