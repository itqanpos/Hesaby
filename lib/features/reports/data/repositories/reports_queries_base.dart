// lib/features/reports/data/repositories/reports_queries_base.dart

import '../datasources/reports_remote_datasource.dart';

/// Shared state for the report query mixins.
abstract class ReportsQueriesBase {
  const ReportsQueriesBase(this.remoteDataSource);

  final ReportsRemoteDataSource remoteDataSource;
}
