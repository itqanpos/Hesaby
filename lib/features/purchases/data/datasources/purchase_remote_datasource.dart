// lib/features/purchases/data/datasources/purchase_remote_datasource.dart

import 'package:supabase_flutter/supabase_flutter.dart'
    show SupabaseClient, PostgrestException;

import '../../../../core/network/paged_fetch.dart';
import '../../../../core/utils/logger.dart';

import '../../domain/entities/purchase_return.dart';
import '../../domain/purchase_paid_totals.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../models/purchase_item_model.dart';
import '../models/purchase_model.dart';

class PurchaseRemoteDataSource {
  const PurchaseRemoteDataSource(this._client);

  final SupabaseClient? _client;

  bool get isAvailable => _client != null;

  static const int defaultLimit = 100;

  /// Marker stored in `supplier_payments.notes` for the initial payment
  /// that corresponds to `purchases.paid_amount`. Used to distinguish the
  /// auto-generated payment from user-recorded payments.
  static const String initialPaymentMarker = 'دفعة عند الإنشاء';

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  Future<List<PurchaseModel>> listPurchases(
    String companyId, {
    String? branchId,
    String? status,
    int? limit,
  }) async {
    final SupabaseClient client = _requireClient();

    final int effectiveLimit =
        (limit == null || limit <= 0) ? defaultLimit : limit;

    var query = client.from('purchases').select().eq('company_id', companyId);

    if (branchId != null) {
      query = query.eq('branch_id', branchId);
    }
    if (status != null) {
      query = query.eq('status', status);
    }

    final List<Map<String, dynamic>> rows = await query
        .order('purchase_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(effectiveLimit);

    return rows.map(PurchaseModel.fromMap).toList(growable: false);
  }

  Future<PurchaseModel> getPurchase(String purchaseId) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> row = await client
        .from('purchases')
        .select()
        .eq('id', purchaseId)
        .single();

    return PurchaseModel.fromMap(row);
  }

  Future<List<PurchaseItemModel>> listPurchaseItems(
    String purchaseId,
  ) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await client
        .from('purchase_items')
        .select()
        .eq('purchase_id', purchaseId)
        .order('created_at', ascending: true);

    return rows.map(PurchaseItemModel.fromMap).toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // Writes
  // ---------------------------------------------------------------------------

  Future<PurchaseModel> createPurchase({
    required String companyId,
    required String branchId,
    required String supplierId,
    required DateTime purchaseDate,
    required List<PurchaseItemDraft> items,
    String? invoiceNumber,
    required double discount,
    required double taxAmount,
    required double paidAmount,
    required String paymentMethod,
    String? notes,
    String? warehouseId,
    String status = 'confirmed',
  }) async {
    final SupabaseClient client = _requireClient();

    final String? createdBy = client.auth.currentUser?.id;

    // A paid purchase goes through one database function so the invoice, its
    // items, the supplier payment and the cash movement are one transaction:
    // if the cash shift guard refuses the payment, nothing is written at all.
    if (paidAmount > 0) {
      return _createPaidPurchase(
        client: client,
        companyId: companyId,
        branchId: branchId,
        supplierId: supplierId,
        purchaseDate: purchaseDate,
        items: items,
        invoiceNumber: invoiceNumber,
        discount: discount,
        taxAmount: taxAmount,
        paidAmount: paidAmount,
        paymentMethod: paymentMethod,
        notes: notes,
        warehouseId: warehouseId,
        status: status,
      );
    }

    final String effectiveInvoiceNumber =
        await _resolveInvoiceNumber(client, companyId, invoiceNumber);

    // Insert the header with paid_amount = 0 (avoids the `paid_amount <= total`
    // CHECK constraint firing before line items are inserted and the total
    // is computed by the database trigger).
    final Map<String, dynamic> headerPayload = <String, dynamic>{
      'company_id': companyId,
      'branch_id': branchId,
      'supplier_id': supplierId,
      'purchase_date': _formatDate(purchaseDate),
      'invoice_number': effectiveInvoiceNumber,
      'discount': discount,
      'tax_amount': taxAmount,
      'paid_amount': 0.0,
      'payment_method': paymentMethod,
      'status': 'draft',
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      if (createdBy != null) 'created_by': createdBy,
      // مخزن الفاتورة: كل مخزن رصيده لوحده، فالشراء بيتعمّر في المخزن
      // اللي الكاشير شايفه. لو القاعدة لسه ما فيهاش العمود، بنكتب من غيره.
      if (warehouseId != null && warehouseId.isNotEmpty)
        'warehouse_id': warehouseId,
    };

    Map<String, dynamic> headerRow;
    try {
      headerRow = await client
          .from('purchases')
          .insert(headerPayload)
          .select()
          .single();
    } on PostgrestException catch (error) {
      if (!_isMissingColumn(error)) rethrow;
      AppLogger.warning(
        'purchases.warehouse_id is not deployed yet (${error.code}); '
        'the purchase keeps the branch default warehouse.',
      );
      final Map<String, dynamic> fallback =
          Map<String, dynamic>.from(headerPayload)..remove('warehouse_id');
      headerRow = await client
          .from('purchases')
          .insert(fallback)
          .select()
          .single();
    }

    final Object? rawId = headerRow['id'];
    if (rawId is! String || rawId.isEmpty) {
      throw const PurchaseException(
        type: PurchaseFailureType.invalidResponse,
        cause: 'Inserted purchase is missing an id.',
      );
    }
    final String purchaseId = rawId;

    if (items.isNotEmpty) {
      try {
        await _insertItems(
          client: client,
          companyId: companyId,
          purchaseId: purchaseId,
          items: items,
        );
      } on Object {
        await _bestEffortCancel(client, purchaseId);
        rethrow;
      }
    }

    // Persist the initial payment: update `purchases.paid_amount` AND insert
    // a matching row in `supplier_payments`, so the supplier statement
    // reflects the payment instead of showing it as still owed.
    //
    // This must not fail quietly. The header was inserted with paid_amount = 0
    // (see above), so if this step does not complete the invoice is left
    // looking unpaid: no supplier payment, no cash movement, supplier still
    // owed. A failure here is reported and the draft is cancelled, so the shop
    // never ends up with a "paid" invoice that has no money behind it.
    if (paidAmount > 0) {
      try {
        await client.from('supplier_payments').insert(<String, dynamic>{
          'company_id': companyId,
          'supplier_id': supplierId,
          'purchase_id': purchaseId,
          'amount': paidAmount,
          'payment_method': paymentMethod,
          'payment_date': _formatDate(purchaseDate),
          'notes': initialPaymentMarker,
          if (createdBy != null) 'created_by': createdBy,
        });

        await client
            .from('purchases')
            .update(<String, dynamic>{'paid_amount': paidAmount})
            .eq('id', purchaseId);
      } on Object catch (error, stackTrace) {
        // The purchase stays a draft: nothing was paid, so there is nothing to
        // hide, and cancelling it would leave a cancelled invoice behind for
        // every retry the shop makes. The guard's own message is kept so the
        // screen can say "open a shift" instead of a generic failure.
        final String raw = error.toString().toLowerCase();
        final PurchaseFailureType type = raw.contains('shift_previous_day_open')
            ? PurchaseFailureType.shiftPreviousDayOpen
            : raw.contains('shift_required')
                ? PurchaseFailureType.shiftRequired
                : PurchaseFailureType.updateNotApplied;
        Error.throwWithStackTrace(
          PurchaseException(
            type: type,
            cause: 'Could not record the paid amount of $paidAmount on the '
                'new purchase. The purchase was saved as a draft with nothing '
                'paid. ($error)',
          ),
          stackTrace,
        );
      }
    }

    final Map<String, dynamic> finalRow = await client
        .from('purchases')
        .select()
        .eq('id', purchaseId)
        .single();

    return PurchaseModel.fromMap(finalRow);
  }

  Future<PurchaseModel> updateDraft({
    required String purchaseId,
    required String companyId,
    required String branchId,
    required String supplierId,
    required DateTime purchaseDate,
    required List<PurchaseItemDraft> items,
    String? invoiceNumber,
    required double discount,
    required double taxAmount,
    required double paidAmount,
    required String paymentMethod,
    String? notes,
  }) async {
    final SupabaseClient client = _requireClient();

    // The paid amount is NOT part of the header payload: writing 0 here and
    // re-applying it afterwards is what used to wipe a real payment when the
    // form arrived with an empty paid field.
    final Map<String, dynamic> headerPayload = <String, dynamic>{
      'branch_id': branchId,
      'supplier_id': supplierId,
      'purchase_date': _formatDate(purchaseDate),
      'discount': discount,
      'tax_amount': taxAmount,
      'payment_method': paymentMethod,
      'invoice_number':
          (invoiceNumber != null && invoiceNumber.trim().isNotEmpty)
              ? invoiceNumber.trim()
              : null,
      'notes': (notes != null && notes.trim().isNotEmpty)
          ? notes.trim()
          : null,
    };

    await client
        .from('purchases')
        .update(headerPayload)
        .eq('id', purchaseId);

    await client
        .from('purchase_items')
        .delete()
        .eq('purchase_id', purchaseId);

    if (items.isNotEmpty) {
      await _insertItems(
        client: client,
        companyId: companyId,
        purchaseId: purchaseId,
        items: items,
      );
    }

    // Reconcile the initial payment, but only when the amount the shop typed
    // actually differs from what is already recorded. The delete below removes
    // a real payment (and the cash movement behind it), so it must never run
    // just because the form opened with an empty paid field.
    //
    // Only rows tagged with [initialPaymentMarker] are touched, so
    // user-recorded payments (added via `supplier_payment_dialog`) are
    // preserved.
    final List<Map<String, dynamic>> marked = await client
        .from('supplier_payments')
        .select('id, amount')
        .eq('purchase_id', purchaseId)
        .eq('notes', initialPaymentMarker);

    final double recordedAmount = marked.isEmpty
        ? 0
        : (marked.first['amount'] as num?)?.toDouble() ?? 0;

    if ((paidAmount - recordedAmount).abs() > 0.004) {
      // التصحيح كله بيحصل في الدالة على السيرفر: مسح الحركة القديمة، مسح
      // الدفعة، إدراج الجديدة، وتحديث `paid_amount` — في transaction واحد.
      //
      // قبل كده كان تلات نداءات من التطبيق، وأولهم (مسح الدفعة) بيترفض من
      // `trg_cash_guard_document_delete` لأن الدفعة ليها حركة خزنة — فكل
      // تعديل مدفوع على فاتورة موجودة كان بيفشل.
      await client.rpc(
        'update_purchase_paid_amount',
        params: <String, dynamic>{
          'p_purchase_id': purchaseId,
          'p_new_amount': paidAmount,
        },
      );
    }

    final Map<String, dynamic> finalRow = await client
        .from('purchases')
        .select()
        .eq('id', purchaseId)
        .single();

    return PurchaseModel.fromMap(finalRow);
  }

  Future<PurchaseModel> confirmPurchase(String purchaseId) async {
    final SupabaseClient client = _requireClient();

    // Ask for the row the statement touched. An empty result means it matched
    // nothing — the purchase was left exactly as it was — and that must not be
    // reported as "the invoice does not exist".
    final List<Map<String, dynamic>> updated = await client
        .from('purchases')
        .update(<String, dynamic>{'status': 'confirmed'})
        .eq('id', purchaseId)
        .select();

    if (updated.isEmpty) {
      throw const PurchaseException(
        type: PurchaseFailureType.updateNotApplied,
        cause: 'purchases update matched no row (status -> confirmed).',
      );
    }

    final PurchaseModel confirmed = PurchaseModel.fromMap(updated.first);
    if (confirmed.status != 'confirmed') {
      // A trigger can keep the invoice a draft (stock or shift guard). Report
      // that instead of letting the screen claim the invoice was confirmed.
      throw PurchaseException(
        type: PurchaseFailureType.updateNotApplied,
        cause: 'Purchase ${confirmed.id} is still "${confirmed.status}" after '
            'the confirm request.',
      );
    }

    return confirmed;
  }

  Future<PurchaseModel> cancelPurchase(String purchaseId) async {
    final SupabaseClient client = _requireClient();

    final Map<String, dynamic> row = await client
        .from('purchases')
        .update(<String, dynamic>{'status': 'cancelled'})
        .eq('id', purchaseId)
        .select()
        .single();

    return PurchaseModel.fromMap(row);
  }

  /// بيمسح مسودة شراء. بيرجّع false لو الصف مش موجود/مش مسودة — الحذف من
  /// غير قراءة راجعة كان هيبان نجاح وهو مامسحش.
  Future<bool> deleteDraftPurchase(String purchaseId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await client
        .from('purchases')
        .delete()
        .eq('id', purchaseId)
        .eq('status', 'draft')
        .select('id');

    return rows.isNotEmpty;
  }

  /// Creates a paid purchase through `create_purchase_with_payment`, which
  /// writes the header, items, payment and cash movement in one transaction
  /// and confirms the invoice.
  Future<PurchaseModel> _createPaidPurchase({
    required SupabaseClient client,
    required String companyId,
    required String branchId,
    required String supplierId,
    required DateTime purchaseDate,
    required List<PurchaseItemDraft> items,
    String? invoiceNumber,
    required double discount,
    required double taxAmount,
    required double paidAmount,
    required String paymentMethod,
    String? notes,
    String? warehouseId,
    String status = 'confirmed',
  }) async {
    final dynamic id = await client.rpc(
      'create_purchase_with_payment',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_branch_id': branchId,
        'p_supplier_id': supplierId,
        'p_purchase_date': _formatDate(purchaseDate),
        'p_items': <Map<String, dynamic>>[
          for (final PurchaseItemDraft item in items)
            <String, dynamic>{
              'product_id': item.productId,
              'unit_id': item.unitId,
              'quantity': item.quantity,
              'unit_cost': item.unitCost,
              if (item.notes != null && item.notes!.trim().isNotEmpty)
                'notes': item.notes!.trim(),
            },
        ],
        'p_discount': discount,
        'p_tax_amount': taxAmount,
        'p_paid_amount': paidAmount,
        'p_payment_method': paymentMethod,
        if (notes != null && notes.trim().isNotEmpty) 'p_notes': notes.trim(),
        if (invoiceNumber != null && invoiceNumber.trim().isNotEmpty)
          'p_invoice_number': invoiceNumber.trim(),
        if (warehouseId != null && warehouseId.isNotEmpty)
          'p_warehouse_id': warehouseId,
        // «حفظ كمسودة» لازم يفضل مسودة حتى لو فيه مبلغ مدفوع.
        'p_status': status,
      },
    );

    final String? purchaseId = id is String ? id : null;
    if (purchaseId == null || purchaseId.isEmpty) {
      throw const PurchaseException(
        type: PurchaseFailureType.invalidResponse,
        cause: 'create_purchase_with_payment returned no purchase id.',
      );
    }

    final Map<String, dynamic> row = await client
        .from('purchases')
        .select()
        .eq('id', purchaseId)
        .single();

    return PurchaseModel.fromMap(row);
  }

  /// المدفوع لكل فاتورة في الشركة، مفتاحه `purchase_id`.
  ///
  /// نفس تعريف شاشة الموردين (وشاشة المشتريات): `paid_amount` + الدفعات
  /// المسجلة على الفاتورة، والصفوف اللي بتنسخ `paid_amount` بتتخطى.
  /// PostgREST بيرجّع 1000 صف كحد أقصى، فبنقرا كل الصفحات.
  Future<Map<String, double>> loadPaidTotalsByPurchase(
    String companyId,
  ) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> purchases = await pageAll(
      (int from, int to) => client
          .from('purchases')
          .select('id, paid_amount')
          .eq('company_id', companyId)
          .order('id')
          .range(from, to),
    );

    final List<Map<String, dynamic>> payments = await pageAll(
      (int from, int to) => client
          .from('supplier_payments')
          .select('purchase_id, amount, notes')
          .eq('company_id', companyId)
          .not('purchase_id', 'is', null)
          .order('id')
          .range(from, to),
    );

    return paidTotalsByPurchase(
      purchases: <({String purchaseId, double paidAmount})>[
        for (final Map<String, dynamic> row in purchases)
          if (row['id'] is String)
            (
              purchaseId: row['id'] as String,
              paidAmount: _amount(row['paid_amount']),
            ),
      ],
      payments: <({String? purchaseId, double amount, String? notes})>[
        for (final Map<String, dynamic> row in payments)
          (
            purchaseId: row['purchase_id'] as String?,
            amount: _amount(row['amount']),
            notes: row['notes'] as String?,
          ),
      ],
    );
  }

  /// مرتجعات الشراء المؤكدة لكل فاتورة، مفتاحه `purchase_id`.
  ///
  /// المرتجع الملغي مش بيتحسب: بضاعته رجعت للمورد من جديد.
  Future<Map<String, double>> loadConfirmedReturnsByPurchase(
    String companyId,
  ) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await pageAll(
      (int from, int to) => client
          .from('purchase_returns')
          .select('purchase_id, total')
          .eq('company_id', companyId)
          .eq('status', 'confirmed')
          .order('id')
          .range(from, to),
    );

    final Map<String, double> returns = <String, double>{};
    for (final Map<String, dynamic> row in rows) {
      final Object? id = row['purchase_id'];
      if (id is! String || id.isEmpty) continue;
      returns[id] = (returns[id] ?? 0) + _amount(row['total']);
    }
    return returns;
  }

  static double _amount(Object? raw) =>
      raw is num ? raw.toDouble() : double.tryParse('${raw ?? ''}') ?? 0;

  // ---------------------------------------------------------------------------
  // Purchase returns (مرتجع شراء)
  // ---------------------------------------------------------------------------

  /// مرتجعات الشراء المسجّلة على فاتورة معيّنة، أو كل مرتجعات الشركة.
  Future<List<Map<String, dynamic>>> listPurchaseReturns(
    String companyId, {
    String? purchaseId,
  }) async {
    final SupabaseClient client = _requireClient();

    var query =
        client.from('purchase_returns').select().eq('company_id', companyId);

    if (purchaseId != null && purchaseId.isNotEmpty) {
      query = query.eq('purchase_id', purchaseId);
    }

    final List<Map<String, dynamic>> rows = await query
        .order('return_date', ascending: false)
        .order('created_at', ascending: false);

    return rows;
  }

  /// بنود مرتجع واحد زي ما القاعدة كتبتها.
  ///
  /// `product_name` مخزّن في البند نفسه (تريجر `fill_item_product_name`)،
  /// فالمستند بيطبع الاسم وقت التسجيل مش اسم المنتج الحالي.
  Future<List<Map<String, dynamic>>> listPurchaseReturnItems(
    String returnId,
  ) async {
    final SupabaseClient client = _requireClient();

    return client
        .from('purchase_return_items')
        .select()
        .eq('return_id', returnId)
        .order('created_at');
  }

  /// الكمية المرتجعة فعليًا لكل بند فاتورة، مفتاحها `purchase_item_id`.
  ///
  /// المرتجعات الملغية مش بتتحسب: كميتها رجعت للمخزن والمورد من جديد.
  Future<Map<String, double>> returnedQuantities(String purchaseId) async {
    final SupabaseClient client = _requireClient();

    final List<Map<String, dynamic>> rows = await client
        .from('purchase_return_items')
        .select(
          'purchase_item_id, quantity, '
          'purchase_returns!inner(purchase_id, status)',
        )
        .eq('purchase_returns.purchase_id', purchaseId)
        .eq('purchase_returns.status', 'confirmed');

    final Map<String, double> quantities = <String, double>{};
    for (final Map<String, dynamic> row in rows) {
      final Object? id = row['purchase_item_id'];
      if (id is! String || id.isEmpty) {
        continue;
      }
      final Object? raw = row['quantity'];
      final double quantity =
          raw is num ? raw.toDouble() : double.tryParse('$raw') ?? 0;
      quantities[id] = (quantities[id] ?? 0) + quantity;
    }
    return quantities;
  }

  /// يسجّل مرتجع شراء كامل عبر `create_purchase_return` ويرجّع رقمه.
  ///
  /// الدالة نفسها بتعمل الهيدر والبنود وحركة المخزون السالبة، وحركة الكاش
  /// لو الاسترداد نقدي/بطاقة. أي رفض منها بيوصل كـ`PurchaseException`.
  Future<String> createPurchaseReturn({
    required String companyId,
    required String branchId,
    required String supplierId,
    required String purchaseId,
    required DateTime returnDate,
    required List<PurchaseReturnDraft> items,
    required String refundMethod,
    String? notes,
  }) async {
    final SupabaseClient client = _requireClient();

    final dynamic id = await client.rpc(
      'create_purchase_return',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_branch_id': branchId,
        'p_supplier_id': supplierId,
        'p_purchase_id': purchaseId,
        'p_return_date': _formatDate(returnDate),
        'p_items': <Map<String, dynamic>>[
          for (final PurchaseReturnDraft item in items) item.toJson(),
        ],
        'p_refund_method': refundMethod,
        if (notes != null && notes.trim().isNotEmpty) 'p_notes': notes.trim(),
      },
    );

    final String? returnId = id is String ? id : null;
    if (returnId == null || returnId.isEmpty) {
      throw const PurchaseException(
        type: PurchaseFailureType.invalidResponse,
        cause: 'create_purchase_return returned no id.',
      );
    }
    return returnId;
  }

  static Future<String> _resolveInvoiceNumber(
    SupabaseClient client,
    String companyId,
    String? supplied,
  ) async {
    final String trimmed = (supplied ?? '').trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }

    final Object? raw = await client.rpc(
      'next_purchase_invoice_number',
      params: <String, dynamic>{'p_company_id': companyId},
    );

    if (raw is String && raw.trim().isNotEmpty) {
      return raw.trim();
    }

    throw const PurchaseException(
      type: PurchaseFailureType.invalidResponse,
      cause:
          'next_purchase_invoice_number returned an unexpected value.',
    );
  }

  static Future<void> _insertItems({
    required SupabaseClient client,
    required String companyId,
    required String purchaseId,
    required List<PurchaseItemDraft> items,
  }) async {
    final List<Map<String, dynamic>> payloads =
        <Map<String, dynamic>>[
      for (final PurchaseItemDraft item in items)
        <String, dynamic>{
          'company_id': companyId,
          'purchase_id': purchaseId,
          'product_id': item.productId,
          'unit_id': item.unitId,
          'quantity': item.quantity,
          'unit_cost': item.unitCost,
          'line_total': item.quantity * item.unitCost,
          if (item.notes != null && item.notes!.trim().isNotEmpty)
            'notes': item.notes!.trim(),
        },
    ];

    await client.from('purchase_items').insert(payloads);
  }

  static Future<void> _bestEffortCancel(
    SupabaseClient client,
    String purchaseId,
  ) async {
    try {
      await client
          .from('purchases')
          .update(<String, dynamic>{'status': 'cancelled'})
          .eq('id', purchaseId);
    } on Object {
      // Ignored by design.
    }
  }

  static String _formatDate(DateTime value) {
    final String year = value.year.toString().padLeft(4, '0');
    final String month = value.month.toString().padLeft(2, '0');
    final String day = value.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  SupabaseClient _requireClient() {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const PurchaseException(
        type: PurchaseFailureType.unknown,
        cause: _supabaseUnavailableMessage,
      );
    }
    return client;
  }

  static const String _supabaseUnavailableMessage =
      'Supabase client is not initialised.';

  /// القاعدة القديمة ما فيهاش العمود (PGRST204 / 42703).
  bool _isMissingColumn(PostgrestException error) {
    if (error.code == 'PGRST204' || error.code == '42703') return true;
    final String text = error.message.toLowerCase();
    return text.contains('column') && text.contains('does not exist');
  }
}
