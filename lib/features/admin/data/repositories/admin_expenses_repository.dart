// lib/features/admin/data/repositories/admin_expenses_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/logger.dart';
import '../models/operating_expense.dart';

/// Reads and writes the platform's own operating expenses.
class AdminExpensesRepository {
  const AdminExpensesRepository(this._client);

  final SupabaseClient _client;

  /// Every recorded expense, newest first.
  Future<List<OperatingExpense>> fetchExpenses() async {
    final List<dynamic> rows;
    try {
      rows = await _client
          .from('operating_expenses')
          .select()
          .order('expense_date', ascending: false);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل المصروفات', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تحميل المصروفات.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    return <OperatingExpense>[
      for (final dynamic row in rows)
        if (row is Map<String, dynamic>) OperatingExpense.fromMap(row),
    ];
  }

  /// Records one expense for the signed-in admin.
  Future<void> addExpense({
    required String title,
    required double amount,
    required String category,
    String? notes,
  }) async {
    try {
      await _client.from('operating_expenses').insert(<String, dynamic>{
        'title': title,
        'amount': amount,
        'category': category,
        'notes': notes,
        'created_by': _client.auth.currentUser?.id,
      });
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر حفظ المصروف "$title"', error, stackTrace);
      throw StorageException(
        message: error is PostgrestException
            ? 'تعذّر حفظ المصروف: ${error.message}'
            : 'تعذّر حفظ المصروف.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }
}
