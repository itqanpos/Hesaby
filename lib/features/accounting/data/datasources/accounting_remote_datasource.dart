// lib/features/accounting/data/datasources/accounting_remote_datasource.dart

import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

import '../../../../core/utils/logger.dart';
import '../../domain/repositories/accounting_repository.dart';

/// Thin wrapper over the accounting tables and functions.
///
/// Reads go straight to the tables (RLS limits them to the caller's company);
/// writes go through the functions, because the tables themselves are
/// read-only for the app.
class AccountingRemoteDataSource {
  const AccountingRemoteDataSource(this._client);

  final SupabaseClient? _client;

  bool get isAvailable => _client != null;

  SupabaseClient get _requireClient {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const AccountingException('مفيش اتصال بالسيرفر.');
    }
    return client;
  }

  static String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  static String _timestamp(DateTime value) => value.toUtc().toIso8601String();

  /// صلاحية مرفوضة من السيرفر (42501): رسالة عربية مفهومة بدل
  /// `permission denied for function ...` الخام. بتحصل لما الصلاحية تتغير
  /// والشاشة مفتوحة عند عضو، أو لو حد نده الدالة من برّه التطبيق.
  static const String permissionDeniedMessage =
      'مش عندك صلاحية تعديل المحاسبة.';

  static Never _fail(Object error, String fallback) {
    AppLogger.error(fallback, error);
    if (error is AccountingException) {
      throw error;
    }
    if (error is PostgrestException && error.code == '42501') {
      throw const AccountingException(permissionDeniedMessage);
    }
    throw AccountingException(fallback);
  }

  Future<List<Map<String, dynamic>>> fetchAccounts(String companyId) async {
    try {
      final dynamic rows = await _requireClient
          .from('gl_accounts')
          .select(
            'id, code, name, kind, normal_side, is_postable, is_active, '
            'parent:gl_accounts!parent_id(code)',
          )
          .eq('company_id', companyId)
          .order('code');
      return _rows(rows);
    } catch (error) {
      _fail(error, 'تعذّر تحميل دليل الحسابات.');
    }
  }

  Future<List<Map<String, dynamic>>> fetchEntries({
    required String companyId,
    required DateTime from,
    required DateTime to,
    required int limit,
  }) async {
    try {
      final dynamic rows = await _requireClient
          .from('gl_journal_entries')
          .select(
            'id, entry_no, entry_date, memo, source_type, status, reversal_of',
          )
          .eq('company_id', companyId)
          .gte('entry_date', _timestamp(from))
          .lte('entry_date', _timestamp(to))
          .order('entry_no', ascending: false)
          .limit(limit);
      return _rows(rows);
    } catch (error) {
      _fail(error, 'تعذّر تحميل دفتر اليومية.');
    }
  }

  Future<List<Map<String, dynamic>>> fetchLines({
    required String companyId,
    required List<String> entryIds,
  }) async {
    if (entryIds.isEmpty) {
      return const <Map<String, dynamic>>[];
    }
    try {
      final dynamic rows = await _requireClient
          .from('gl_journal_lines')
          .select(
            'entry_id, debit, credit, memo, party_type, '
            'account:gl_accounts!account_id(code, name)',
          )
          .eq('company_id', companyId)
          .inFilter('entry_id', entryIds)
          .order('line_no');
      return _rows(rows);
    } catch (error) {
      _fail(error, 'تعذّر تحميل سطور القيود.');
    }
  }

  Future<List<Map<String, dynamic>>> accountLedger({
    required String companyId,
    required String accountCode,
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final dynamic result = await _requireClient.rpc(
        'gl_account_ledger',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_account_code': accountCode,
          'p_from': _date(from),
          'p_to': _date(to),
        },
      );
      return _rows(result);
    } catch (error) {
      _fail(error, 'تعذّر تحميل دفتر الأستاذ.');
    }
  }

  Future<List<Map<String, dynamic>>> trialBalance({
    required String companyId,
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final dynamic result = await _requireClient.rpc(
        'gl_trial_balance',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_from': _date(from),
          'p_to': _date(to),
        },
      );
      return _rows(result);
    } catch (error) {
      _fail(error, 'تعذّر حساب ميزان المراجعة.');
    }
  }

  Future<List<Map<String, dynamic>>> balanceSheet({
    required String companyId,
    required DateTime asOf,
  }) async {
    try {
      final dynamic result = await _requireClient.rpc(
        'gl_balance_sheet',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_as_of': _date(asOf),
        },
      );
      return _rows(result);
    } catch (error) {
      _fail(error, 'تعذّر حساب الميزانية.');
    }
  }

  Future<List<Map<String, dynamic>>> incomeStatement({
    required String companyId,
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final dynamic result = await _requireClient.rpc(
        'gl_income_statement',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_from': _date(from),
          'p_to': _date(to),
        },
      );
      return _rows(result);
    } catch (error) {
      _fail(error, 'تعذّر حساب قائمة الدخل.');
    }
  }

  Future<Map<String, dynamic>> vatReport({
    required String companyId,
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final dynamic result = await _requireClient.rpc(
        'gl_vat_report',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_from': _date(from),
          'p_to': _date(to),
        },
      );
      return Map<String, dynamic>.from(result as Map<dynamic, dynamic>);
    } catch (error) {
      _fail(error, 'تعذّر حساب ضريبة القيمة المضافة.');
    }
  }

  Future<int> fiscalYearStartMonth(String companyId) async {
    try {
      final Map<String, dynamic>? row = await _requireClient
          .from('company_settings')
          .select('fiscal_year_start_month')
          .eq('company_id', companyId)
          .maybeSingle();
      final Object? month = row == null ? null : row['fiscal_year_start_month'];
      return (month as num?)?.toInt() ?? 1;
    } catch (error) {
      _fail(error, 'تعذّر قراءة بداية السنة المالية.');
    }
  }

  Future<void> setFiscalYearStartMonth(String companyId, int month) async {
    try {
      await _requireClient.rpc(
        'gl_set_fiscal_year',
        params: <String, dynamic>{'p_company_id': companyId, 'p_month': month},
      );
    } catch (error) {
      _fail(error, 'تعذّر حفظ بداية السنة المالية.');
    }
  }

  Future<void> createAccount({
    required String companyId,
    required String code,
    required String name,
    required String kind,
    required String normalSide,
    String? parentCode,
  }) async {
    try {
      await _requireClient.rpc(
        'gl_create_account',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_code': code,
          'p_name': name,
          'p_kind': kind,
          'p_normal_side': normalSide,
          'p_parent_code': parentCode,
        },
      );
    } catch (error) {
      _fail(error, 'تعذّر إضافة الحساب.');
    }
  }

  Future<void> updateAccount({
    required String accountId,
    required String name,
    required bool isActive,
  }) async {
    try {
      await _requireClient.rpc(
        'gl_update_account',
        params: <String, dynamic>{
          'p_account_id': accountId,
          'p_name': name,
          'p_is_active': isActive,
        },
      );
    } catch (error) {
      _fail(error, 'تعذّر تعديل الحساب.');
    }
  }

  Future<String> postManualEntry({
    required String companyId,
    required DateTime date,
    required String memo,
    required List<Map<String, Object?>> lines,
    required String clientUuid,
  }) async {
    try {
      final dynamic result = await _requireClient.rpc(
        'gl_post_manual_entry',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_entry_date': _timestamp(date),
          'p_memo': memo,
          'p_lines': lines,
          'p_client_uuid': clientUuid,
        },
      );
      return result is String ? result : '$result';
    } catch (error) {
      _fail(error, 'تعذّر ترحيل القيد. راجع الحسابات والتوازن.');
    }
  }

  Future<void> reverseEntry(String entryId) async {
    try {
      await _requireClient.rpc(
        'gl_reverse_entry',
        params: <String, dynamic>{'p_entry_id': entryId},
      );
    } catch (error) {
      _fail(error, 'تعذّر عكس القيد.');
    }
  }

  /// Normalises what the client returned into plain maps.
  ///
  /// A select comes back as the client's own list/map types, and an embedded
  /// resource can come back as an object or as a one-element list. Casting the
  /// result straight to List<Map<String, dynamic>> throws at runtime on the
  /// web build, so every row is converted here instead.
  Future<List<Map<String, dynamic>>> postingErrors(String companyId) async {
    try {
      final dynamic rows = await _requireClient
          .from('gl_posting_errors')
          .select('id, source_type, source_id, message, created_at')
          .eq('company_id', companyId)
          .order('created_at', ascending: false)
          .limit(200);
      return _rows(rows);
    } catch (error) {
      _fail(error, 'تعذّر تحميل أخطاء الترحيل.');
    }
  }

  /// رصيد حساب «حركات خزنة غير مصنفة» (1299).
  ///
  /// أي حركة خزنة يدوية بتترحّل على الحساب ده عشان الدفتر يتوازن. الرصيد
  /// المفروض يفضل صفر؛ لو مش صفر يبقى فيه حركات محتاجة تصنيف من المحاسب.
  /// حركات الخزنة اللي مالهاش قيد، مجمّعة بنوع المصدر.
  Future<List<Map<String, dynamic>>> unpostedCashMovements(
    String companyId,
  ) async {
    try {
      final dynamic result = await _requireClient.rpc(
        'gl_unposted_cash_movements',
        params: <String, dynamic>{'p_company_id': companyId},
      );
      return _rows(result);
    } catch (error) {
      _fail(error, 'تعذّر تحميل الحركات اللي بلا قيد.');
    }
  }

  Future<double> unclassifiedCashBalance(String companyId) async {
    try {
      final dynamic value = await _requireClient.rpc(
        'gl_unclassified_cash_balance',
        params: <String, dynamic>{'p_company_id': companyId},
      );
      if (value is num) return value.toDouble();
      return double.tryParse('${value ?? ''}') ?? 0;
    } catch (error) {
      _fail(error, 'تعذّر تحميل رصيد الحركات غير المصنفة.');
    }
  }

  Future<void> retryPosting({
    required String companyId,
    required String sourceType,
    required String sourceId,
  }) async {
    try {
      await _requireClient.rpc(
        'gl_retry_posting',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_source_type': sourceType,
          'p_source_id': sourceId,
        },
      );
    } catch (error) {
      _fail(error, 'لسه مش قادر يترحّل. السبب زي ما هو في الرسالة.');
    }
  }

  Future<List<Map<String, dynamic>>> openingBalances(String companyId) async {
    try {
      final dynamic result = await _requireClient.rpc(
        'gl_opening_balances',
        params: <String, dynamic>{'p_company_id': companyId},
      );
      return _rows(result);
    } catch (error) {
      _fail(error, 'تعذّر قراءة الأرصدة الافتتاحية.');
    }
  }

  /// سطور القيد الافتتاحي بالكود والاسم.
  ///
  /// `gl_opening_balances` بترجّع الإجماليين بس، فمن غير الدالة دي الشاشة
  /// بتوري «مرحّل» من غير ما تعرف المخزون ولا العملاء ولا النقدية.
  Future<List<Map<String, dynamic>>> openingLines(String companyId) async {
    try {
      final dynamic result = await _requireClient.rpc(
        'gl_opening_lines',
        params: <String, dynamic>{'p_company_id': companyId},
      );
      return _rows(result);
    } catch (error) {
      _fail(error, 'تعذّر قراءة سطور الأرصدة الافتتاحية.');
    }
  }

  Future<String> postOpeningBalances({
    required String companyId,
    required List<Map<String, Object?>> lines,
    DateTime? asOf,
  }) async {
    try {
      final dynamic result = await _requireClient.rpc(
        'gl_post_opening_balances',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_lines': lines,
          'p_as_of': asOf == null ? null : _date(asOf),
        },
      );
      return result is String ? result : '$result';
    } catch (error) {
      _fail(error, 'تعذّر ترحيل الأرصدة الافتتاحية. راجع التوازن.');
    }
  }

  static List<Map<String, dynamic>> _rows(dynamic result) {
    if (result is! List) {
      return const <Map<String, dynamic>>[];
    }
    final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
    for (final Object? item in result) {
      if (item is Map<String, dynamic>) {
        rows.add(item);
      } else if (item is Map) {
        rows.add(item.map((Object? key, Object? value) =>
            MapEntry<String, dynamic>('$key', value)));
      }
    }
    return rows;
  }
}
