// lib/features/custody/data/custody_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/utils/logger.dart';

import '../domain/entities/custody_dashboard.dart';
import '../domain/entities/custody_ledger_entry.dart';
import '../domain/entities/stock_item.dart';
import '../domain/entities/stock_request.dart';
import '../../../shared/utils/server_error_message.dart';

class CustodyRepository {
  final SupabaseClient? _client;

  CustodyRepository(this._client);

  SupabaseClient get _supabase {
    final SupabaseClient? c = _client;
    if (c == null) {
      throw const CustodyException(
        message: 'تعذّر الاتصال بالخادم. تحقق من الاتصال ثم أعد المحاولة.',
      );
    }
    return c;
  }

  // ═══════════════════════ إدارة (Admin) ═══════════════════════

  Future<List<CustodyRepSummary>> listReps(String companyId) async {
    final dynamic res = await _supabase.rpc(
      'admin_list_rep_custody',
      params: <String, dynamic>{'p_company_id': companyId},
    );
    return (res as List<dynamic>)
        .map((dynamic e) =>
            CustodyRepSummary.fromMap(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  /// نفس القايمة بس بأرقام الشاشة الجديدة: قيمة العهدة، مبيعات النهارده،
  /// التحصيل، وحالة الوردية — نداء واحد بدل 2×N.
  ///
  /// ملحوظة: النداء ده للمدير بس (owner/admin/manager)، فمسار المندوب نفسه
  /// (`ownCustodyDashboardProvider`) بيفضل على `admin_list_rep_custody`.
  Future<List<CustodyRepSummary>> overviewReps(String companyId) async {
    final dynamic res = await _supabase.rpc(
      'admin_rep_custody_overview',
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
    final dynamic res = await _supabase.rpc(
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

  /// حركات بضاعة عهدة المندوب بالقيمة والرصيد بعد كل حركة.
  Future<List<CustodyStockMovement>> getRepStockLedger({
    required String companyId,
    required String repId,
    DateTime? from,
    DateTime? to,
  }) async {
    final dynamic res = await _supabase.rpc(
      'admin_rep_custody_stock_ledger',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_rep_id': repId,
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
      },
    );
    return (res as List<dynamic>)
        .map((dynamic e) =>
            CustodyStockMovement.fromMap(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  /// عدد العملاء اللي حصّل منهم المندوب النهارده وإجمالي التحصيل.
  Future<CustodyCollectionSummary> getCollectionSummary({
    required String companyId,
    required String repId,
  }) async {
    final dynamic res = await _supabase.rpc(
      'admin_rep_collection_summary',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_rep_id': repId,
      },
    );
    final List<dynamic> rows = res as List<dynamic>;
    if (rows.isEmpty) {
      return const CustodyCollectionSummary(
        customersCount: 0,
        collectionsTotal: 0,
      );
    }
    return CustodyCollectionSummary.fromMap(
      rows.first as Map<String, dynamic>,
    );
  }

  Future<Map<String, dynamic>> grantCustody({
    required String companyId,
    required String repId,
  }) async {
    final dynamic res = await _supabase.rpc(
      'admin_grant_rep_custody',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_rep_id': repId,
      },
    );
    return res as Map<String, dynamic>;
  }


  /// تسليم/تحصيل لمندوب ربطه ناقص (نوعه «عهدة» ومفيش مخزن/خزنة عهدة).
  ///
  /// الدالتين على القاعدة بيقروا `sales_reps.warehouse_id` / `treasury_id`،
  /// فلو الربط ناقص بيرجعوا «المندوب ليس لديه مخزن عهدة» ومفيش أي مسار في
  /// الواجهة بيعمل المخزن. هنا بنجهّز العهدة بنفس دالة التفعيل الموجودة
  /// (`admin_grant_rep_custody`) وبنعيد المحاولة مرة واحدة — من غير أي تغيير
  /// في دوال القاعدة المشتركة.
  bool _isMissingCustody(Object error) {
    final String msg = error.toString();
    return msg.contains('has no custody warehouse') ||
        msg.contains('has no custody treasury');
  }

  Future<Map<String, dynamic>> transferCash({
    required String companyId,
    required String repId,
    required String direction,
    required double amount,
    String? notes,
  }) async {
    Future<Map<String, dynamic>> call() => _transferCashOnce(
          companyId: companyId,
          repId: repId,
          direction: direction,
          amount: amount,
          notes: notes,
        );
    try {
      return await call();
    } on Object catch (error) {
      if (!_isMissingCustody(error)) rethrow;
      await grantCustody(companyId: companyId, repId: repId);
      return call();
    }
  }

  Future<Map<String, dynamic>> _transferCashOnce({
    required String companyId,
    required String repId,
    required String direction,
    required double amount,
    String? notes,
  }) async {
    final dynamic res = await _supabase.rpc(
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

  Future<List<Map<String, dynamic>>> listWarehouses(String companyId) async {
    final dynamic res = await _supabase.rpc(
      'admin_list_warehouses',
      params: <String, dynamic>{'p_company_id': companyId},
    );
    return (res as List<dynamic>).cast<Map<String, dynamic>>();
  }

  Future<List<WarehouseStockItem>> listWarehouseStock({
    required String companyId,
    required String warehouseId,
  }) async {
    final dynamic res = await _supabase.rpc(
      'admin_list_warehouse_stock',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_warehouse_id': warehouseId,
      },
    );
    return (res as List<dynamic>)
        .map((dynamic e) =>
            WarehouseStockItem.fromMap(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> transferStock({
    required String companyId,
    required String repId,
    required String direction,
    required List<Map<String, dynamic>> items,
    String? notes,
  }) async {
    Future<Map<String, dynamic>> call() => _transferStockOnce(
          companyId: companyId,
          repId: repId,
          direction: direction,
          items: items,
          notes: notes,
        );
    try {
      return await call();
    } on Object catch (error) {
      if (!_isMissingCustody(error)) rethrow;
      await grantCustody(companyId: companyId, repId: repId);
      return call();
    }
  }

  Future<Map<String, dynamic>> _transferStockOnce({
    required String companyId,
    required String repId,
    required String direction,
    required List<Map<String, dynamic>> items,
    String? notes,
  }) async {
    final dynamic res = await _supabase.rpc(
      'custody_transfer_stock',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_rep_id': repId,
        'p_direction': direction,
        'p_items': items,
        'p_notes': notes,
      },
    );
    return res as Map<String, dynamic>;
  }

  /// رصيد الخزنة الرئيسية.
  ///
  /// الخزنة الرئيسية على مستوى **الشركة** مش الفرع (قرار محمد): الخزنة اللي
  /// `branch_id` بتاعها فاضي هي المقصودة. قبل كده كانت أول خزنة `kind='main'`
  /// بتتاخد مهما كان فرعها، فلو الشركة عندها أكتر من فرع كان الرقم بيتبع
  /// الفرع اللي جاي الأول في القايمة.
  Future<double> getMainTreasuryBalance(String companyId) async {
    final dynamic res = await _supabase.rpc(
      'admin_list_treasuries',
      params: <String, dynamic>{'p_company_id': companyId},
    );
    final List<Map<String, dynamic>> mains = <Map<String, dynamic>>[
      for (final dynamic t in res as List<dynamic>)
        if ((t as Map<String, dynamic>)['kind'] == 'main') t,
    ];
    if (mains.isEmpty) return 0;

    // الأولوية للخزنة الرئيسية على مستوى الشركة، وبعدها أي خزنة رئيسية
    // (شركة قديمة اتسجلت خزنتها بفرع).
    for (final Map<String, dynamic> row in mains) {
      if (row['branch_id'] == null) {
        return (row['balance'] as num?)?.toDouble() ?? 0;
      }
    }
    return (mains.first['balance'] as num?)?.toDouble() ?? 0;
  }

  Future<Map<String, dynamic>> seedMainTreasury({
    required String companyId,
    required double amount,
    String? notes,
  }) async {
    final dynamic res = await _supabase.rpc(
      '_seed_main_treasury',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_amount': amount,
        'p_notes': notes ?? 'رصيد افتتاحي',
      },
    );
    return res as Map<String, dynamic>;
  }

  Future<List<StockRequest>> adminListStockRequests(
      String companyId) async {
    final dynamic res = await _supabase.rpc(
      'admin_list_stock_requests',
      params: <String, dynamic>{'p_company_id': companyId},
    );
    return (res as List<dynamic>)
        .map((dynamic e) =>
            StockRequest.fromMap(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<void> adminApproveStockRequest({
    required String companyId,
    required String requestId,
    String? notes,
  }) async {
    await _supabase.rpc(
      'admin_approve_stock_request',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_request_id': requestId,
        'p_admin_notes': notes,
      },
    );
  }

  Future<void> adminRejectStockRequest({
    required String companyId,
    required String requestId,
    String? notes,
  }) async {
    await _supabase.rpc(
      'admin_reject_stock_request',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_request_id': requestId,
        'p_admin_notes': notes,
      },
    );
  }

  // ═══════════════════════ تقارير المندوب ═══════════════════════

  Future<Map<String, dynamic>> getRepReports({
    required String companyId,
    required String repId,
    required DateTime from,
    required DateTime to,
  }) async {
    final String fromStr = from.toIso8601String().split('T').first;
    final String toStr = to.toIso8601String().split('T').first;
    final dynamic res = await _supabase.rpc(
      'get_rep_reports',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_sales_rep_id': repId,
        'p_from_date': fromStr,
        'p_to_date': toStr,
      },
    );
    return (res is Map<String, dynamic>) ? res : <String, dynamic>{};
  }

  // ═══════════════════════ المندوب نفسه (Self) ═══════════════════════

  Future<CustodyDashboard?> getOwnDashboard(String companyId) async {
    try {
      final dynamic res = await _supabase.rpc(
        'get_rep_custody_dashboard',
        params: <String, dynamic>{'p_company_id': companyId},
      );
      if (res == null) return null;
      return CustodyDashboard.fromMap(res as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      if (e.message.contains('Not an active rep')) return null;
      rethrow;
    }
  }

  Future<List<CustodyLedgerEntry>> getOwnLedger({
    required String companyId,
    DateTime? from,
    DateTime? to,
  }) async {
    final dynamic res = await _supabase.rpc(
      'get_rep_custody_ledger_cash',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
      },
    );
    return (res as List<dynamic>)
        .map((dynamic e) =>
            CustodyLedgerEntry.fromMap(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<List<WarehouseStockItem>> getOwnStock(String companyId) async {
    final dynamic res = await _supabase.rpc(
      'get_rep_own_stock',
      params: <String, dynamic>{'p_company_id': companyId},
    );
    return (res as List<dynamic>)
        .map((dynamic e) =>
            WarehouseStockItem.fromMap(e as Map<String, dynamic>))
        .toList(growable: false);
  }
}

class CustodyException implements Exception {
  final String message;
  const CustodyException({required this.message});
  @override
  String toString() => message;
}

String translateCustodyError(Object error) {
  // رسالة السيرفر الحقيقية الأول (حد الباقة، قيود البيانات…)
  final String? server = serverMessageOf(error);
  if (server != null) return server;
  final String msg =
      error is CustodyException ? error.message : error.toString();
  // الرسالة اللي بتوصل للمستخدم عربي قصيرة، وده معناه إن نص الخطأ الحقيقي
  // بيضيع. من غير السطر ده كان أي خطأ غير معروف بيظهر «حدث خطأ غير متوقع.»
  // ومحدش يعرف سببه (تفعيل العهدة وقع كده: كان `cash_account_id` NOT NULL).
  AppLogger.warning('custody error: $msg');
  if (msg.contains('Insufficient source treasury balance') ||
      msg.contains('Insufficient rep treasury balance')) {
    return 'الرصيد النقدي غير كافٍ.';
  }
  if (msg.contains('Insufficient stock')) {
    return 'البضاعة غير كافية في المصدر.';
  }
  // A cash movement now needs an open shift. Say that in Arabic instead of
  // letting the database's shift_required reach the screen as a technical error.
  if (msg.contains('shift_required') ||
      msg.contains('has no open shift') ||
      msg.contains('A cash movement was refused')) {
    return 'افتح وردية أولاً، ثم أعد العملية.';
  }
  if (msg.contains('shift_previous_day_open')) {
    return 'فيه وردية مفتوحة من يوم سابق. اقفلها أولاً ثم أعد العملية.';
  }
  // تريجر block_duplicate_stock_request بيرفض نفس المندوب بنفس البنود
  // وهو لسه pending (كود 23505).
  if (msg.contains('duplicate of stock request')) {
    return 'فيه طلب توريد مفتوح لنفس المندوب بنفس الأصناف — '
        'استنى الموافقة عليه أو عدّل الكميات.';
  }
  // رسايل إنشاء الطلب بالنيابة (مايغريشن 100).
  if (msg.contains('Not allowed to create a stock request for another rep')) {
    return 'مالكش صلاحية تعمل طلب لمندوب تاني.';
  }
  if (msg.contains('Rep not found or not active')) {
    return 'المندوب مش موجود أو مش نشط.';
  }
  if (msg.contains('Empty items')) {
    return 'الطلب مفيهوش أصناف.';
  }
  if (msg.contains('Permission denied')) {
    return 'لا تملك صلاحية لهذه العملية.';
  }
  if (msg.contains('no custody treasury') ||
      msg.contains('has no custody treasury')) {
    return 'المندوب غير مجهّز — فعّل العهدة أولاً.';
  }
  if (msg.contains('has no custody warehouse')) {
    return 'المندوب ليس لديه مخزن عهدة.';
  }
  if (msg.contains('No active cash_account')) {
    return 'لا توجد خزينة نشطة للشركة.';
  }
  if (msg.contains('Amount must be positive')) {
    return 'المبلغ يجب أن يكون أكبر من صفر.';
  }
  if (msg.contains('Invalid direction')) {
    return 'نوع العملية غير صالح.';
  }
  if (msg.contains('Not an active rep')) {
    return 'هذا الحساب ليس مندوباً نشطاً.';
  }
  if (msg.contains('Connection') || msg.contains('SocketException')) {
    return 'تعذّر الاتصال بالخادم.';
  }
  // تفعيل العهدة بيعمل خزنة، والخزنة على القاعدة الحية بتحتاج حساب نقدي
  // (`treasuries.cash_account_id NOT NULL`). الرسالة الخام
  // `null value in column "cash_account_id" ... violates not-null constraint`
  // كانت بتوصل «حدث خطأ غير متوقع.».
  if (msg.contains('cash_account_id') && msg.contains('null value')) {
    return 'تعذّر تفعيل العهدة: الخزنة محتاجة حساب نقدي. '
        'كلّم الدعم — الإعداد ناقص على السيرفر.';
  }
  if (msg.contains('treasuries_cash_account_unique')) {
    return 'الحساب النقدي مربوط بخزنة تانية. كلّم الدعم.';
  }
  // اسم المخزن «مخزن عهدة <اسم المندوب>» بيتكرر لو فيه مخزن قديم بنفس الاسم.
  if (msg.contains('warehouses_unique_name_per_company') ||
      msg.contains('duplicate key value')) {
    return 'فيه مخزن بنفس الاسم بالفعل. غيّر اسم المندوب أو احذف المخزن القديم.';
  }
  if (msg.contains('not found for company')) {
    return 'المندوب مش تابع للشركة دي.';
  }
  // مفيش نص معروف، بس فيه كود SQLSTATE: بنقول نوع المشكلة بالكود بدل
  // «حدث خطأ غير متوقع» اللي مش بتقول للمستخدم يعمل إيه.
  // النص الخام بيفضل في اللوج (AppLogger فوق).
  final String? sqlState = error is PostgrestException ? error.code : null;
  switch (sqlState) {
    case '23502':
      return 'بيانات ناقصة في الإعداد (خزنة/حساب نقدي). راجع إعداد العهدة مع الدعم.';
    case '23503':
      return 'فيه بيانات مربوطة مش موجودة. راجع الإعداد وأعد المحاولة.';
    case '23505':
      return 'فيه حاجة مكررة بنفس الاسم. احذف القديم أو غيّر الاسم.';
    case '23514':
      return 'القيمة مرفوضة. راجع البيانات وأعد المحاولة.';
    case '42501':
      return 'مالكش صلاحية للحركة دي.';
  }
  return 'حدث خطأ غير متوقع.';
}
