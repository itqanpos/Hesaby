// lib/features/suppliers/data/datasources/supplier_remote_datasource.dart

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../purchases/domain/purchase_paid_totals.dart';
import '../../domain/entities/supplier_stats.dart';
import '../../domain/repositories/supplier_repository.dart';
import '../models/supplier_model.dart';

/// Thin wrapper around the Supabase queries for the `suppliers` table.
///
/// This is the only file within the suppliers feature that talks to
/// Supabase directly. Everything above this class deals with
/// [SupplierModel] and never sees Supabase types.
///
/// Tenant isolation is enforced by Row Level Security:
/// * `select from suppliers` only returns rows of companies where the
///   current user has an active membership.
/// * `insert / update / delete` only succeed on rows of companies where
///   the current user holds an owner / admin / manager role.
///
/// The data source therefore never accepts a `userId` and never trusts a
/// client-supplied identity. The active identity is always `auth.uid()`,
/// evaluated inside the database.
class SupplierRemoteDataSource {
  const SupplierRemoteDataSource(this._client);

  /// Active Supabase client, or `null` when Supabase was not initialised.
  final SupabaseClient? _client;

  /// Whether this data source can perform remote queries.
  bool get isAvailable => _client != null;

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  /// Returns suppliers of [companyId], ordered by name.
  ///
  /// When [includeInactive] is `false`, rows with `is_active = false` are
  /// omitted on the server side.
  Future<List<SupplierModel>> listSuppliers(
    String companyId, {
    required bool includeInactive,
  }) async {
    final SupabaseClient client = _requireClient();

    // `var` infers `PostgrestFilterBuilder<PostgrestList>`. Reassignment is
    // used because the filter is applied conditionally.
    var query = client.from('suppliers').select().eq('company_id', companyId);

    if (!includeInactive) {
      query = query.eq('is_active', true);
    }

    final List<Map<String, dynamic>> rows =
        await query.order('name', ascending: true);

    return rows.map(SupplierModel.fromMap).toList(growable: false);
  }

  /// Returns the supplier with [supplierId], or throws if inaccessible.
  ///
  /// PostgREST raises `PGRST116` when no row matches; the repository maps
  /// that to [SupplierFailureType.notFound].
  Future<SupplierModel> getSupplier(String supplierId) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> row = await client
        .from('suppliers')
        .select()
        .eq('id', supplierId)
        .single();

    return SupplierModel.fromMap(row);
  }

  // ---------------------------------------------------------------------------
  // Writes
  // ---------------------------------------------------------------------------

  /// Inserts a new supplier and returns the created row.
  Future<SupplierModel> createSupplier({
    required String companyId,
    required String name,
    String? code,
    String? phone,
    String? email,
    String? address,
    String? notes,
  }) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> payload = <String, dynamic>{
      'company_id': companyId,
      'name': name.trim(),
      if (code != null && code.trim().isNotEmpty) 'code': code.trim(),
      if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      if (address != null && address.trim().isNotEmpty)
        'address': address.trim(),
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
    };

    final Map<String, dynamic> row = await client
        .from('suppliers')
        .insert(payload)
        .select()
        .single();

    return SupplierModel.fromMap(row);
  }

  /// Updates an existing supplier and returns the updated row.
  ///
  /// Only the fields that are non-null are sent, except for the five
  /// nullable fields that carry an explicit `clear*` flag to disambiguate
  /// "leave as is" from "set to null".
  Future<SupplierModel> updateSupplier({
    required String supplierId,
    String? name,
    String? code,
    bool clearCode = false,
    String? phone,
    bool clearPhone = false,
    String? email,
    bool clearEmail = false,
    String? address,
    bool clearAddress = false,
    String? notes,
    bool clearNotes = false,
    bool? isActive,
  }) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> payload = <String, dynamic>{
      if (name != null) 'name': name.trim(),
      if (clearCode) 'code': null,
      if (!clearCode && code != null) 'code': code.trim(),
      if (clearPhone) 'phone': null,
      if (!clearPhone && phone != null) 'phone': phone.trim(),
      if (clearEmail) 'email': null,
      if (!clearEmail && email != null) 'email': email.trim(),
      if (clearAddress) 'address': null,
      if (!clearAddress && address != null) 'address': address.trim(),
      if (clearNotes) 'notes': null,
      if (!clearNotes && notes != null) 'notes': notes.trim(),
      if (isActive != null) 'is_active': isActive,
    };

    final Map<String, dynamic> row = await client
        .from('suppliers')
        .update(payload)
        .eq('id', supplierId)
        .select()
        .single();

    return SupplierModel.fromMap(row);
  }

  /// Deletes the supplier with [supplierId].
  Future<void> deleteSupplier(String supplierId) async {
    final SupabaseClient client = _requireClient();

    await client.from('suppliers').delete().eq('id', supplierId);
  }

  // ---------------------------------------------------------------------------
  // Aggregates
  // ---------------------------------------------------------------------------

  /// Counts the suppliers of [companyId] with a single lightweight query.
  ///
  /// RLS applies the tenant boundary transparently.
  Future<SupplierCountSummary> loadCounts(String companyId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await client
        .from('suppliers')
        .select('id, is_active')
        .eq('company_id', companyId);

    int active = 0;
    int inactive = 0;
    for (final Map<String, dynamic> row in rows) {
      final Object? flag = row['is_active'];
      final bool isActive = flag is bool ? flag : true;
      if (isActive) {
        active++;
      } else {
        inactive++;
      }
    }

    return SupplierCountSummary(
      total: rows.length,
      active: active,
      inactive: inactive,
    );
  }

  /// Aggregates confirmed purchases and payments per supplier.
  ///
  /// Two queries are issued in total and summed in Dart, so the suppliers
  /// list costs two round-trips instead of one per supplier.
  Future<Map<String, SupplierTotals>> loadBalances(String companyId) async {
    final SupabaseClient client = _requireClient();

    // Drafts and cancelled purchases do not affect the running balance.
    //
    // PostgREST caps a response at 1000 rows by default, so a bare select
    // silently under-counts a company with more purchases than that: the
    // balance looks smaller than it is with nothing to show it was truncated.
    // Page through everything instead, ordered by id so the pages are stable.
    final List<Map<String, dynamic>> purchases = await _pageAll(
      (int from, int to) => client
          .from('purchases')
          // paid_amount هو المدفوع وقت إنشاء الفاتورة. من غيره الشاشة كانت
          // بتتجاهل أي دفعة اتسجلت مع الفاتورة وتقول إن كل المبلغ مستحق.
          .select('id, supplier_id, total, paid_amount')
          .eq('company_id', companyId)
          .eq('status', 'confirmed')
          .order('id')
          .range(from, to),
    );

    final List<Map<String, dynamic>> payments = await _pageAll(
      (int from, int to) => client
          .from('supplier_payments')
          // notes محتاجينها عشان نستثني الصف اللي بينسخ `paid_amount`،
          // وإلا الدفعة الأولى بتتحسب مرتين.
          .select('supplier_id, purchase_id, amount, notes')
          .eq('company_id', companyId)
          .order('id')
          .range(from, to),
    );

    final Map<String, double> purchased = <String, double>{};
    final Map<String, int> purchaseCount = <String, int>{};
    for (final Map<String, dynamic> row in purchases) {
      final Object? id = row['supplier_id'];
      if (id is! String) continue;
      purchased[id] = (purchased[id] ?? 0) + _parseAmount(row['total']);
      purchaseCount[id] = (purchaseCount[id] ?? 0) + 1;
    }

    // نفس تعريف شاشة المشتريات بالظبط: paid_amount + الدفعات المسجلة بعد
    // الإنشاء. الدالة مشتركة في الـdomain، فالشاشتين مستحيل يختلفوا.
    final Map<String, double> paidTotals = paidTotalsBySupplier(
      purchases: <({String purchaseId, String supplierId, double paidAmount})>[
        for (final Map<String, dynamic> row in purchases)
          if (row['supplier_id'] is String && row['id'] is String)
            (
              purchaseId: row['id'] as String,
              supplierId: row['supplier_id'] as String,
              paidAmount: _parseAmount(row['paid_amount']),
            ),
      ],
      payments: <
          ({
            String supplierId,
            String? purchaseId,
            double amount,
            String? notes,
          })>[
        for (final Map<String, dynamic> row in payments)
          if (row['supplier_id'] is String)
            (
              supplierId: row['supplier_id'] as String,
              purchaseId: row['purchase_id'] as String?,
              amount: _parseAmount(row['amount']),
              notes: row['notes'] as String?,
            ),
      ],
    );

    // Confirmed purchase returns lower the debt too. Without them the
    // supplier looks owed every pound of goods ever sent back.
    final List<Map<String, dynamic>> returns = await _pageAll(
      (int from, int to) => client
          .from('purchase_returns')
          .select('supplier_id, total')
          .eq('company_id', companyId)
          .eq('status', 'confirmed')
          .order('id')
          .range(from, to),
    );

    final Map<String, double> paid = <String, double>{};
    for (final Map<String, dynamic> row in payments) {
      final Object? id = row['supplier_id'];
      if (id is! String) continue;
      paid[id] = (paid[id] ?? 0) + _parseAmount(row['amount']);
    }

    final Map<String, double> returned = <String, double>{};
    for (final Map<String, dynamic> row in returns) {
      final Object? id = row['supplier_id'];
      if (id is! String) continue;
      returned[id] = (returned[id] ?? 0) + _parseAmount(row['total']);
    }

    final Set<String> ids = <String>{
      ...purchased.keys,
      ...paidTotals.keys,
      ...returned.keys,
    };

    return <String, SupplierTotals>{
      for (final String id in ids)
        id: SupplierTotals(
          purchased: purchased[id] ?? 0,
          paid: paidTotals[id] ?? 0,
          returned: returned[id] ?? 0,
          purchaseCount: purchaseCount[id] ?? 0,
        ),
    };
  }

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  SupabaseClient _requireClient() {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const SupplierException(
        type: SupplierFailureType.unknown,
        cause: _supabaseUnavailableMessage,
      );
    }
    return client;
  }

  static const String _supabaseUnavailableMessage =
      'Supabase client is not initialised.';

  /// `numeric` columns may arrive as a number or as a string.
  /// Rows per request when paging. PostgREST's default cap is 1000.
  static const int _pageSize = 1000;

  /// Reads every row a query matches, page by page.
  ///
  /// A bare `select` stops at the server's row cap and says nothing about it,
  /// which turns "the company has more rows than the cap" into a quietly wrong
  /// total.
  static Future<List<Map<String, dynamic>>> _pageAll(
    Future<List<Map<String, dynamic>>> Function(int from, int to) fetchPage,
  ) async {
    final List<Map<String, dynamic>> all = <Map<String, dynamic>>[];
    int from = 0;
    while (true) {
      final List<Map<String, dynamic>> rows =
          await fetchPage(from, from + _pageSize - 1);
      all.addAll(rows);
      if (rows.length < _pageSize) break;
      from += _pageSize;
    }
    return all;
  }

  static double _parseAmount(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }
}
