// lib/features/sales/data/datasources/sales_remote_datasource.dart

import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

import '../../../../core/utils/logger.dart';

import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/sale_payment.dart';
import '../../domain/entities/sale_return.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../domain/sale_payment_legs.dart';
import '../models/customer_adjustment_model.dart';
import '../models/customer_payment_model.dart';
import '../models/sale_models.dart';
import '../models/sale_payment_model.dart';
import '../models/sale_return_model.dart';
import '../sale_rpc_capability.dart';

/// Thin wrapper around the Supabase queries for `customers`,
/// `customer_payments`, `customer_balance_adjustments`, `sales`,
/// `sale_items`, `sale_returns` and `sale_return_items`.
class SalesRemoteDataSource {
  const SalesRemoteDataSource(this._client);

  final SupabaseClient? _client;

  bool get isAvailable => _client != null;

  static const int defaultLimit = 100;

  // ===========================================================================
  // CUSTOMERS
  // ===========================================================================

  Future<List<CustomerModel>> listCustomers(
    String companyId, {
    required bool includeInactive,
  }) async {
    final SupabaseClient client = _requireClient();

    var query = client.from('customers').select().eq('company_id', companyId);

    if (!includeInactive) {
      query = query.eq('is_active', true);
    }

    final List<Map<String, dynamic>> rows =
        await query.order('name', ascending: true);

    return rows.map(CustomerModel.fromMap).toList(growable: false);
  }

  Future<CustomerModel> getCustomer(String customerId) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> row = await client
        .from('customers')
        .select()
        .eq('id', customerId)
        .single();

    return CustomerModel.fromMap(row);
  }

  Future<CustomerModel> createCustomer({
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
        .from('customers')
        .insert(payload)
        .select()
        .single();

    return CustomerModel.fromMap(row);
  }

  Future<CustomerModel> updateCustomer({
    required String customerId,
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
        .from('customers')
        .update(payload)
        .eq('id', customerId)
        .select()
        .single();

    return CustomerModel.fromMap(row);
  }

  Future<void> deleteCustomer(String customerId) async {
    final SupabaseClient client = _requireClient();
    await client.from('customers').delete().eq('id', customerId);
  }

  // ===========================================================================
  // CUSTOMER PAYMENTS
  // ===========================================================================

  Future<List<CustomerPaymentModel>> listCustomerPayments(
    String customerId, {
    int? limit,
    DateTime? fromDate,
  }) async {
    final SupabaseClient client = _requireClient();

    final int effectiveLimit =
        (limit == null || limit <= 0) ? defaultLimit : limit;

    var query = client
        .from('customer_payments')
        .select()
        .eq('customer_id', customerId);

    // A statement window never shows anything before `fromDate`, so the rows
    // older than it are not fetched at all. Without the window the statement
    // pulled the customer's whole history on every open.
    if (fromDate != null) {
      query = query.gte('created_at', _formatTimestamp(fromDate));
    }

    final List<Map<String, dynamic>> rows = await query
        .order('created_at', ascending: false)
        .limit(effectiveLimit);

    return rows.map(CustomerPaymentModel.fromMap).toList(growable: false);
  }

  Future<CustomerPaymentModel> recordCustomerPayment({
    required String companyId,
    required String customerId,
    required double amount,
    required String method,
    String? reference,
    String? notes,
    String? shiftId,
  }) async {
    final SupabaseClient client = _requireClient();

    final String? createdBy = client.auth.currentUser?.id;

    final Map<String, dynamic> payload = <String, dynamic>{
      'company_id': companyId,
      'customer_id': customerId,
      'amount': amount,
      'method': method,
      if (reference != null && reference.trim().isNotEmpty)
        'reference': reference.trim(),
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      if (createdBy != null) 'created_by': createdBy,
      if (shiftId != null && shiftId.isNotEmpty) 'shift_id': shiftId,
    };

    final Map<String, dynamic> row = await client
        .from('customer_payments')
        .insert(payload)
        .select()
        .single();

    return CustomerPaymentModel.fromMap(row);
  }

  // ===========================================================================
  // CUSTOMER ADJUSTMENTS
  // ===========================================================================

  Future<List<CustomerAdjustmentModel>> listCustomerAdjustments(
    String customerId, {
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    final SupabaseClient client = _requireClient();

    var query = client
        .from('customer_balance_adjustments')
        .select()
        .eq('customer_id', customerId);

    if (fromDate != null) {
      query = query.gte('created_at', _formatTimestamp(fromDate));
    }
    if (toDate != null) {
      query = query.lte('created_at', _formatTimestamp(toDate));
    }

    final List<Map<String, dynamic>> rows =
        await query.order('created_at', ascending: false);

    return rows
        .map(CustomerAdjustmentModel.fromMap)
        .toList(growable: false);
  }

  Future<CustomerAdjustmentModel> addCustomerAdjustment({
    required String companyId,
    required String customerId,
    required double amount,
    required String reason,
    String? notes,
  }) async {
    final SupabaseClient client = _requireClient();

    final String? createdBy = client.auth.currentUser?.id;

    final Map<String, dynamic> payload = <String, dynamic>{
      'company_id': companyId,
      'customer_id': customerId,
      'amount': amount,
      'reason': reason,
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      if (createdBy != null) 'created_by': createdBy,
    };

    final Map<String, dynamic> row = await client
        .from('customer_balance_adjustments')
        .insert(payload)
        .select()
        .single();

    return CustomerAdjustmentModel.fromMap(row);
  }

  // ===========================================================================
  // CUSTOMER RETURNS (for statement)
  // ===========================================================================

  Future<List<SaleReturnModel>> listCustomerReturns(
    String customerId, {
    DateTime? fromDate,
  }) async {
    final SupabaseClient client = _requireClient();

    var query = client
        .from('sale_returns')
        .select()
        .eq('customer_id', customerId)
        .neq('status', 'draft');

    if (fromDate != null) {
      query = query.gte('return_date', _formatTimestamp(fromDate));
    }

    final List<Map<String, dynamic>> rows =
        await query.order('return_date', ascending: true);

    return rows.map(SaleReturnModel.fromMap).toList(growable: false);
  }

  // ===========================================================================
  // SALES
  // ===========================================================================

  /// One page of invoices, newest first.
  ///
  /// The page is a server-side window (`offset` + `limit`), not a growing
  /// limit: asking for "the first 100, then the next 100" keeps every request
  /// small, and — unlike a limit that keeps growing — it still works past the
  /// server's 1000-row response cap.
  ///
  /// [search] and the filters are applied by the database, so a search reaches
  /// invoices that are not on the page the user has loaded.
  Future<List<SaleModel>> listSales(
    String companyId, {
    String? branchId,
    String? status,
    String? paymentStatus,
    DateTime? fromDate,
    DateTime? toDate,
    String? search,
    List<String>? customerIds,
    int? limit,
    int? offset,
  }) async {
    final SupabaseClient client = _requireClient();

    final int effectiveLimit =
        (limit == null || limit <= 0) ? defaultLimit : limit;
    final int from = (offset == null || offset < 0) ? 0 : offset;

    var query = client.from('sales').select().eq('company_id', companyId);

    if (branchId != null) {
      query = query.eq('branch_id', branchId);
    }
    if (status != null) {
      query = query.eq('status', status);
    }
    if (paymentStatus != null) {
      query = query.eq('payment_status', paymentStatus);
    }
    if (fromDate != null) {
      query = query.gte('sale_date', _formatTimestamp(fromDate));
    }
    if (toDate != null) {
      query = query.lte('sale_date', _formatTimestamp(toDate));
    }

    final String needle = sanitizeSearch(search);
    if (needle.isNotEmpty) {
      final List<String> ids = customerIds ?? const <String>[];
      if (ids.isEmpty) {
        query = query.ilike('invoice_number', '%$needle%');
      } else {
        // Invoice number OR one of the customers whose name matched.
        query = query.or(
          'invoice_number.ilike.%$needle%,'
          'customer_id.in.(${ids.join(',')})',
        );
      }
    }

    final List<Map<String, dynamic>> rows = await query
        .order('sale_date', ascending: false)
        .order('created_at', ascending: false)
        .range(from, from + effectiveLimit - 1);

    return rows.map(SaleModel.fromMap).toList(growable: false);
  }

  /// Strips the characters that would break a PostgREST filter expression and
  /// the LIKE wildcards, so what the user typed is matched literally.
  static String sanitizeSearch(String? raw) {
    if (raw == null) return '';
    return raw
        .replaceAll('%', '')
        .replaceAll('_', '')
        .replaceAll(',', ' ')
        .replaceAll('(', ' ')
        .replaceAll(')', ' ')
        .replaceAll('*', '')
        .trim();
  }

  /// Customer ids whose name matches [search], for the invoice search that
  /// matches on the customer name as well as the invoice number.
  Future<List<String>> customerIdsMatchingName(
    String companyId,
    String search, {
    int limit = 100,
  }) async {
    final SupabaseClient client = _requireClient();
    final String needle = sanitizeSearch(search);
    if (needle.isEmpty) return const <String>[];

    final List<Map<String, dynamic>> rows = await client
        .from('customers')
        .select('id')
        .eq('company_id', companyId)
        .ilike('name', '%$needle%')
        .limit(limit);

    return <String>[
      for (final Map<String, dynamic> row in rows)
        if (row['id'] is String) row['id'] as String,
    ];
  }

  Future<List<SaleModel>> listCustomerSales(
    String customerId, {
    DateTime? fromDate,
  }) async {
    final SupabaseClient client = _requireClient();

    var query = client
        .from('sales')
        .select()
        .eq('customer_id', customerId)
        .neq('status', 'draft');

    if (fromDate != null) {
      query = query.gte('sale_date', _formatTimestamp(fromDate));
    }

    final List<Map<String, dynamic>> rows =
        await query.order('sale_date', ascending: true);

    return rows.map(SaleModel.fromMap).toList(growable: false);
  }

  Future<SaleModel> getSale(String saleId) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> row = await client
        .from('sales')
        .select()
        .eq('id', saleId)
        .single();

    return SaleModel.fromMap(row);
  }

  Future<List<SaleItemModel>> listSaleItems(String saleId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await client
        .from('sale_items')
        .select()
        .eq('sale_id', saleId)
        .order('created_at', ascending: true);

    return rows.map(SaleItemModel.fromMap).toList(growable: false);
  }

  /// Every payment row of the given sales, with the timestamp so a statement
  /// can print each payment as its own movement.
  ///
  /// Chunked like the other `.inFilter` callers so a customer with hundreds of
  /// invoices cannot produce an oversized request.
  Future<List<Map<String, dynamic>>> listSalePaymentsForSales(
    List<String> saleIds,
  ) async {
    if (saleIds.isEmpty) return const <Map<String, dynamic>>[];
    final SupabaseClient client = _requireClient();
    const int chunkSize = 150;
    final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
    for (int i = 0; i < saleIds.length; i += chunkSize) {
      final int end = (i + chunkSize < saleIds.length)
          ? i + chunkSize
          : saleIds.length;
      final List<Map<String, dynamic>> page = await client
          .from('sale_payments')
          .select('id, sale_id, amount, payment_method, reference, created_at')
          .inFilter('sale_id', saleIds.sublist(i, end))
          .order('created_at', ascending: true);
      rows.addAll(page);
    }
    return rows;
  }

  Future<List<SalePaymentModel>> listSalePayments(String saleId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await client
        .from('sale_payments')
        .select('amount, payment_method')
        .eq('sale_id', saleId);

    return rows.map(SalePaymentModel.fromMap).toList(growable: false);
  }

  /// Writes the payment legs of a sale as their own request.
  ///
  /// Only used when the database does not have the RPC that takes the legs with
  /// the invoice (see [isMissingRpcCapability]).
  Future<void> insertSalePayments({
    required String companyId,
    required String saleId,
    required List<SalePayment> payments,
  }) async {
    final SupabaseClient client = _requireClient();
    final List<Map<String, dynamic>> legs = buildSalePaymentsPayload(payments);
    if (legs.isEmpty) return;

    await client.from('sale_payments').insert(<Map<String, dynamic>>[
      for (final Map<String, dynamic> leg in legs)
        <String, dynamic>{
          'company_id': companyId,
          'sale_id': saleId,
          'amount': leg['amount'],
          'payment_method': leg['payment_method'],
          if (leg['shift_id'] != null) 'shift_id': leg['shift_id'],
        },
    ]);
  }

  Future<SaleModel> createSale({
    required String companyId,
    required String branchId,
    String? customerId,
    required DateTime saleDate,
    required List<SaleItemDraft> items,
    String? invoiceNumber,
    required double discount,
    required double taxAmount,
    required double paidAmount,
    String? notes,
    List<SalePayment> payments = const <SalePayment>[],
  }) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> legs = buildSalePaymentsPayload(payments);
    final double paid =
        salePaidAmount(payments: payments, fallback: paidAmount);

    // One atomic RPC: header + items + payment legs in a single DB
    // transaction (see supabase/migrations/202612060004_*.sql).
    if (legs.isNotEmpty) {
      try {
        final String saleId = await _createSaleDraft(
          client: client,
          companyId: companyId,
          branchId: branchId,
          customerId: customerId,
          saleDate: saleDate,
          items: items,
          invoiceNumber: invoiceNumber,
          discount: discount,
          taxAmount: taxAmount,
          paidAmount: paid,
          notes: notes,
          legs: legs,
        );
        return await _readSale(client, saleId);
      } on PostgrestException catch (error, stackTrace) {
        if (!isMissingRpcCapability(code: error.code, message: error.message)) {
          rethrow;
        }
        AppLogger.error(
          'create_sale_draft does not take payment legs yet; writing them as a '
          'separate request',
          error,
          stackTrace,
        );
      }
    }

    final String saleId = await _createSaleDraft(
      client: client,
      companyId: companyId,
      branchId: branchId,
      customerId: customerId,
      saleDate: saleDate,
      items: items,
      invoiceNumber: invoiceNumber,
      discount: discount,
      taxAmount: taxAmount,
      paidAmount: paid,
      notes: notes,
      legs: const <Map<String, dynamic>>[],
    );

    if (legs.isNotEmpty) {
      // Database without the atomic RPC: the legs are a second request, and a
      // failure here leaves the sale without them — the gap the RPC removes.
      try {
        await insertSalePayments(
          companyId: companyId,
          saleId: saleId,
          payments: payments,
        );
      } on Object catch (error, stackTrace) {
        AppLogger.error(
          'Failed to record the sale payment legs',
          error,
          stackTrace,
        );
      }
    }

    return _readSale(client, saleId);
  }

  Future<String> _createSaleDraft({
    required SupabaseClient client,
    required String companyId,
    required String branchId,
    String? customerId,
    required DateTime saleDate,
    required List<SaleItemDraft> items,
    String? invoiceNumber,
    required double discount,
    required double taxAmount,
    required double paidAmount,
    String? notes,
    required List<Map<String, dynamic>> legs,
  }) async {
    final Object? rawId = await client.rpc(
      'create_sale_draft',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_branch_id': branchId,
        'p_customer_id': customerId,
        'p_sale_date': _formatTimestamp(saleDate),
        'p_discount': discount,
        'p_tax_amount': taxAmount,
        'p_paid_amount': paidAmount,
        'p_invoice_number': invoiceNumber,
        'p_notes': notes,
        'p_items': <Map<String, dynamic>>[
          for (final SaleItemDraft item in items)
            <String, dynamic>{
              'product_id': item.productId,
              'unit_id': item.unitId,
              'quantity': item.quantity,
              'unit_price': item.unitPrice,
              if (item.notes != null && item.notes!.trim().isNotEmpty)
                'notes': item.notes!.trim(),
            },
        ],
        // Left out entirely when there is nothing to pay, so the call stays
        // exactly what an older database expects.
        if (legs.isNotEmpty) 'p_payments': legs,
      },
    );
    if (rawId is! String || rawId.isEmpty) {
      throw const SaleException(
        type: SalesFailureType.invalidResponse,
        cause: 'create_sale_draft returned no id.',
      );
    }
    return rawId;
  }

  Future<SaleModel> _readSale(SupabaseClient client, String saleId) async {
    final Map<String, dynamic> row = await client
        .from('sales')
        .select()
        .eq('id', saleId)
        .single();
    return SaleModel.fromMap(row);
  }

  Future<SaleModel> updateDraft({
    required String saleId,
    required String companyId,
    required String branchId,
    String? customerId,
    required DateTime saleDate,
    required List<SaleItemDraft> items,
    String? invoiceNumber,
    required double discount,
    required double taxAmount,
    required double paidAmount,
    String? notes,
    List<SalePayment> payments = const <SalePayment>[],
  }) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> legs = buildSalePaymentsPayload(payments);
    final double paid =
        salePaidAmount(payments: payments, fallback: paidAmount);

    if (legs.isNotEmpty) {
      try {
        final Object? rawId = await client.rpc(
          'update_sale_draft',
          params: <String, dynamic>{
            'p_sale_id': saleId,
            'p_company_id': companyId,
            'p_branch_id': branchId,
            'p_customer_id': customerId,
            'p_sale_date': _formatTimestamp(saleDate),
            'p_discount': discount,
            'p_tax_amount': taxAmount,
            'p_paid_amount': paid,
            'p_invoice_number': invoiceNumber,
            'p_notes': notes,
            'p_items': <Map<String, dynamic>>[
              for (final SaleItemDraft item in items)
                <String, dynamic>{
                  'product_id': item.productId,
                  'unit_id': item.unitId,
                  'quantity': item.quantity,
                  'unit_price': item.unitPrice,
                  if (item.notes != null && item.notes!.trim().isNotEmpty)
                    'notes': item.notes!.trim(),
                },
            ],
            'p_payments': legs,
          },
        );
        return await _readSale(
          client,
          rawId is String && rawId.isNotEmpty ? rawId : saleId,
        );
      } on PostgrestException catch (error, stackTrace) {
        if (!isMissingRpcCapability(code: error.code, message: error.message)) {
          rethrow;
        }
        AppLogger.error(
          'update_sale_draft is missing; falling back to separate writes',
          error,
          stackTrace,
        );
      }
    }

    final Map<String, dynamic> headerPayload = <String, dynamic>{
      'branch_id': branchId,
      'customer_id': customerId,
      'sale_date': _formatTimestamp(saleDate),
      'discount': discount,
      'tax_amount': taxAmount,
      'paid_amount': 0,
      'invoice_number':
          (invoiceNumber != null && invoiceNumber.trim().isNotEmpty)
              ? invoiceNumber.trim()
              : null,
      'notes': (notes != null && notes.trim().isNotEmpty)
          ? notes.trim()
          : null,
    };

    await client.from('sales').update(headerPayload).eq('id', saleId);

    await client.from('sale_items').delete().eq('sale_id', saleId);

    if (items.isNotEmpty) {
      await _insertItems(
        client: client,
        companyId: companyId,
        saleId: saleId,
        items: items,
      );
    }

    if (paid > 0) {
      await client
          .from('sales')
          .update(<String, dynamic>{'paid_amount': paid})
          .eq('id', saleId);
    }

    return _readSale(client, saleId);
  }

  Future<SaleModel> confirmSale(String saleId) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> row = await client
        .from('sales')
        .update(<String, dynamic>{'status': 'confirmed'})
        .eq('id', saleId)
        .select()
        .single();

    return SaleModel.fromMap(row);
  }

  Future<SaleModel> cancelSale(String saleId) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> row = await client
        .from('sales')
        .update(<String, dynamic>{'status': 'cancelled'})
        .eq('id', saleId)
        .select()
        .single();

    return SaleModel.fromMap(row);
  }

  // ===========================================================================
  // RETURNS
  // ===========================================================================

  Future<List<SaleReturnModel>> listReturns(
    String companyId, {
    String? branchId,
    String? saleId,
    String? status,
    int? limit,
  }) async {
    final SupabaseClient client = _requireClient();

    final int effectiveLimit =
        (limit == null || limit <= 0) ? defaultLimit : limit;

    var query =
        client.from('sale_returns').select().eq('company_id', companyId);

    if (branchId != null) {
      query = query.eq('branch_id', branchId);
    }
    if (saleId != null) {
      query = query.eq('sale_id', saleId);
    }
    if (status != null) {
      query = query.eq('status', status);
    }

    final List<Map<String, dynamic>> rows = await query
        .order('return_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(effectiveLimit);

    return rows.map(SaleReturnModel.fromMap).toList(growable: false);
  }

  Future<SaleReturnModel> getReturn(String returnId) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> row = await client
        .from('sale_returns')
        .select()
        .eq('id', returnId)
        .single();

    return SaleReturnModel.fromMap(row);
  }

  Future<List<SaleReturnItemModel>> listReturnItems(String returnId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await client
        .from('sale_return_items')
        .select()
        .eq('return_id', returnId)
        .order('created_at', ascending: true);

    return rows.map(SaleReturnItemModel.fromMap).toList(growable: false);
  }

  Future<List<SaleReturnModel>> listReturnsForSale(String saleId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await client
        .from('sale_returns')
        .select()
        .eq('sale_id', saleId)
        .order('created_at', ascending: true);

    return rows.map(SaleReturnModel.fromMap).toList(growable: false);
  }

  // ✅ التعديل: saleId أصبح اختياريًا (String?)
  Future<SaleReturnModel> createReturn({
    required String companyId,
    required String branchId,
    String? saleId, // ⬅️ كان: required String saleId
    String? customerId,
    required DateTime returnDate,
    required List<SaleReturnItemDraft> items,
    required String refundMethod,
    String? notes,
  }) async {
    final SupabaseClient client = _requireClient();

    // One atomic RPC: header + items in a single DB transaction
    // (see supabase/migrations/202612060002_*.sql).
    final Object? rawId = await client.rpc(
      'create_sale_return_draft',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_branch_id': branchId,
        'p_sale_id': saleId,
        'p_customer_id': customerId,
        'p_return_date': _formatDateOnly(returnDate),
        'p_refund_method': refundMethod,
        'p_notes': notes,
        'p_items': <Map<String, dynamic>>[
          for (final SaleReturnItemDraft item in items)
            <String, dynamic>{
              'sale_item_id': item.saleItemId,
              'product_id': item.productId,
              'unit_id': item.unitId,
              'quantity': item.quantity,
              'unit_price': item.unitPrice,
              'line_total': item.lineTotal,
              if (item.notes != null && item.notes!.trim().isNotEmpty)
                'notes': item.notes!.trim(),
            },
        ],
      },
    );
    if (rawId is! String || rawId.isEmpty) {
      throw const ReturnException(
        type: ReturnFailureType.invalidResponse,
        cause: 'create_sale_return_draft returned no id.',
      );
    }
    final String returnId = rawId;

    final Map<String, dynamic> finalRow = await client
        .from('sale_returns')
        .select()
        .eq('id', returnId)
        .single();

    return SaleReturnModel.fromMap(finalRow);
  }

  // ✅ التعديل: saleId أصبح اختياريًا (String?)
  Future<SaleReturnModel> updateReturnDraft({
    required String returnId,
    required String companyId,
    required String branchId,
    String? saleId, // ⬅️ كان: required String saleId
    String? customerId,
    required DateTime returnDate,
    required List<SaleReturnItemDraft> items,
    required String refundMethod,
    String? notes,
  }) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> headerPayload = <String, dynamic>{
      'branch_id': branchId,
      'sale_id': saleId, // يمكن أن يكون null
      'customer_id': customerId,
      'return_date': _formatDateOnly(returnDate),
      'refund_method': refundMethod,
      'notes': (notes != null && notes.trim().isNotEmpty)
          ? notes.trim()
          : null,
    };

    await client
        .from('sale_returns')
        .update(headerPayload)
        .eq('id', returnId);

    await client
        .from('sale_return_items')
        .delete()
        .eq('return_id', returnId);

    if (items.isNotEmpty) {
      await _insertReturnItems(
        client: client,
        companyId: companyId,
        returnId: returnId,
        items: items,
      );
    }

    final Map<String, dynamic> finalRow = await client
        .from('sale_returns')
        .select()
        .eq('id', returnId)
        .single();

    return SaleReturnModel.fromMap(finalRow);
  }

  Future<SaleReturnModel> confirmReturn(String returnId) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> row = await client
        .from('sale_returns')
        .update(<String, dynamic>{'status': 'confirmed'})
        .eq('id', returnId)
        .select()
        .single();

    return SaleReturnModel.fromMap(row);
  }

  Future<SaleReturnModel> cancelReturn(String returnId) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> row = await client
        .from('sale_returns')
        .update(<String, dynamic>{'status': 'cancelled'})
        .eq('id', returnId)
        .select()
        .single();

    return SaleReturnModel.fromMap(row);
  }

  /// How much of each product can still be returned.
  ///
  /// Sold on confirmed invoices, minus what already came back on confirmed
  /// returns. A product that never sold on a confirmed invoice is absent from
  /// the result: the caller must treat "absent" as "no ceiling", the same way
  /// the database does, so a shop that started using the app mid-life can
  /// still return older goods.
  ///
  /// The reads join the parent row so the status filter runs on the server:
  /// only confirmed invoices and confirmed returns are counted. A failure
  /// returns an empty map rather than throwing: the ceiling is a guard, not a
  /// reason to block the screen.
  Future<Map<String, double>> fetchReturnableQuantities({
    required String companyId,
    required List<String> productIds,
  }) async {
    if (productIds.isEmpty) return const <String, double>{};

    final SupabaseClient client = _requireClient();
    final Map<String, double> sold = <String, double>{};
    final Map<String, double> returned = <String, double>{};

    try {
      // The join keeps the status filter on the server, so this never has to
      // page through every invoice the company ever wrote.
      final List<Map<String, dynamic>> soldLines = await client
          .from('sale_items')
          .select('product_id, quantity, sales!inner(status)')
          .eq('company_id', companyId)
          .inFilter('product_id', productIds)
          .eq('sales.status', 'confirmed');

      for (final Map<String, dynamic> row in soldLines) {
        final Object? productId = row['product_id'];
        if (productId is! String) continue;
        sold[productId] =
            (sold[productId] ?? 0) + _toDouble(row['quantity']);
      }

      final List<Map<String, dynamic>> returnedLines = await client
          .from('sale_return_items')
          .select('product_id, quantity, sale_returns!inner(status)')
          .eq('company_id', companyId)
          .inFilter('product_id', productIds)
          .eq('sale_returns.status', 'confirmed');

      for (final Map<String, dynamic> row in returnedLines) {
        final Object? productId = row['product_id'];
        if (productId is! String) continue;
        returned[productId] =
            (returned[productId] ?? 0) + _toDouble(row['quantity']);
      }

      // A capped page means the sums are short, and a short sum would block a
      // legitimate return. No ceiling is better than a wrong one here: the
      // database still refuses an over-return when the return is confirmed.
      if (soldLines.length >= _postgrestPageLimit ||
          returnedLines.length >= _postgrestPageLimit) {
        AppLogger.warning(
          'Returnable quantities reached the PostgREST page limit; this '
          'screen applies no ceiling.',
        );
        return const <String, double>{};
      }
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'Could not read the returnable quantities; the return screen keeps '
        'working without a ceiling.',
        error,
        stackTrace,
      );
      return const <String, double>{};
    }

    return <String, double>{
      for (final MapEntry<String, double> entry in sold.entries)
        entry.key: entry.value > (returned[entry.key] ?? 0)
            ? entry.value - (returned[entry.key] ?? 0)
            : 0,
    };
  }

  /// PostgREST answers at most this many rows per request by default.
  static const int _postgrestPageLimit = 1000;

  static double _toDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  // ===========================================================================
  // Internal helpers
  // ===========================================================================

  static Future<void> _insertItems({
    required SupabaseClient client,
    required String companyId,
    required String saleId,
    required List<SaleItemDraft> items,
  }) async {
    final List<Map<String, dynamic>> payloads =
        <Map<String, dynamic>>[
      for (final SaleItemDraft item in items)
        <String, dynamic>{
          'company_id': companyId,
          'sale_id': saleId,
          'product_id': item.productId,
          'unit_id': item.unitId,
          'quantity': item.quantity,
          'unit_price': item.unitPrice,
          'line_total': item.quantity * item.unitPrice,
          if (item.notes != null && item.notes!.trim().isNotEmpty)
            'notes': item.notes!.trim(),
        },
    ];

    await client.from('sale_items').insert(payloads);
  }

  static Future<void> _insertReturnItems({
    required SupabaseClient client,
    required String companyId,
    required String returnId,
    required List<SaleReturnItemDraft> items,
  }) async {
    final List<Map<String, dynamic>> payloads =
        <Map<String, dynamic>>[
      for (final SaleReturnItemDraft item in items)
        <String, dynamic>{
          'company_id': companyId,
          'return_id': returnId,
          // ✅ saleItemId أصبح String? — يقبل null للمرتجع المستقل
          'sale_item_id': item.saleItemId,
          'product_id': item.productId,
          'unit_id': item.unitId,
          'quantity': item.quantity,
          'unit_price': item.unitPrice,
          'line_total': item.lineTotal,
          if (item.notes != null && item.notes!.trim().isNotEmpty)
            'notes': item.notes!.trim(),
        },
    ];

    await client.from('sale_return_items').insert(payloads);
  }

  static String _formatTimestamp(DateTime value) =>
      value.toUtc().toIso8601String();

  /// Formats a [DateTime] as `YYYY-MM-DD` for `date` columns.
  static String _formatDateOnly(DateTime value) {
    final DateTime local = value.toLocal();
    final String y = local.year.toString().padLeft(4, '0');
    final String m = local.month.toString().padLeft(2, '0');
    final String d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  SupabaseClient _requireClient() {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const CustomerException(
        type: CustomerFailureType.unknown,
        cause: _supabaseUnavailableMessage,
      );
    }
    return client;
  }

  static const String _supabaseUnavailableMessage =
      'Supabase client is not initialised.';
}
