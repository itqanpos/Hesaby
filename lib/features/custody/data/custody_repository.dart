import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/custody_dashboard.dart';
import '../domain/custody_ledger_entry.dart';

class CustodyRepository {
  final SupabaseClient _client;

  CustodyRepository(this._client);

  Future<List<CustodyRepSummary>> listReps(String companyId) async {
    final res = await _client.rpc(
      'admin_list_rep_custody',
      params: {'p_company_id': companyId},
    );
    return (res as List)
        .map((e) => CustodyRepSummary.fromMap(e as Map<String, dynamic>))
        .toList();
  }

  Future<CustodyDashboard?> getOwnDashboard(String companyId) async {
    try {
      final res = await _client.rpc(
        'get_rep_custody_dashboard',
        params: {'p_company_id': companyId},
      );
      if (res == null) return null;
      return CustodyDashboard.fromMap(res as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      if (e.message.contains('Not an active rep')) return null;
      rethrow;
    }
  }

  Future<List<CustodyLedgerEntry>> getRepLedger({
    required String companyId,
    required String repId,
    DateTime? from,
    DateTime? to,
  }) async {
    final res = await _client.rpc(
      'admin_get_rep_ledger_cash',
      params: {
        'p_company_id': companyId,
        'p_rep_id': repId,
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
      },
    );
    return (res as List)
        .map((e) => CustodyLedgerEntry.fromMap(e as Map<String, dynamic>))
        .toList();
  }

  Future<Map<String, dynamic>> transferCash({
    required String companyId,
    required String repId,
    required String direction,
    required double amount,
    String? notes,
  }) async {
    final res = await _client.rpc(
      'custody_transfer_cash',
      params: {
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
    final res = await _client.rpc(
      'admin_grant_rep_custody',
      params: {'p_company_id': companyId, 'p_rep_id': repId},
    );
    return res as Map<String, dynamic>;
  }
}
