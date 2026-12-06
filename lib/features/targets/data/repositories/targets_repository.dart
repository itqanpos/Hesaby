// lib/features/targets/data/repositories/targets_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

import '../../../../core/utils/logger.dart';
import '../../domain/entities/rep_target_info.dart';

/// Read-only access to a rep's target and commission numbers.
///
/// The numbers come from `get_rep_targets_commissions`, the same RPC the rep
/// app already uses, so both apps show identical figures. Nothing is written
/// from here: editing a target needs an admin RPC that does not exist yet.
class TargetsRepository {
  const TargetsRepository(this._client);

  final SupabaseClient? _client;

  SupabaseClient get _db {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const TargetsException(message: 'تعذّر الاتصال بالخادم.');
    }
    return client;
  }

  /// The `sales_reps` row of the signed-in user, when the account is a rep.
  Future<String?> myRepId(String companyId) async {
    final String? userId = _db.auth.currentUser?.id;
    if (userId == null) return null;
    try {
      final Map<String, dynamic>? row = await _db
          .from('sales_reps')
          .select('id')
          .eq('company_id', companyId)
          .eq('user_id', userId)
          .eq('is_active', true)
          .limit(1)
          .maybeSingle();
      return row?['id'] as String?;
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر قراءة صف المندوب', error, stackTrace);
      throw TargetsException(
        message: 'تعذّر تحميل بيانات المندوب.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<RepTargetInfo> load({
    required String companyId,
    required String salesRepId,
  }) async {
    try {
      final dynamic res = await _db.rpc(
        'get_rep_targets_commissions',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_sales_rep_id': salesRepId,
        },
      );
      if (res is! Map<dynamic, dynamic>) {
        throw const TargetsException(message: 'رد غير متوقع من الخادم.');
      }
      return RepTargetInfo.fromMap(res.cast<String, dynamic>());
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل الأهداف والعمولات', error, stackTrace);
      throw TargetsException(
        message: 'تعذّر تحميل الأهداف والعمولات.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }
}

/// A failure the page can show as-is.
class TargetsException implements Exception {
  const TargetsException({required this.message, this.cause, this.stackTrace});

  final String message;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  String toString() => message;
}

/// Turns any failure into Arabic text the page can show.
String translateTargetsError(Object error) {
  final String message = error is TargetsException
      ? error.message
      : error.toString();
  if (message.contains('does not exist') ||
      message.contains('Could not find the function')) {
    return 'دالة الأهداف والعمولات غير موجودة على قاعدة البيانات.';
  }
  return message;
}
