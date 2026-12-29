// lib/features/cash/data/datasources/cash_remote_datasource.dart

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;
import '../../domain/repositories/cash_repository.dart';

class CashRemoteDataSource {
  const CashRemoteDataSource(this._client);
  final SupabaseClient? _client;
  bool get isAvailable => _client != null;

  Future<List<Map<String, dynamic>>> fetchAccounts(String companyId) async {
    final client = _requireClient();
    return await client.from('cash_accounts').select().eq('company_id', companyId).eq('is_active', true).order('created_at', ascending: true);
  }

  Future<Map<String, dynamic>> insertAccount({required String companyId, required String name, required String type}) async {
    final client = _requireClient();
    return await client.from('cash_accounts').insert({'company_id': companyId, 'name': name, 'type': type}).select().single();
  }

  Future<List<Map<String, dynamic>>> fetchCategories(String companyId) async {
    final client = _requireClient();
    return await client.from('cash_categories').select().eq('company_id', companyId).eq('is_active', true).order('is_system', ascending: false).order('name', ascending: true);
  }

  Future<Map<String, dynamic>> insertCategory({required String companyId, required String name, required String kind}) async {
    final client = _requireClient();
    return await client.from('cash_categories').insert({'company_id': companyId, 'name': name, 'kind': kind, 'is_system': false}).select().single();
  }

  Future<List<Map<String, dynamic>>> fetchTransactions({
    required String companyId,
    String? accountId,
    String? shiftId,
    DateTime? fromDate,
    DateTime? toDate,
    int limit = 100,
  }) async {
    final client = _requireClient();
    var query = client.from('cash_transactions').select().eq('company_id', companyId);

    if (accountId != null) query = query.eq('account_id', accountId);
    if (shiftId != null) query = query.eq('shift_id', shiftId);
    if (fromDate != null) query = query.gte('transaction_date', fromDate.toUtc().toIso8601String());
    if (toDate != null) query = query.lte('transaction_date', toDate.toUtc().toIso8601String());

    return await query.order('transaction_date', ascending: false).order('created_at', ascending: false).limit(limit);
  }

  /// حركات عدة ورديات في استعلام واحد.
  ///
  /// شاشة الورديات كانت بتعمل استعلام لكل وردية مفتوحة (٣ ورديات = ٣
  /// رحلات)، وده كان بيضاعف زمن الفتح. `inFilter` بيسأل عنهم كلهم مرة واحدة.
  Future<List<Map<String, dynamic>>> fetchTransactionsForShifts({
    required String companyId,
    required List<String> shiftIds,
    int limit = 10000,
  }) async {
    final client = _requireClient();
    return await client
        .from('cash_transactions')
        .select()
        .eq('company_id', companyId)
        .inFilter('shift_id', shiftIds)
        .order('transaction_date', ascending: false)
        .limit(limit);
  }

  /// Period figures from the database (migration 057).
  Future<Map<String, dynamic>> fetchCashReportTotals({
    required String companyId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    final client = _requireClient();
    final Object? response = await client.rpc(
      'cash_report_totals',
      params: <String, Object?>{
        'p_company_id': companyId,
        'p_from': fromDate?.toUtc().toIso8601String(),
        'p_to': toDate?.toUtc().toIso8601String(),
      },
    );
    if (response is List && response.isNotEmpty) {
      return Map<String, dynamic>.from(response.first as Map);
    }
    if (response is Map) return Map<String, dynamic>.from(response);
    return const <String, dynamic>{};
  }

  /// The grouped rows behind the breakdown tables.
  Future<List<Map<String, dynamic>>> fetchCashReportBreakdown({
    required String companyId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    final client = _requireClient();
    final Object? response = await client.rpc(
      'cash_report_breakdown',
      params: <String, Object?>{
        'p_company_id': companyId,
        'p_from': fromDate?.toUtc().toIso8601String(),
        'p_to': toDate?.toUtc().toIso8601String(),
      },
    );
    if (response is List) {
      return response
          .whereType<Map<Object?, Object?>>()
          .map((Map<Object?, Object?> m) => Map<String, dynamic>.from(m))
          .toList(growable: false);
    }
    return const <Map<String, dynamic>>[];
  }

  /// خزائن الشركة (`treasuries`): خزنة رئيسية أو عهدة مندوب.
  ///
  /// `select('*')` مقصود: الجدول مش في ميجريشنز الريبو، فبنقرا اللي موجود
  /// فعلاً بدل ما نفترض أسماء أعمدة.
  Future<List<Map<String, dynamic>>> fetchTreasuries(String companyId) async {
    final client = _requireClient();
    final dynamic rows = await client
        .from('treasuries')
        .select('*')
        .eq('company_id', companyId)
        .order('name');
    if (rows is List) {
      return rows
          .whereType<Map<Object?, Object?>>()
          .map((Map<Object?, Object?> m) => Map<String, dynamic>.from(m))
          .toList(growable: false);
    }
    return const <Map<String, dynamic>>[];
  }

  /// أسماء مندوبي الشركة، عشان خزنة العهدة تبان باسم صاحبها.
  Future<List<Map<String, dynamic>>> fetchSalesReps(String companyId) async {
    final client = _requireClient();
    final dynamic rows = await client
        .from('sales_reps')
        .select('*')
        .eq('company_id', companyId);
    if (rows is List) {
      return rows
          .whereType<Map<Object?, Object?>>()
          .map((Map<Object?, Object?> m) => Map<String, dynamic>.from(m))
          .toList(growable: false);
    }
    return const <Map<String, dynamic>>[];
  }

  Future<Map<String, dynamic>> insertTransaction({
    required String companyId,
    required String accountId,
    String? branchId,
    String? categoryId,
    required String direction,
    required double amount,
    String? sourceType,
    String? sourceId,
    String? reference,
    String? notes,
    DateTime? transactionDate,
    String? counterpartCode,
  }) async {
    final client = _requireClient();
    // `recorded_by` used to be left empty, so a manual cash movement had no
    // person behind it in the audit trail.
    final String? recordedBy = client.auth.currentUser?.id;
    return await client.from('cash_transactions').insert({
      'company_id': companyId,
      'account_id': accountId,
      'branch_id': branchId,
      'category_id': categoryId,
      'direction': direction,
      'amount': amount,
      'source_type': sourceType ?? 'manual',
      // الطرف المقابل للحركة اليدوية. null = 1299 في الدالة، زي قبل كده.
      if (counterpartCode != null) 'counterpart_code': counterpartCode,
      if (recordedBy != null) 'recorded_by': recordedBy,
      'source_id': sourceId,
      'reference': reference,
      'notes': notes,
      'transaction_date': transactionDate?.toUtc().toIso8601String(),
    }).select().single();
  }

  Future<List<Map<String, dynamic>>> fetchAllTransactionsForBalance(String companyId) async {
    final client = _requireClient();
    // PostgREST بيرجّع 1000 صف كحد أقصى للطلب الواحد، فكان رصيد الخزنة بيتقفل
    // عند أول 1000 حركة من غير أي تحذير. بنسحب على صفحات بترتيب ثابت.
    const int pageSize = 1000;
    final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
    int offset = 0;
    while (true) {
      final List<Map<String, dynamic>> page = await client
          .from('cash_transactions')
          // `treasury_id` مقصود: عهد المندوبين بتتحرك على خزنة من غير
          // `cash_account_id`، فلو ما قريناش العمود ده رصيد العهدة يفضل صفر
          // وهي ظاهرة في القايمة كسطر فاضي.
          // `shift_id` و`source_type` مقصودين: بيهم بنعرف الوردية اللي
          // الحركة عليها (فنحط افتتاحيها على نفس الحساب)، وبهم بنتخطى
          // الورديات القديمة اللي ليها حركة `shift_opening` في الدفتر.
          .select(
            'account_id, treasury_id, shift_id, source_type, direction, amount',
          )
          .eq('company_id', companyId)
          .order('id')
          .range(offset, offset + pageSize - 1);
      rows.addAll(page);
      if (page.length < pageSize) break;
      offset += pageSize;
    }
    return rows;
  }

  /// The open shift of one person. A drawer belongs to a person, so the
  /// company alone is not enough to find it.
  Future<Map<String, dynamic>?> fetchActiveShift(String companyId, String userId) async {
    final client = _requireClient();
    return await client
        .from('shifts')
        .select()
        .eq('company_id', companyId)
        .eq('user_id', userId)
        .eq('status', 'open')
        .order('opened_at', ascending: false)
        .limit(1)
        .maybeSingle();
  }

  /// Every shift still open in the company, whatever day it was opened on.
  ///
  /// `fetchShiftsSince` starts at midnight, so a drawer left open yesterday
  /// disappears from it — and that is exactly the drawer the screen has to
  /// warn about.
  Future<List<Map<String, dynamic>>> fetchOpenShifts({
    required String companyId,
  }) async {
    final client = _requireClient();
    return await client
        .from('shifts')
        .select()
        .eq('company_id', companyId)
        .eq('status', 'open')
        .order('opened_at', ascending: true)
        .limit(200);
  }

  /// كل وردية ليها علاقة بيوم العمل ده: **اتفتحت** فيه أو **اتقفلت** فيه.
  ///
  /// الفلتر كان على `opened_at` بس، فوردية اتفتحت 16/12 واتقفلت النهاردة
  /// كانت بتختفي من «اتقفلت النهاردة» بعد القفل (باج طارق على 804). اللي
  /// بيهم شاشة القفل هو يوم **القفل**، واللي بيهم تبويب «من يوم سابق» هو يوم
  /// الفتح — فبنجيب الاتنين والواجهة بتقسّم.
  Future<List<Map<String, dynamic>>> fetchShiftsSince({
    required String companyId,
    required DateTime since,
  }) async {
    final client = _requireClient();
    final String iso = since.toUtc().toIso8601String();
    return await client
        .from('shifts')
        .select()
        .eq('company_id', companyId)
        .or('opened_at.gte.$iso,closed_at.gte.$iso')
        .order('opened_at', ascending: false)
        .limit(200);
  }

  Future<Map<String, dynamic>> fetchShiftById(String shiftId) async {
    final client = _requireClient();
    return await client.from('shifts').select().eq('id', shiftId).single();
  }

  Future<Map<String, dynamic>> insertShift({
    required String companyId,
    required String cashierId,
    required String userId,
    String? branchId,
    required double openingBalance,
  }) async {
    // وردية من غير `user_id` بتفلت من الفهرس الفريد
    // `(company_id, user_id)`، فيبقى ممكن درجين مفتوحين لنفس الكاشير.
    // الـdefault على العمود (`auth.uid()`) مش كفاية: مسار المزامنة ممكن
    // يشتغل بصلاحية service_role و`auth.uid()` بيرجع null.
    if (userId.trim().isEmpty) {
      throw const CashException(
        type: CashFailureType.unauthorized,
        cause: 'openShift called without a user id.',
      );
    }

    final client = _requireClient();
    final DateTime now = DateTime.now();
    final DateTime day = DateTime(now.year, now.month, now.day);
    return await client.from('shifts').insert({
      'company_id': companyId,
      'cashier_id': cashierId,
      'user_id': userId,
      'branch_id': branchId,
      'opening_balance': openingBalance,
      'opening_float': openingBalance,
      'business_date': '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}',
      'status': 'open',
    }).select().single();
  }

  /// Closing goes through the database so the expected drawer, the counted
  /// cash and the variance are written in one place, together.
  Future<Map<String, dynamic>> closeShiftWithCount({
    required String shiftId,
    required double countedCash,
    String? notes,
  }) async {
    final client = _requireClient();
    final dynamic res = await client.rpc('close_shift_with_count', params: <String, dynamic>{
      'p_shift_id': shiftId,
      'p_counted_cash': countedCash,
      'p_notes': notes,
    });
    if (res is Map<String, dynamic>) return res;
    if (res is List<dynamic> && res.isNotEmpty && res.first is Map<String, dynamic>) {
      return res.first as Map<String, dynamic>;
    }
    throw const CashException(type: CashFailureType.invalidResponse, cause: 'close_shift_with_count returned no row.');
  }

  /// «القفل الإجباري» (company_settings.shift_auto_close): بيقفل ورديات
  /// الأيام اللي فاتت في الشركة. بيرجع عدد الورديات اللي اتقفلت.
  Future<int> closeStaleShifts(String companyId) async {
    final client = _requireClient();
    final dynamic res = await client.rpc('close_stale_shifts', params: <String, dynamic>{
      'p_company_id': companyId,
    });
    if (res is num) return res.toInt();
    return 0;
  }

  /// «الفتح التلقائي» (company_settings.shift_auto_open): وردية النهاردة
  /// بالرصيد الموجود في الدرج، أو المفتوحة لو موجودة.
  Future<Map<String, dynamic>> openShiftAuto({
    required String companyId,
    String? branchId,
  }) async {
    final client = _requireClient();
    final dynamic res = await client.rpc('open_shift_auto', params: <String, dynamic>{
      'p_company_id': companyId,
      'p_branch_id': branchId,
    });
    if (res is Map<String, dynamic>) return res;
    if (res is List<dynamic> && res.isNotEmpty && res.first is Map<String, dynamic>) {
      return res.first as Map<String, dynamic>;
    }
    throw const CashException(
      type: CashFailureType.invalidResponse,
      cause: 'open_shift_auto returned no row.',
    );
  }

  /// تسجيل المعدود بعد قفل إجباري من غير جرد (مدير/مالك).
  Future<Map<String, dynamic>> recordLateShiftCount({
    required String shiftId,
    required double countedCash,
  }) async {
    final client = _requireClient();
    final dynamic res = await client.rpc('record_late_shift_count', params: <String, dynamic>{
      'p_shift_id': shiftId,
      'p_counted_cash': countedCash,
    });
    if (res is Map<String, dynamic>) return res;
    if (res is List<dynamic> && res.isNotEmpty && res.first is Map<String, dynamic>) {
      return res.first as Map<String, dynamic>;
    }
    throw const CashException(
      type: CashFailureType.invalidResponse,
      cause: 'record_late_shift_count returned no row.',
    );
  }

  Future<Map<String, dynamic>> updateShiftClose({required String shiftId, required double actualClosingBalance, required double expectedClosingBalance, String? notes}) async {
    final client = _requireClient();
    return await client.from('shifts').update({
      'closed_at': DateTime.now().toUtc().toIso8601String(),
      'actual_closing_balance': actualClosingBalance,
      'expected_closing_balance': expectedClosingBalance,
      'difference': actualClosingBalance - expectedClosingBalance,
      'status': 'closed',
      if (notes != null) 'notes': notes,
    }).eq('id', shiftId).select().single();
  }

  SupabaseClient _requireClient() {
    final client = _client;
    if (client == null) throw const CashException(type: CashFailureType.unknown, cause: 'Supabase client is not initialised.');
    return client;
  }
}
