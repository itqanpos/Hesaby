// lib/features/employees/data/datasources/employee_remote_datasource.dart

import 'package:supabase_flutter/supabase_flutter.dart'
    show CountOption, PostgrestResponse, SupabaseClient;

import '../../domain/repositories/employee_repository.dart';

/// Supabase access for the employees feature.
///
/// The only file in this feature that talks to Supabase directly. RLS
/// enforces tenant isolation via `has_permission(...)`.
class EmployeeRemoteDataSource {
  const EmployeeRemoteDataSource(this._client);

  final SupabaseClient? _client;

  bool get isAvailable => _client != null;

  Future<List<Map<String, dynamic>>> fetchEmployees({
    required String companyId,
    required bool includeInactive,
  }) async {
    final SupabaseClient client = _requireClient();
    var query = client.from('employees').select().eq('company_id', companyId);
    if (!includeInactive) {
      query = query.eq('is_active', true);
    }
    final List<Map<String, dynamic>> rows =
        await query.order('full_name', ascending: true);
    return rows;
  }

  Future<Map<String, dynamic>> insertEmployee(
    Map<String, dynamic> payload,
  ) async {
    final SupabaseClient client = _requireClient();
    return await client
        .from('employees')
        .insert(payload)
        .select()
        .single();
  }

  Future<Map<String, dynamic>?> updateEmployee(
    String employeeId,
    Map<String, dynamic> payload,
  ) async {
    final SupabaseClient client = _requireClient();
    return await client
        .from('employees')
        .update(payload)
        .eq('id', employeeId)
        .select()
        .maybeSingle();
  }

  /// عدد السجلات المرتبطة بالموظف في الجداول اللي الحذف بيتوقف عليها.
  ///
  /// الرواتب والسلف عندها `ON DELETE RESTRICT` في القاعدة، والحضور عنده
  /// `CASCADE` — يعني من غير الفحص ده الحضور بيتمسح بصمت. الفحص بيقرا بس،
  /// مفيش أي منطق جديد.
  Future<int> countRelatedRecords(String employeeId) async {
    final SupabaseClient client = _requireClient();
    final List<PostgrestResponse<dynamic>> results =
        await Future.wait(<Future<PostgrestResponse<dynamic>>>[
      client
          .from('attendance_records')
          .select('id')
          .eq('employee_id', employeeId)
          .count(CountOption.exact),
      client
          .from('employee_advances')
          .select('id')
          .eq('employee_id', employeeId)
          .count(CountOption.exact),
      client
          .from('employee_salaries')
          .select('id')
          .eq('employee_id', employeeId)
          .count(CountOption.exact),
    ]);
    return results.fold<int>(0, (int sum, PostgrestResponse<dynamic> r) => sum + r.count);
  }

  Future<void> deleteEmployee(String employeeId) async {
    final SupabaseClient client = _requireClient();
    await client.from('employees').delete().eq('id', employeeId);
  }

  /// Calls the RPC that provisions a login account for an employee.
  Future<Map<String, dynamic>> createEmployeeUser({
    required String employeeId,
    required String loginCode,
    required String password,
    required String role,
  }) async {
    final SupabaseClient client = _requireClient();
    final dynamic result = await client.rpc(
      'create_employee_user',
      params: <String, dynamic>{
        'p_employee_id': employeeId,
        'p_login_code': loginCode,
        'p_password': password,
        'p_role': role,
      },
    );
    if (result is Map<String, dynamic>) return result;
    if (result is Map) {
      return result.cast<String, dynamic>();
    }
    throw const EmployeeException(
      type: EmployeeFailureType.invalidResponse,
      cause: 'create_employee_user returned an unexpected payload.',
    );
  }

  /// Re-fetches a single employee by id.
  Future<Map<String, dynamic>?> fetchEmployeeById(String employeeId) async {
    final SupabaseClient client = _requireClient();
    return await client
        .from('employees')
        .select()
        .eq('id', employeeId)
        .maybeSingle();
  }

  SupabaseClient _requireClient() {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const EmployeeException(
        type: EmployeeFailureType.unknown,
        cause: 'Supabase client is not initialised.',
      );
    }
    return client;
  }
}
