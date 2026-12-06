// lib/features/admin/data/repositories/admin_reports_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/logger.dart';
import '../models/admin_report_rows.dart';

/// Reads the three platform reports the admin exports as CSV.
class AdminReportsRepository {
  const AdminReportsRepository(this._client);

  final SupabaseClient _client;

  /// Postgres has something specific to say (a missing column, a broken
  /// join); keep it so the admin can act on it instead of a generic failure.
  static String _reportMessage(Object error, String fallback) =>
      error is PostgrestException ? '$fallback ${error.message}' : fallback;

  Future<List<AdminCompanyReportRow>> fetchCompanyReport() async {
    final List<dynamic> rows;
    try {
      rows = await _client
          .from('companies')
          .select()
          .order('created_at', ascending: false);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل تقرير الشركات', error, stackTrace);
      throw NetworkException(
        message: _reportMessage(error, 'تعذّر تحميل تقرير الشركات.'),
        cause: error,
        stackTrace: stackTrace,
      );
    }
    return <AdminCompanyReportRow>[
      for (final dynamic row in rows)
        if (row is Map<String, dynamic>) AdminCompanyReportRow.fromMap(row),
    ];
  }

  Future<List<AdminRevenueReportRow>> fetchRevenueReport() async {
    final List<dynamic> rows;
    try {
      rows = await _client
          .from('subscription_payments')
          // No subscription_plans join: subscription_payments has no plan
          // column to join on, so asking for it made the whole request 400
          // and the revenue report never loaded. The plan sold rides along in
          // `notes`, written by the renewal RPC.
          .select('*, companies(name)')
          .order('created_at', ascending: false);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل تقرير الإيرادات', error, stackTrace);
      throw NetworkException(
        message: _reportMessage(error, 'تعذّر تحميل تقرير الإيرادات.'),
        cause: error,
        stackTrace: stackTrace,
      );
    }
    return <AdminRevenueReportRow>[
      for (final dynamic row in rows)
        if (row is Map<String, dynamic>) AdminRevenueReportRow.fromMap(row),
    ];
  }

  Future<List<AdminUserReportRow>> fetchUserReport() async {
    final Object? response;
    try {
      response = await _client.rpc('get_admin_users');
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل تقرير المستخدمين', error, stackTrace);
      throw NetworkException(
        message: _reportMessage(error, 'تعذّر تحميل تقرير المستخدمين.'),
        cause: error,
        stackTrace: stackTrace,
      );
    }
    if (response is! List) {
      AppLogger.warning('get_admin_users لم تُرجع قائمة، تقرير المستخدمين فارغ.');
      return const <AdminUserReportRow>[];
    }
    return <AdminUserReportRow>[
      for (final dynamic row in response)
        if (row is Map<String, dynamic>) AdminUserReportRow.fromMap(row),
    ];
  }
}
