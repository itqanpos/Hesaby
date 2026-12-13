// lib/features/expenses/data/datasources/expense_remote_datasource.dart

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../domain/repositories/expense_repository.dart';

/// Supabase access for the expenses feature.
class ExpenseRemoteDataSource {
  const ExpenseRemoteDataSource(this._client);

  final SupabaseClient? _client;

  bool get isAvailable => _client != null;

  /// Reads the screen total from the database instead of adding up a page.
  Future<Map<String, dynamic>> fetchExpensesTotals({
    required String companyId,
    String? branchId,
    DateTime? fromDate,
    DateTime? toDate,
    String? search,
  }) async {
    final SupabaseClient client = _requireClient();
    final Object? response = await client.rpc(
      'expenses_totals',
      params: <String, Object?>{
        'p_company_id': companyId,
        'p_branch_id': branchId,
        'p_from': fromDate?.toIso8601String().split('T').first,
        'p_to': toDate?.toIso8601String().split('T').first,
        'p_search':
            (search == null || search.trim().isEmpty) ? null : search.trim(),
      },
    );
    if (response is List && response.isNotEmpty) {
      return Map<String, dynamic>.from(response.first as Map);
    }
    if (response is Map) return Map<String, dynamic>.from(response);
    return const <String, dynamic>{'expenses_count': 0, 'expenses_total': 0};
  }

  Future<List<Map<String, dynamic>>> fetchExpenses({
    required String companyId,
    DateTime? fromDate,
    DateTime? toDate,
    required int limit,
  }) async {
    final SupabaseClient client = _requireClient();
    var query = client.from('expenses').select().eq('company_id', companyId);

    if (fromDate != null) {
      query = query.gte(
        'expense_date',
        fromDate.toIso8601String().split('T').first,
      );
    }
    if (toDate != null) {
      query = query.lte(
        'expense_date',
        toDate.toIso8601String().split('T').first,
      );
    }

    // بنسحب على صفحات: قبل كده كان `.limit(limit)` بس، فأي شركة عدّت 200
    // مصروف كان إجمالي الشاشة بيتقفل عند أول 200 من غير أي تحذير.
    const int pageSize = 500;
    final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
    int offset = 0;
    while (true) {
      final int remaining = limit > 0 ? limit - rows.length : pageSize;
      if (remaining <= 0) break;
      final int take = remaining < pageSize ? remaining : pageSize;
      final List<Map<String, dynamic>> page = await query
          .order('expense_date', ascending: false)
          .order('created_at', ascending: false)
          .range(offset, offset + take - 1);
      rows.addAll(page);
      if (page.length < take) break;
      offset += take;
    }
    return rows;
  }

  Future<Map<String, dynamic>> insertExpense(
    Map<String, dynamic> payload,
  ) async {
    final SupabaseClient client = _requireClient();
    return await client
        .from('expenses')
        .insert(payload)
        .select()
        .single();
  }

  Future<Map<String, dynamic>?> updateExpense(
    String expenseId,
    Map<String, dynamic> payload,
  ) async {
    final SupabaseClient client = _requireClient();
    return await client
        .from('expenses')
        .update(payload)
        .eq('id', expenseId)
        .select()
        .maybeSingle();
  }

  Future<void> deleteExpense(String expenseId) async {
    final SupabaseClient client = _requireClient();
    await client.from('expenses').delete().eq('id', expenseId);
  }

  SupabaseClient _requireClient() {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const ExpenseException(
        type: ExpenseFailureType.unknown,
        cause: 'Supabase client is not initialised.',
      );
    }
    return client;
  }
}
