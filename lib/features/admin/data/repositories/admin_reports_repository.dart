// lib/features/admin/data/repositories/admin_reports_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/logger.dart';
import '../models/admin_report_rows.dart';

/// Reads the three platform reports the admin exports as CSV.
class AdminReportsRepository {
  const AdminReportsRepository(this._client);

  final SupabaseClient _client;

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
        message: 'تعذّر تحميل تقرير الشركات.',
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
          .select('*, companies(name), subscription_plans(label)')
          .order('payment_date', ascending: false);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل تقرير الإيرادات', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تحميل تقرير الإيرادات.',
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
        message: 'تعذّر تحميل تقرير المستخدمين.',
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
