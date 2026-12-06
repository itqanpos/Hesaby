// lib/features/admin/data/repositories/admin_companies_directory_repository.dart

// Only the client and the typed error: the full import also exports
// storage_client's StorageException, which collides with ours below.
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/logger.dart';
import '../models/admin_company_directory.dart';

/// Reads and writes the company directory used by the admin screens.
///
/// The tab and its dialogs used to talk to Supabase directly: no typed
/// errors, no logging, and the renewal flow wrote the payment row and the
/// company row as two independent requests. Every call now goes through
/// here, failures leave a log line and surface as an [AppException], and the
/// renewal prefers the single `admin_renew_subscription` RPC.
class AdminCompaniesDirectoryRepository {
  const AdminCompaniesDirectoryRepository(this._client);

  final SupabaseClient _client;

  /// Companies on the platform, newest first.
  ///
  /// [limit] bounds the read with a server-side range. Without it the whole
  /// table came down in one request, which gets slower every month.
  Future<List<AdminCompanyDirectoryEntry>> fetchCompanies({int? limit}) async {
    final List<dynamic> rows;
    try {
      if (limit == null) {
        rows = await _client
            .from('companies')
            .select()
            .order('created_at', ascending: false);
      } else {
        rows = await _client
            .from('companies')
            .select()
            .order('created_at', ascending: false)
            .range(0, limit - 1);
      }
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل قائمة الشركات', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تحميل قائمة الشركات.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    return <AdminCompanyDirectoryEntry>[
      for (final dynamic row in rows)
        if (row is Map<String, dynamic>)
          AdminCompanyDirectoryEntry.fromMap(row),
    ];
  }

  /// The plans a company can be renewed onto.
  Future<List<AdminSubscriptionPlan>> fetchPlans() async {
    final List<dynamic> rows;
    try {
      rows = await _client.from('subscription_plans').select();
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل خطط الاشتراك', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تحميل خطط الاشتراك.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    return <AdminSubscriptionPlan>[
      for (final dynamic row in rows)
        if (row is Map<String, dynamic>) AdminSubscriptionPlan.fromMap(row),
    ];
  }

  /// Activates or suspends one company.
  Future<void> setCompanyActive({
    required String companyId,
    required bool isActive,
    String? suspensionReason,
  }) async {
    try {
      await _client.from('companies').update(<String, dynamic>{
        'is_active': isActive,
        'suspension_reason': isActive ? null : suspensionReason,
      }).eq('id', companyId);
    } catch (error, stackTrace) {
      AppLogger.error(
        'تعذّر ${isActive ? 'تفعيل' : 'إيقاف'} الشركة $companyId',
        error,
        stackTrace,
      );
      throw StorageException(
        message: isActive
            ? 'تعذّر تفعيل الشركة.'
            : 'تعذّر إيقاف الشركة.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Records a payment and extends the company's subscription.
  ///
  /// Uses the `admin_renew_subscription` RPC, which writes both rows inside
  /// one transaction. While that function has not been applied to the
  /// database yet, this falls back to the previous two writes and logs that
  /// the fallback ran: the fallback is not atomic, so a failure between the
  /// two leaves a payment row without a renewal.
  Future<void> renewSubscription({
    required String companyId,
    required AdminSubscriptionPlan plan,
    required DateTime now,
    DateTime? currentEnd,
    String? tier,
  }) async {
    final DateTime? expiry = subscriptionExpiryFor(
      plan: plan,
      now: now,
      currentEnd: currentEnd,
    );
    final String note = renewalNote(plan: plan, expiry: expiry);

    try {
      await _client.rpc(
        'admin_renew_subscription',
        params: renewalRpcParams(
          companyId: companyId,
          plan: plan,
          expiry: expiry,
          tier: tier,
        ),
      );
      return;
    } catch (error, stackTrace) {
      if (!_isMissingFunction(error)) {
        AppLogger.error(
          'تعذّر تجديد اشتراك الشركة $companyId',
          error,
          stackTrace,
        );
        throw StorageException(
          message: _storageMessage(error, 'تعذّر تجديد الاشتراك.'),
          cause: error,
          stackTrace: stackTrace,
        );
      }
      AppLogger.warning(
        'RPC admin_renew_subscription غير موجود في قاعدة البيانات، '
        'تم الرجوع إلى عمليتي الكتابة المنفصلتين (غير ذرّيتين).',
      );
    }

    try {
      await _client.from('subscription_payments').insert(<String, dynamic>{
        'company_id': companyId,
        'amount': plan.price,
        'payment_method': 'cash',
        'notes': note,
        'created_by': _client.auth.currentUser?.id,
      });
      await _client
          .from('companies')
          .update(renewalCompanyUpdate(plan: plan, expiry: expiry))
          .eq('id', companyId);
    } catch (error, stackTrace) {
      AppLogger.error(
        'فشل مسار التجديد الاحتياطي للشركة $companyId',
        error,
        stackTrace,
      );
      throw StorageException(
        message: _storageMessage(
          error,
          'تعذّر تجديد الاشتراك. راجع سجل المدفوعات قبل إعادة المحاولة.',
        ),
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// The newest renewal payment per company, for the "آخر تجديد" line on the
  /// subscription card.
  ///
  /// One query for the whole list instead of one per card: rows come back
  /// newest first, so the first row seen for a company is its last renewal.
  Future<Map<String, DateTime>> fetchLatestRenewals() async {
    final List<dynamic> rows;
    try {
      rows = await _client
          .from('subscription_payments')
          .select('company_id, created_at')
          .order('created_at', ascending: false)
          .limit(1000);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل آخر تجديد للشركات', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تحميل سجل التجديد.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    final Map<String, DateTime> latest = <String, DateTime>{};
    for (final dynamic row in rows) {
      if (row is! Map<String, dynamic>) continue;
      final String? companyId = row['company_id'] as String?;
      final DateTime? at = DateTime.tryParse(
        (row['created_at'] as String?) ?? '',
      );
      if (companyId == null || at == null) continue;
      latest.putIfAbsent(companyId, () => at);
    }
    return latest;
  }

  /// Payments already recorded for one company, newest first.
  Future<List<AdminCompanyPayment>> fetchPayments(String companyId) async {
    final List<dynamic> rows;
    try {
      rows = await _client
          .from('subscription_payments')
          .select()
          .eq('company_id', companyId)
          .order('created_at', ascending: false);
    } catch (error, stackTrace) {
      AppLogger.error(
        'تعذّر تحميل مدفوعات الشركة $companyId',
        error,
        stackTrace,
      );
      throw NetworkException(
        message: 'تعذّر تحميل سجل المدفوعات.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    return <AdminCompanyPayment>[
      for (final dynamic row in rows)
        if (row is Map<String, dynamic>) AdminCompanyPayment.fromMap(row),
    ];
  }

  /// Records a payment that is not tied to a plan (cash, card or bank).
  Future<void> addPayment({
    required String companyId,
    required double amount,
    required String method,
    String? notes,
  }) async {
    try {
      await _client.from('subscription_payments').insert(<String, dynamic>{
        'company_id': companyId,
        'amount': amount,
        'payment_method': method,
        'notes': notes,
      });
    } catch (error, stackTrace) {
      AppLogger.error(
        'تعذّر حفظ دفعة للشركة $companyId',
        error,
        stackTrace,
      );
      throw StorageException(
        message: 'تعذّر حفظ الدفعة.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Postgres has something specific to say (a policy, a constraint); keep it
  /// so the admin can act on it instead of a generic failure.
  static String _storageMessage(Object error, String fallback) =>
      error is PostgrestException ? '$fallback ${error.message}' : fallback;

  /// True when Postgres reports that the RPC does not exist yet.
  ///
  /// 42883 is `undefined_function`; PGRST202 is PostgREST's "no such
  /// function in the schema cache".
  static bool _isMissingFunction(Object error) {
    if (error is! PostgrestException) return false;
    if (error.code == '42883' || error.code == 'PGRST202') return true;
    final String message = error.message.toLowerCase();
    return message.contains('could not find the function') ||
        message.contains('does not exist');
  }
}
