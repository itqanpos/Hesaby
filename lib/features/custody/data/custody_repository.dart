import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/entities/custody_dashboard.dart';
import '../domain/entities/custody_ledger_entry.dart';
import '../domain/entities/stock_item.dart';

class CustodyRepository {
  final SupabaseClient? _client;
  CustodyRepository(this._client);

  SupabaseClient get _supabase {
    final c = _client;
    if (c == null) throw const CustodyException(message: 'تعذّر الاتصال بالخادم');
    return c;
  }

  // ── Admin ──
  Future<List<CustodyRepSummary>> listReps(String companyId) async {
    final res = await _supabase.rpc('admin_list_rep_custody', params: {'p_company_id': companyId});
    return (res as List).map((e) => CustodyRepSummary.fromMap(e as Map<String, dynamic>)).toList();
  }

  Future<List<CustodyLedgerEntry>> getRepLedger({
    required String companyId, required String repId, DateTime? from, DateTime? to,
  }) async {
    final res = await _supabase.rpc('admin_get_rep_ledger_cash', params: {
      'p_company_id': companyId, 'p_rep_id': repId,
      'p_from': from?.toUtc().toIso8601String(),
      'p_to': to?.toUtc().toIso8601String(),
    });
    return (res as List).map((e) => CustodyLedgerEntry.fromMap(e as Map<String, dynamic>)).toList();
  }

  Future<Map<String, dynamic>> grantCustody({required String companyId, required String repId}) async {
    final res = await _supabase.rpc('admin_grant_rep_custody', params: {'p_company_id': companyId, 'p_rep_id': repId});
    return res as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> transferCash({
    required String companyId, required String repId,
    required String direction, required double amount, String? notes,
  }) async {
    final res = await _supabase.rpc('custody_transfer_cash', params: {
      'p_company_id': companyId, 'p_rep_id': repId,
      'p_direction': direction, 'p_amount': amount, 'p_notes': notes,
    });
    return res as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> listWarehouses(String companyId) async {
    final res = await _supabase.rpc('admin_list_warehouses', params: {'p_company_id': companyId});
    return (res as List).cast<Map<String, dynamic>>();
  }

  Future<List<WarehouseStockItem>> listWarehouseStock({
    required String companyId, required String warehouseId,
  }) async {
    final res = await _supabase.rpc('admin_list_warehouse_stock', params: {
      'p_company_id': companyId, 'p_warehouse_id': warehouseId,
    });
    return (res as List).map((e) => WarehouseStockItem.fromMap(e as Map<String, dynamic>)).toList();
  }

  Future<Map<String, dynamic>> transferStock({
    required String companyId, required String repId,
    required String direction, required List<Map<String, dynamic>> items, String? notes,
  }) async {
    final res = await _supabase.rpc('custody_transfer_stock', params: {
      'p_company_id': companyId, 'p_rep_id': repId,
      'p_direction': direction, 'p_items': items, 'p_notes': notes,
    });
    return res as Map<String, dynamic>;
  }

  Future<double> getMainTreasuryBalance(String companyId) async {
    final res = await _supabase.rpc('admin_list_treasuries', params: {'p_company_id': companyId});
    for (final t in res as List) {
      if (t['kind'] == 'main') return (t['balance'] as num?)?.toDouble() ?? 0;
    }
    return 0;
  }

  Future<Map<String, dynamic>> seedMainTreasury({
    required String companyId, required double amount, String? notes,
  }) async {
    final res = await _supabase.rpc('_seed_main_treasury', params: {
      'p_company_id': companyId, 'p_amount': amount,
      'p_notes': notes ?? 'رصيد افتتاحي',
    });
    return res as Map<String, dynamic>;
  }

  // ── Self ──
  Future<CustodyDashboard?> getOwnDashboard(String companyId) async {
    try {
      final res = await _supabase.rpc('get_rep_custody_dashboard', params: {'p_company_id': companyId});
      if (res == null) return null;
      return CustodyDashboard.fromMap(res as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      if (e.message.contains('Not an active rep')) return null;
      rethrow;
    }
  }

  Future<List<CustodyLedgerEntry>> getOwnLedger({
    required String companyId, DateTime? from, DateTime? to,
  }) async {
    final res = await _supabase.rpc('get_rep_custody_ledger_cash', params: {
      'p_company_id': companyId,
      'p_from': from?.toUtc().toIso8601String(),
      'p_to': to?.toUtc().toIso8601String(),
    });
    return (res as List).map((e) => CustodyLedgerEntry.fromMap(e as Map<String, dynamic>)).toList();
  }

  Future<List<WarehouseStockItem>> getOwnStock(String companyId) async {
    final res = await _supabase.rpc('get_rep_own_stock', params: {'p_company_id': companyId});
    return (res as List).map((e) => WarehouseStockItem.fromMap(e as Map<String, dynamic>)).toList();
  }
}

class CustodyException implements Exception {
  final String message;
  const CustodyException({required this.message});
  @override
  String toString() => message;
}

String translateCustodyError(Object error) {
  final msg = error is CustodyException ? error.message : error.toString();
  if (msg.contains('Insufficient source treasury balance') || msg.contains('Insufficient rep treasury balance'))
    return 'الرصيد النقدي غير كافٍ.';
  if (msg.contains('Insufficient stock')) return 'البضاعة غير كافية في المصدر.';
  if (msg.contains('Permission denied')) return 'لا تملك صلاحية لهذه العملية.';
  if (msg.contains('no custody treasury') || msg.contains('has no custody treasury'))
    return 'المندوب غير مجهّز — فعّل العهدة أولاً.';
  if (msg.contains('has no custody warehouse')) return 'المندوب ليس لديه مخزن عهدة.';
  if (msg.contains('No active cash_account')) return 'لا توجد خزينة نشطة للشركة.';
  if (msg.contains('Amount must be positive')) return 'المبلغ يجب أن يكون أكبر من صفر.';
  if (msg.contains('Invalid direction')) return 'نوع العملية غير صالح.';
  if (msg.contains('Not an active rep')) return 'هذا الحساب ليس مندوباً نشطاً.';
  if (msg.contains('Connection') || msg.contains('SocketException')) return 'تعذّر الاتصال بالخادم.';
  return 'حدث خطأ غير متوقع.';
}
