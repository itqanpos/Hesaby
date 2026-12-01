// lib/features/custody/data/custody_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/entities/custody_dashboard.dart';
import '../domain/entities/custody_ledger_entry.dart';

class CustodyRepository {
  final SupabaseClient? _client;

  CustodyRepository(this._client);

  SupabaseClient get _supabase {
    final c = _client;
    if (c == null) {
      throw const CustodyException(
        message: 'تعذّر الاتصال بالخادم. تحقق من الاتصال ثم أعد المحاولة.',
      );
    }
    return c;
  }

  Future<List<CustodyRepSummary>> listReps(String companyId) async {
    final res = await _supabase.rpc(
      'admin_list_rep_custody',
      params: <String, dynamic>{'p_company_id': companyId},
    );
    return (res as List<dynamic>)
        .map((dynamic e) =>
            CustodyRepSummary.fromMap(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<List<CustodyLedgerEntry>> getRepLedger({
    required String companyId,
    required String repId,
    DateTime? from,
    DateTime? to,
  }) async {
    final res = await _supabase.rpc(
      'admin_get_rep_ledger_cash',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_rep_id': repId,
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
      },
    );
    return (res as List<dynamic>)
        .map((dynamic e) =>
            CustodyLedgerEntry.fromMap(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> transferCash({
    required String companyId,
    required String repId,
    required String direction, // 'assign' | 'return'
    required double amount,
    String? notes,
  }) async {
    final res = await _supabase.rpc(
      'custody_transfer_cash',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_rep_id': repId,
        'p_direction': direction,
        'p_amount': amount,
        'p_notes': notes,
      },
    );
    return res as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> grantCustody({
    required String companyId,
    required String repId,
  }) async {
    final res = await _supabase.rpc(
      'admin_grant_rep_custody',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_rep_id': repId,
      },
    );
    return res as Map<String, dynamic>;
  }
}

class CustodyException implements Exception {
  final String message;
  const CustodyException({required this.message});
  @override
  String toString() => message;
}

/// ترجمة أخطاء RPC إلى رسائل عربية واضحة.
String translateCustodyError(Object error) {
  final String msg = error is CustodyException
      ? error.message
      : error.toString();
  if (msg.contains('Insufficient source treasury balance') ||
      msg.contains('Insufficient rep treasury balance')) {
    return 'الرصيد غير كافٍ لإتمام العملية.';
  }
  if (msg.contains('Permission denied')) {
    return 'لا تملك صلاحية لهذه العملية.';
  }
  if (msg.contains('no custody treasury') ||
      msg.contains('has no custody treasury')) {
    return 'المندوب غير مجهّز بالعهدة. اضغط "تفعيل العهدة" أولاً.';
  }
  if (msg.contains('No active cash_account')) {
    return 'لا توجد خزينة رئيسية نشطة لهذه الشركة. تواصل مع الدعم.';
  }
  if (msg.contains('Amount must be positive')) {
    return 'المبلغ يجب أن يكون أكبر من صفر.';
  }
  if (msg.contains('Invalid direction')) {
    return 'نوع العملية غير صالح.';
  }
  if (msg.contains('not found')) {
    return 'العنصر المطلوب غير موجود.';
  }
  if (msg.contains('Connection') || msg.contains('network')) {
    return 'تعذّر الاتصال بالخادم. تحقق من الاتصال.';
  }
  return 'حدث خطأ غير متوقع. حاول مرة أخرى.';
}
