// lib/features/sales/data/datasources/sales_remote_datasource.dart

import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

import '../../../../core/network/paged_fetch.dart';
import '../../../../core/telemetry/telemetry.dart';
import '../../../../core/utils/logger.dart';

import '../../domain/entities/sale_entities.dart';
import '../../domain/sale_paid_totals.dart';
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
    double? latitude,
    double? longitude,
    double? creditLimit,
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
      // null بيفضل null — مفيش تحويل لصفر.
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      // حد الائتمان: null = مفيش حد. بنبعته صريح عشان يقدر يتمسح.
      'credit_limit': creditLimit,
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
    double? latitude,
    double? longitude,
    bool clearLocation = false,
    bool? isActive,
    double? creditLimit,
    bool clearCreditLimit = false,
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
      if (clearLocation) 'latitude': null,
      if (clearLocation) 'longitude': null,
      if (!clearLocation && latitude != null) 'latitude': latitude,
      if (!clearLocation && longitude != null) 'longitude': longitude,
      if (isActive != null) 'is_active': isActive,
      if (clearCreditLimit) 'credit_limit': null,
      if (!clearCreditLimit && creditLimit != null) 'credit_limit': creditLimit,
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
    String? clientUuid,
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
      // نفس مفتاح البيعة اللي الدفعة اتولدت منها: الميجريشن بتربط بيه دفعة
      // سداد الرصيد القديم بالفاتورة، والـsnapshot بيعيد حساب نفسه بعدها.
      if (clientUuid != null && clientUuid.isNotEmpty)
        'client_uuid': clientUuid,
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

    // كشف الحساب بيجمع كل الصفوف: الطلب الواحد بيرجّع 1000 صف كحد أقصى،
    // فالعميل النشِط كان رصيده بيطلع ناقص. بنقرا صفحة صفحة، والترتيب فيه
    // `id` ككسر تعادل عشان ما يتكررش صف على صفحتين.
    final List<Map<String, dynamic>> rows = await pageAll(
      (int from, int to) {
        var paged = client
            .from('customer_balance_adjustments')
            .select()
            .eq('customer_id', customerId);
        if (fromDate != null) {
          paged = paged.gte('created_at', _formatTimestamp(fromDate));
        }
        if (toDate != null) {
          paged = paged.lte('created_at', _formatTimestamp(toDate));
        }
        return paged
            .order('created_at', ascending: false)
            .order('id', ascending: false)
            .range(from, to);
      },
    );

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

    final List<Map<String, dynamic>> rows = await pageAll(
      (int from, int to) {
        var paged = client
            .from('sale_returns')
            .select()
            .eq('customer_id', customerId)
            .neq('status', 'draft');
        if (fromDate != null) {
          paged = paged.gte('return_date', _formatTimestamp(fromDate));
        }
        return paged
            .order('return_date', ascending: true)
            .order('id', ascending: true)
            .range(from, to);
      },
    );

    return rows.map(SaleReturnModel.fromMap).toList(growable: false);
  }

  // ===========================================================================
  // SALES
  // ===========================================================================

  Future<List<SaleModel>> listSales(
    String companyId, {
    String? branchId,
    String? status,
    int? limit,
  }) async {
    final SupabaseClient client = _requireClient();

    final int effectiveLimit =
        (limit == null || limit <= 0) ? defaultLimit : limit;

    var query = client.from('sales').select().eq('company_id', companyId);

    if (branchId != null) {
      query = query.eq('branch_id', branchId);
    }
    if (status != null) {
      query = query.eq('status', status);
    }

    final Stopwatch watch = Stopwatch()..start();
    final List<Map<String, dynamic>> rows = await query
        .order('sale_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(effectiveLimit);
    watch.stop();
    // قياس قائمة الفواتير: الاستعلام التقيل اللي كل شاشة تقارير بتستناه.
    Telemetry.reportPerf('query_sales_list', watch.elapsed,
        meta: <String, Object?>{'rows': rows.length, 'limit': effectiveLimit});

    return rows.map(SaleModel.fromMap).toList(growable: false);
  }

  /// One page of the invoices list, newest first.
  ///
  /// The list used to be read with an ever-growing `limit` and every
  /// "load more" re-downloaded the whole list. PostgREST answers at most 1000
  /// rows per request, so past 1000 invoices the button kept returning the
  /// same page and the older invoices were unreachable. A fixed window read by
  /// `range` makes every page reachable and each tap costs one request.
  ///
  /// Ordered by `sale_date` then `created_at` then `id`: without the last one
  /// two invoices sharing a timestamp can swap places between pages and one of
  /// them is skipped or repeated.
  Future<List<SaleModel>> listSalesPage(
    String companyId, {
    required int offset,
    required int pageSize,
    String? branchId,
    String? status,
    String? paymentStatus,
    String? search,
    DateTime? fromDate,
    DateTime? toDate,
    bool excludeDrafts = false,
  }) async {
    final SupabaseClient client = _requireClient();

    final int safeOffset = offset < 0 ? 0 : offset;
    final int safePageSize = pageSize <= 0 ? defaultLimit : pageSize;

    var query = client.from('sales').select().eq('company_id', companyId);

    if (branchId != null) {
      query = query.eq('branch_id', branchId);
    }
    if (status != null) {
      query = query.eq('status', status);
    } else if (excludeDrafts) {
      // الإخفاء على السيرفر: الفلترة المحلية بعد صفحة واحدة كانت بتخلي
      // القايمة تبان ناقصة (٩٨ من ١٠٠) لأن المسودات بتاخد مكان في الصفحة.
      query = query.neq('status', 'draft');
    }

    if (paymentStatus != null) {
      query = query.eq('payment_status', paymentStatus);
    }
    if (fromDate != null) {
      query = query.gte('sale_date', fromDate.toUtc().toIso8601String());
    }
    if (toDate != null) {
      // آخر يوم في الفلتر شامل: بنقرأ لحد أول لحظة من اليوم اللي بعده.
      final DateTime exclusive = DateTime(toDate.year, toDate.month, toDate.day)
          .add(const Duration(days: 1));
      query = query.lt('sale_date', exclusive.toUtc().toIso8601String());
    }

    // البحث على السيرفر، مش على الصفحة المحمّلة: رقم الفاتورة أو اسم العميل.
    // أسماء العملاء بتتحوّل لمعرّفات الأول عشان الاستعلام يفضل واحد. الفاصلة
    // والأقواس و`*` بتتشال من النص لأنها بتكسر صيغة `or`.
    final String? term = search?.trim();
    if (term != null && term.isNotEmpty) {
      final String safe = term.replaceAll(RegExp(r'[,()*]'), ' ').trim();
      final String pattern = '%$safe%';
      // الاسم أو الموبايل أو الكود: الكاشير بيدوّر باللي العميل قاله في
      // التليفون، وغالبًا رقمه مش اسمه. الحد 200 بدل 50 لأن 50 عميل مطابق
      // كان بيخلي فواتير الباقي تختفي من غير أي رسالة.
      final dynamic customerRows = await client
          .from('customers')
          .select('id')
          .eq('company_id', companyId)
          .or(
            'name.ilike.$pattern,'
            'phone.ilike.$pattern,'
            'code.ilike.$pattern',
          )
          .limit(200);
      final List<String> customerIds = <String>[
        for (final dynamic row in (customerRows as List<dynamic>))
          (row as Map<String, dynamic>)['id'] as String,
      ];
      query = customerIds.isEmpty
          ? query.ilike('invoice_number', pattern)
          : query.or(
              'invoice_number.ilike.$pattern,'
              'customer_id.in.(${customerIds.join(',')})',
            );
    }

    final Stopwatch watch = Stopwatch()..start();
    final List<Map<String, dynamic>> rows = await query
        .order('sale_date', ascending: false)
        .order('created_at', ascending: false)
        .order('id')
        .range(safeOffset, safeOffset + safePageSize - 1);
    watch.stop();
    Telemetry.reportPerf('query_sales_list_page', watch.elapsed,
        meta: <String, Object?>{
          'rows': rows.length,
          'offset': safeOffset,
        });

    return rows.map(SaleModel.fromMap).toList(growable: false);
  }

  Future<List<SaleModel>> listCustomerSales(
    String customerId, {
    DateTime? fromDate,
  }) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await pageAll(
      (int from, int to) {
        var paged = client
            .from('sales')
            .select()
            .eq('customer_id', customerId)
            .neq('status', 'draft');
        if (fromDate != null) {
          paged = paged.gte('sale_date', _formatTimestamp(fromDate));
        }
        return paged
            .order('sale_date', ascending: true)
            .order('id', ascending: true)
            .range(from, to);
      },
    );

    return rows.map(SaleModel.fromMap).toList(growable: false);
  }

  /// أول مسودة بنفس رقم الفاتورة، أو null. بيستخدمها منع التكرار:
  /// مسودتين بنفس الرقم = نفس الفاتورة مرتين.
  Future<SaleModel?> findDraftByInvoiceNumber({
    required String companyId,
    required String invoiceNumber,
  }) async {
    final SupabaseClient client = _requireClient();
    final String number = invoiceNumber.trim();
    if (number.isEmpty) return null;

    final List<Map<String, dynamic>> rows = await client
        .from('sales')
        .select()
        .eq('company_id', companyId)
        .eq('status', 'draft')
        .eq('invoice_number', number)
        .limit(1);

    if (rows.isEmpty) return null;
    return SaleModel.fromMap(rows.first);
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

    List<Map<String, dynamic>> rows;
    try {
      // مكوّنات الكرتونة المشكّلة بتيجي مع البند عشان الإيصال يطبع المحتويات.
      rows = await client
          .from('sale_items')
          .select('*, sale_item_components('
              'component_product_id, unit_id, quantity, unit_price, unit_cost)')
          .eq('sale_id', saleId)
          .order('created_at', ascending: true);
    } on PostgrestException {
      // قاعدة لسه ما اتنفّذش عليها ميجريشن الكرتونة: البنود العادية بتقرا
      // زي الأول، والميزة بس هي اللي ناقصة.
      rows = await client
          .from('sale_items')
          .select()
          .eq('sale_id', saleId)
          .order('created_at', ascending: true);
    }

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
    String? clientUuid,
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
          clientUuid: clientUuid,
          legs: legs,
        );
        return await _readSale(client, saleId);
      } on PostgrestException catch (error, stackTrace) {
        if (!isMissingRpcCapability(code: error.code, message: error.message)) {
          rethrow;
        }
        // القاعدة مش محدّثة: الدالة اللي بتاخد أرجل الدفع مش موجودة. الكتابة
        // المنفصلة (بيعة بدون أرجل + طلب تاني للأرجل) بتسيب بيعة مدفوعة من
        // غير أرجل لو التاني فشل، فبنرفض بدل ما نكتب نص بيعة.
        AppLogger.error(
          'create_sale_draft does not take payment legs; the database is '
          'behind the app',
          error,
          stackTrace,
        );
        throw SaleException(
          type: SalesFailureType.serverOutOfDate,
          cause: error,
          stackTrace: stackTrace,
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
      clientUuid: clientUuid,
      legs: const <Map<String, dynamic>>[],
    );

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
    String? clientUuid,
    required List<Map<String, dynamic>> legs,
  }) async {
    // مفتاح التكرار: نفس الـuuid بيروح مع كل محاولة لنفس السلة، و
    // `create_sale_draft` في القاعدة بتبحث بيه وترجّع الفاتورة الموجودة بدل
    // ما تعمل نسخة تانية. القاعدة عندها القدرة دي من غير ما حد يبعتلها
    // المفتاح: الشيت ما كانش بيولّد uuid خالص، فالعمود كان فاضي على طول.
    final bool withKey = clientUuid != null && clientUuid.isNotEmpty;
    Object? rawId;
    try {
      rawId = await client.rpc(
      'create_sale_draft',
      params: <String, dynamic>{
        if (withKey) 'p_client_uuid': clientUuid,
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
              if (item.components.isNotEmpty)
                'components': <Map<String, dynamic>>[
                  for (final SaleItemComponentDraft c in item.components)
                    <String, dynamic>{
                      'product_id': c.productId,
                      'unit_id': c.unitId,
                      'quantity': c.quantity,
                      'unit_price': c.unitPrice,
                    },
                ],
            },
        ],
        // Left out entirely when there is nothing to pay, so the call stays
        // exactly what an older database expects.
        if (legs.isNotEmpty) 'p_payments': legs,
      },
      );
    } on PostgrestException catch (error, stackTrace) {
      final bool missing =
          isMissingRpcCapability(code: error.code, message: error.message);
      if (withKey && missing) {
        // نسخة القاعدة اللي شغالة ما بتاخدش `p_client_uuid` (توقيع أقدم):
        // بنكمل من غير المفتاح بدل ما نقفل الكاشير، والتكرار بيرجع في الحالة
        // دي بس. ده بيخلي نشر التطبيق آمن على قاعدة قديمة.
        AppLogger.warning(
          'create_sale_draft does not take p_client_uuid; creating the sale '
          'without an idempotency key.',
        );
        return _createSaleDraft(
          client: client,
          companyId: companyId,
          branchId: branchId,
          customerId: customerId,
          saleDate: saleDate,
          items: items,
          invoiceNumber: invoiceNumber,
          discount: discount,
          taxAmount: taxAmount,
          paidAmount: paidAmount,
          notes: notes,
          clientUuid: null,
          legs: legs,
        );
      }
      // رفض من القاعدة: بنسجّل SQLSTATE واسم العملية عشان نعرف القيد اللي
      // وقف البيعة من غير ما نفتح لوج Postgres. مفيش بيانات عميل.
      if (!missing) {
        Telemetry.reportSaleFailure(
          error,
          stackTrace,
          operation: 'create_sale_draft',
        );
      }
      rethrow;
    }
    if (rawId is! String || rawId.isEmpty) {
      throw const SaleException(
        type: SalesFailureType.invalidResponse,
        cause: 'create_sale_draft returned no id.',
      );
    }
    return rawId;
  }

  /// Reads the sale row after a write, retrying briefly.
  ///
  /// The write and this read are separate HTTP requests, and the read has been
  /// seen to lose that race on the web build. `.single()` then fails with
  /// PGRST116 ("0 rows"), the repository maps it to `notFound`, and the cashier
  /// is told the invoice does not exist while the database already has it — so
  /// they submit again and the shop gets two invoices. `maybeSingle()` plus a
  /// few short retries keeps a lost race from turning into a second sale.
  Future<SaleModel> _readSale(SupabaseClient client, String saleId) async {
    Map<String, dynamic>? row;
    for (int attempt = 0; attempt < 4; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(Duration(milliseconds: 150 * attempt));
      }
      row = await client
          .from('sales')
          .select()
          .eq('id', saleId)
          .maybeSingle();
      if (row != null) return SaleModel.fromMap(row);
    }
    throw const SaleException(
      type: SalesFailureType.invalidResponse,
      cause: 'sales row could not be read back after a write.',
    );
  }

  /// Finds the sale a POS submission already created, by the idempotency key
  /// the payment sheet generated for that cart. Returns null when the database
  /// has none. Errors are left to the caller: "not there" and "cannot ask" are
  /// different answers, and only one of them means the sale still has to be
  /// queued offline.
  Future<String?> findIdByClientUuid({
    required String companyId,
    required String clientUuid,
  }) async {
    final SupabaseClient client = _requireClient();
    final List<Map<String, dynamic>> rows = await client
        .from('sales')
        .select('id')
        .eq('company_id', companyId)
        .eq('client_uuid', clientUuid)
        .limit(1);
    if (rows.isEmpty) return null;
    return rows.first['id'] as String?;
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
                  if (item.components.isNotEmpty)
                    'components': <Map<String, dynamic>>[
                      for (final SaleItemComponentDraft c in item.components)
                        <String, dynamic>{
                          'product_id': c.productId,
                          'unit_id': c.unitId,
                          'quantity': c.quantity,
                          'unit_price': c.unitPrice,
                        },
                    ],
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
        // القاعدة مش محدّثة: مفيش `update_sale_draft`. الكتابة المنفصلة اللي
        // كانت هنا (تحديث الرأس ثم حذف البنود ثم إدخالها) مش في transaction،
        // ولو الاتصال اتقطع في النص الفاتورة تفضل بدون بنود. بنرفض بدل ما
        // نكتب نص تعديل.
        AppLogger.error(
          'update_sale_draft is missing; the database is behind the app',
          error,
          stackTrace,
        );
        throw SaleException(
          type: SalesFailureType.serverOutOfDate,
          cause: error,
          stackTrace: stackTrace,
        );
      }
    }

    // مفيش أرجل دفع: التعديل بيتكتب بنفس الـRPC الأصلي (بدون p_payments).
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
      },
    );

    return _readSale(
      client,
      rawId is String && rawId.isNotEmpty ? rawId : saleId,
    );
  }

  Future<SaleModel> confirmSale(String saleId) async {
    final SupabaseClient client = _requireClient();

    // الـ`RETURNING` بيرجّع الصف **قبل** ما تريجرات `AFTER UPDATE` تشتغل.
    // `trg_sales_balance_snapshot` AFTER، وبيعمل لقطة الرصيد بعد التحديث،
    // فالصف اللي راجع من الـupdate دايمًا `balance_snapshot_at = null`.
    // النتيجة كانت إن الشاشة تولّع «أرقام الرصيد مش محفوظة» والإيصال يطبع
    // 0.00 بدل الرصيد السابق.
    //
    // الحل: نأكد إن التحديث لمس صف فعلًا (نتيجة فاضية = مش صفولنا أو RLS)،
    // وبعدها نقرا الصف من جديد — القراءة دي بتشوف اللقطة لأن التريجر خلص
    // والـtransaction اتـcommit قبل ما الطلب يرجع.
    final List<Map<String, dynamic>> updated = await client
        .from('sales')
        .update(<String, dynamic>{'status': 'confirmed'})
        .eq('id', saleId)
        .select('id');

    if (updated.isEmpty) {
      throw const SaleException(
        type: SalesFailureType.notFound,
        cause: 'sales update matched no row (status -> confirmed).',
      );
    }

    return _readSale(client, saleId);
  }

  Future<SaleModel> cancelSale(String saleId) async {
    final SupabaseClient client = _requireClient();

    // نفس سبب `confirmSale`: الإلغاء بيكتب قيد عكسي وبيعدّل الرصيد في
    // تريجرات AFTER، فالـRETURNING بيرجّع حالة قديمة. بنقرا الصف تاني.
    final List<Map<String, dynamic>> updated = await client
        .from('sales')
        .update(<String, dynamic>{'status': 'cancelled'})
        .eq('id', saleId)
        .select('id');

    if (updated.isEmpty) {
      throw const SaleException(
        type: SalesFailureType.notFound,
        cause: 'sales update matched no row (status -> cancelled).',
      );
    }

    return _readSale(client, saleId);
  }

  // ===========================================================================
  // PAID / REMAINING AGGREGATES
  // ===========================================================================

  /// المدفوع لكل فاتورة بيع في الشركة، مفتاحه `sale_id`.
  ///
  /// بيقرا `paid_amount` و`sale_payments` مع بعض ويطبّق تعريف واحد
  /// ([paidTotalsBySale])، عشان شاشة الفواتير وشاشة تفاصيل الفاتورة
  /// ما يختلفوش على نفس الفاتورة.
  Future<Map<String, double>> loadPaidTotalsBySale(String companyId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> sales = await pageAll(
      (int from, int to) => client
          .from('sales')
          .select('id, paid_amount')
          .eq('company_id', companyId)
          .order('id')
          .range(from, to),
    );

    final List<Map<String, dynamic>> payments = await pageAll(
      (int from, int to) => client
          .from('sale_payments')
          .select('sale_id, amount')
          .eq('company_id', companyId)
          .order('id')
          .range(from, to),
    );

    return paidTotalsBySale(
      sales: <({String saleId, double paidAmount})>[
        for (final Map<String, dynamic> row in sales)
          if (row['id'] is String)
            (
              saleId: row['id'] as String,
              paidAmount: _money(row['paid_amount']),
            ),
      ],
      payments: <({String saleId, double amount})>[
        for (final Map<String, dynamic> row in payments)
          if (row['sale_id'] is String)
            (
              saleId: row['sale_id'] as String,
              amount: _money(row['amount']),
            ),
      ],
    );
  }

  /// مرتجعات البيع المؤكدة لكل فاتورة، مفتاحه `sale_id`.
  Future<Map<String, double>> loadConfirmedReturnsBySale(
    String companyId,
  ) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await pageAll(
      (int from, int to) => client
          .from('sale_returns')
          .select('sale_id, credit_amount')
          .eq('company_id', companyId)
          .eq('status', 'confirmed')
          .order('id')
          .range(from, to),
    );

    final Map<String, double> returns = <String, double>{};
    for (final Map<String, dynamic> row in rows) {
      final Object? id = row['sale_id'];
      if (id is! String || id.isEmpty) continue;
      // الجزء الدائن بس هو اللي بيقلل اللي على العميل. الجزء النقدي خرج من
      // الخزنة فعلًا، فخصمه هنا كمان بيعمل رصيد دائن وهمي على الفاتورة.
      returns[id] = (returns[id] ?? 0) + _money(row['credit_amount']);
    }
    return returns;
  }

  static double _money(Object? raw) =>
      raw is num ? raw.toDouble() : double.tryParse('${raw ?? ''}') ?? 0;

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

  /// Reads one return row, retrying briefly.
  ///
  /// A read issued immediately after the insert/update that created the row can
  /// come back empty: the write and the read are separate HTTP requests, and the
  /// read has been seen to lose that race on the web build. `.single()` then
  /// fails with PGRST116 ("0 rows"), which the repository maps to `notFound`
  /// and the cashier sees "المرتجع أو الفاتورة الأصلية غير موجودة" for a return
  /// that was in fact created. `maybeSingle()` plus a few short retries keeps a
  /// lost race from turning into a wrong "not found".
  Future<Map<String, dynamic>> _readReturnRow(
    SupabaseClient client,
    String returnId,
  ) async {
    Map<String, dynamic>? row;
    for (int attempt = 0; attempt < 4; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(Duration(milliseconds: 150 * attempt));
      }
      row = await client
          .from('sale_returns')
          .select()
          .eq('id', returnId)
          .maybeSingle();
      if (row != null) return row;
    }
    throw const ReturnException(
      type: ReturnFailureType.invalidResponse,
      cause: 'sale_returns row could not be read back after a write.',
    );
  }

  Future<SaleReturnModel> getReturn(String returnId) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> row = await _readReturnRow(client, returnId);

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

    final Map<String, dynamic> finalRow =
        await _readReturnRow(client, returnId);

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

    final Map<String, dynamic> finalRow =
        await _readReturnRow(client, returnId);

    return SaleReturnModel.fromMap(finalRow);
  }

  Future<SaleReturnModel> confirmReturn(String returnId) async {
    final SupabaseClient client = _requireClient();

    // The update is asked to return the row it touched. An empty result means
    // the statement matched nothing (row level security or a wrong id), which
    // must surface as a failure: silently returning the unchanged draft would
    // tell the cashier the return was confirmed when it was not.
    final List<Map<String, dynamic>> updated = await client
        .from('sale_returns')
        .update(<String, dynamic>{'status': 'confirmed'})
        .eq('id', returnId)
        .select();

    if (updated.isEmpty) {
      throw const ReturnException(
        type: ReturnFailureType.unauthorized,
        cause: 'sale_returns update matched no row (status -> confirmed).',
      );
    }

    return SaleReturnModel.fromMap(updated.first);
  }

  Future<SaleReturnModel> cancelReturn(String returnId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> updated = await client
        .from('sale_returns')
        .update(<String, dynamic>{'status': 'cancelled'})
        .eq('id', returnId)
        .select();

    if (updated.isEmpty) {
      throw const ReturnException(
        type: ReturnFailureType.unauthorized,
        cause: 'sale_returns update matched no row (status -> cancelled).',
      );
    }

    return SaleReturnModel.fromMap(updated.first);
  }

  /// بيمسح مسودة فاتورة. بيرجّع false لو الصف مش موجود/مش مسودة
  /// (المؤكدة بتتلغي مش بتتحذف).
  Future<bool> deleteDraftSale(String saleId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> deleted = await client
        .from('sales')
        .delete()
        .eq('id', saleId)
        .eq('status', 'draft')
        .select('id');

    return deleted.isNotEmpty;
  }

  /// بيمسح مسودة مرتجع. بيرجّع false لو الصف مش موجود/مش مسودة.
  Future<bool> deleteDraftReturn(String returnId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> deleted = await client
        .from('sale_returns')
        .delete()
        .eq('id', returnId)
        .eq('status', 'draft')
        .select('id');

    return deleted.isNotEmpty;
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
