// lib/features/purchases/data/repositories/purchase_repository_impl.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../../core/utils/logger.dart';
import '../../domain/entities/purchase.dart';
import '../../domain/entities/purchase_item.dart';
import '../../domain/entities/purchase_return.dart';
import '../../domain/entities/purchase_return_receipt.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../datasources/purchase_remote_datasource.dart';
import '../models/purchase_item_model.dart';
import '../models/purchase_model.dart';

class PurchaseRepositoryImpl implements PurchaseRepository {
  const PurchaseRepositoryImpl(this._remoteDataSource);

  final PurchaseRemoteDataSource _remoteDataSource;

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  @override
  Future<List<Purchase>> listPurchases(
    String companyId, {
    String? branchId,
    String? status,
    int? limit,
  }) async {
    try {
      final List<PurchaseModel> models =
          await _remoteDataSource.listPurchases(
        companyId,
        branchId: branchId,
        status: status,
        limit: limit,
      );
      return models
          .map((PurchaseModel model) => model.toEntity())
          .toList(growable: false);
    } on FormatException catch (error, stackTrace) {
      throw _mapInvalidResponse(error, stackTrace, operation: 'listPurchases');
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapPostgrest(error, stackTrace, operation: 'listPurchases');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapAuth(error, stackTrace, operation: 'listPurchases');
    } on PurchaseException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapUnknown(error, stackTrace, operation: 'listPurchases');
    }
  }

  @override
  Future<Purchase> getPurchase(String purchaseId) async {
    try {
      final PurchaseModel model =
          await _remoteDataSource.getPurchase(purchaseId);
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapInvalidResponse(error, stackTrace, operation: 'getPurchase');
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapPostgrest(error, stackTrace, operation: 'getPurchase');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapAuth(error, stackTrace, operation: 'getPurchase');
    } on PurchaseException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapUnknown(error, stackTrace, operation: 'getPurchase');
    }
  }

  @override
  Future<List<PurchaseItem>> listPurchaseItems(String purchaseId) async {
    try {
      final List<PurchaseItemModel> models =
          await _remoteDataSource.listPurchaseItems(purchaseId);
      return models
          .map((PurchaseItemModel model) => model.toEntity())
          .toList(growable: false);
    } on FormatException catch (error, stackTrace) {
      throw _mapInvalidResponse(
        error,
        stackTrace,
        operation: 'listPurchaseItems',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapPostgrest(error, stackTrace, operation: 'listPurchaseItems');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapAuth(error, stackTrace, operation: 'listPurchaseItems');
    } on PurchaseException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapUnknown(error, stackTrace, operation: 'listPurchaseItems');
    }
  }

  // ---------------------------------------------------------------------------
  // Writes
  // ---------------------------------------------------------------------------

  @override
  Future<Purchase> createPurchase({
    required String companyId,
    required String branchId,
    required String supplierId,
    required DateTime purchaseDate,
    List<PurchaseItemDraft> items = const <PurchaseItemDraft>[],
    String? invoiceNumber,
    double discount = 0,
    double taxAmount = 0,
    double paidAmount = 0,
    String paymentMethod = 'cash',
    String? notes,
    String? warehouseId,
    String status = 'confirmed',
  }) async {
    try {
      final PurchaseModel model = await _remoteDataSource.createPurchase(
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
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapInvalidResponse(error, stackTrace, operation: 'createPurchase');
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapPostgrest(error, stackTrace, operation: 'createPurchase');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapAuth(error, stackTrace, operation: 'createPurchase');
    } on PurchaseException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapUnknown(error, stackTrace, operation: 'createPurchase');
    }
  }

  @override
  Future<Purchase> updateDraft({
    required String purchaseId,
    required String companyId,
    required String branchId,
    required String supplierId,
    required DateTime purchaseDate,
    required List<PurchaseItemDraft> items,
    String? invoiceNumber,
    double discount = 0,
    double taxAmount = 0,
    double paidAmount = 0,
    String paymentMethod = 'cash',
    String? notes,
  }) async {
    try {
      final PurchaseModel model = await _remoteDataSource.updateDraft(
        purchaseId: purchaseId,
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
      );
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapInvalidResponse(error, stackTrace, operation: 'updateDraft');
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapPostgrest(error, stackTrace, operation: 'updateDraft');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapAuth(error, stackTrace, operation: 'updateDraft');
    } on PurchaseException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapUnknown(error, stackTrace, operation: 'updateDraft');
    }
  }

  @override
  Future<Purchase> confirmPurchase(String purchaseId) async {
    try {
      final PurchaseModel model =
          await _remoteDataSource.confirmPurchase(purchaseId);
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapInvalidResponse(
        error,
        stackTrace,
        operation: 'confirmPurchase',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapPostgrest(error, stackTrace, operation: 'confirmPurchase');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapAuth(error, stackTrace, operation: 'confirmPurchase');
    } on PurchaseException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapUnknown(error, stackTrace, operation: 'confirmPurchase');
    }
  }

  @override
  Future<Purchase> cancelPurchase(String purchaseId) async {
    try {
      final PurchaseModel model =
          await _remoteDataSource.cancelPurchase(purchaseId);
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapInvalidResponse(
        error,
        stackTrace,
        operation: 'cancelPurchase',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapPostgrest(error, stackTrace, operation: 'cancelPurchase');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapAuth(error, stackTrace, operation: 'cancelPurchase');
    } on PurchaseException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapUnknown(error, stackTrace, operation: 'cancelPurchase');
    }
  }

  @override
  Future<void> deleteDraft(String purchaseId) async {
    try {
      final bool deleted =
          await _remoteDataSource.deleteDraftPurchase(purchaseId);
      if (!deleted) {
        throw const PurchaseException(
          type: PurchaseFailureType.notFound,
          cause: 'المسودة مش موجودة أو مش مسموح تحذفها.',
        );
      }
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapPostgrest(error, stackTrace, operation: 'deleteDraft');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapAuth(error, stackTrace, operation: 'deleteDraft');
    } on PurchaseException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapUnknown(error, stackTrace, operation: 'deleteDraft');
    }
  }

  // ---------------------------------------------------------------------------
  // Purchase returns (مرتجع شراء)
  // ---------------------------------------------------------------------------

  @override
  Future<List<PurchaseReturn>> listPurchaseReturns({
    required String companyId,
    String? purchaseId,
  }) async {
    try {
      final List<Map<String, dynamic>> rows = await _remoteDataSource
          .listPurchaseReturns(companyId, purchaseId: purchaseId);
      return rows.map(_returnFromMap).toList(growable: false);
    } on FormatException catch (error, stackTrace) {
      throw _mapInvalidResponse(
        error,
        stackTrace,
        operation: 'listPurchaseReturns',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapPostgrest(
        error,
        stackTrace,
        operation: 'listPurchaseReturns',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapAuth(error, stackTrace, operation: 'listPurchaseReturns');
    } on PurchaseException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapUnknown(error, stackTrace, operation: 'listPurchaseReturns');
    }
  }

  @override
  Future<List<PurchaseReturnItemRow>> listPurchaseReturnItems(
    String returnId,
  ) async {
    try {
      final List<Map<String, dynamic>> rows =
          await _remoteDataSource.listPurchaseReturnItems(returnId);
      return rows.map(_returnItemFromMap).toList(growable: false);
    } on FormatException catch (error, stackTrace) {
      throw _mapInvalidResponse(
        error,
        stackTrace,
        operation: 'listPurchaseReturnItems',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapPostgrest(
        error,
        stackTrace,
        operation: 'listPurchaseReturnItems',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapAuth(error, stackTrace, operation: 'listPurchaseReturnItems');
    } on PurchaseException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapUnknown(
        error,
        stackTrace,
        operation: 'listPurchaseReturnItems',
      );
    }
  }

  /// صف `purchase_return_items` → [PurchaseReturnItemRow].
  ///
  /// متسامح مع أي عمود ناقص زي باقي القراءات: المستند يطبع اللي موجود.
  PurchaseReturnItemRow _returnItemFromMap(Map<String, dynamic> row) {
    final Object? name = row['product_name'];
    final Object? unit = row['unit_id'];
    return PurchaseReturnItemRow(
      productName: name is String && name.trim().isNotEmpty
          ? name.trim()
          : '—',
      unitId: unit is String ? unit : '',
      quantity: _toDouble(row['quantity']),
      unitCost: _toDouble(row['unit_cost']),
      lineTotal: _toDouble(row['line_total']),
    );
  }

  @override
  Future<Map<String, double>> returnedQuantities(String purchaseId) async {
    try {
      return await _remoteDataSource.returnedQuantities(purchaseId);
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapPostgrest(
        error,
        stackTrace,
        operation: 'returnedQuantities',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapAuth(error, stackTrace, operation: 'returnedQuantities');
    } on PurchaseException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapUnknown(error, stackTrace, operation: 'returnedQuantities');
    }
  }

  @override
  Future<Map<String, double>> paidTotalsByPurchase(String companyId) async {
    try {
      return await _remoteDataSource.loadPaidTotalsByPurchase(companyId);
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapPostgrest(error, stackTrace, operation: 'paidTotalsByPurchase');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapAuth(error, stackTrace, operation: 'paidTotalsByPurchase');
    } on PurchaseException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapUnknown(error, stackTrace, operation: 'paidTotalsByPurchase');
    }
  }

  @override
  Future<Map<String, double>> confirmedReturnsByPurchase(
    String companyId,
  ) async {
    try {
      return await _remoteDataSource.loadConfirmedReturnsByPurchase(companyId);
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapPostgrest(
        error,
        stackTrace,
        operation: 'confirmedReturnsByPurchase',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapAuth(
        error,
        stackTrace,
        operation: 'confirmedReturnsByPurchase',
      );
    } on PurchaseException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapUnknown(
        error,
        stackTrace,
        operation: 'confirmedReturnsByPurchase',
      );
    }
  }

  @override
  Future<PurchaseReturn> createPurchaseReturn({
    required String companyId,
    required String branchId,
    required String supplierId,
    required String purchaseId,
    required DateTime returnDate,
    required List<PurchaseReturnDraft> items,
    required String refundMethod,
    String? notes,
  }) async {
    try {
      final String returnId =
          await _remoteDataSource.createPurchaseReturn(
        companyId: companyId,
        branchId: branchId,
        supplierId: supplierId,
        purchaseId: purchaseId,
        returnDate: returnDate,
        items: items,
        refundMethod: refundMethod,
        notes: notes,
      );

      // نقرأ الهيدر بعد الإنشاء عشان الشاشة تعرض الرقم الحقيقي
      // (`PRET-2026-0001`) والإجمالي اللي حسبته الدالة.
      final List<Map<String, dynamic>> rows = await _remoteDataSource
          .listPurchaseReturns(companyId, purchaseId: purchaseId);
      for (final Map<String, dynamic> row in rows) {
        if ('${row['id']}' == returnId) {
          return _returnFromMap(row);
        }
      }

      throw const PurchaseException(
        type: PurchaseFailureType.invalidResponse,
        cause: 'create_purchase_return row could not be read back.',
      );
    } on FormatException catch (error, stackTrace) {
      throw _mapInvalidResponse(
        error,
        stackTrace,
        operation: 'createPurchaseReturn',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapPostgrest(
        error,
        stackTrace,
        operation: 'createPurchaseReturn',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapAuth(error, stackTrace, operation: 'createPurchaseReturn');
    } on PurchaseException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapUnknown(error, stackTrace, operation: 'createPurchaseReturn');
    }
  }

  /// يقرأ صف `purchase_returns` من الـAPI. القراءة متسامحة مع أي عمود ناقص
  /// بدل ما ترمي استثناء يقفل الشاشة.
  static PurchaseReturn _returnFromMap(Map<String, dynamic> row) {
    return PurchaseReturn(
      id: '${row['id']}',
      companyId: '${row['company_id']}',
      branchId: '${row['branch_id']}',
      supplierId: '${row['supplier_id']}',
      purchaseId: row['purchase_id'] as String?,
      returnNumber: '${row['return_number'] ?? ''}',
      returnDate: _parseDate(row['return_date']) ?? DateTime.now(),
      refundMethod:
          '${row['refund_method'] ?? PurchaseRefundMethod.credit}',
      subtotal: _toDouble(row['subtotal']),
      total: _toDouble(row['total']),
      status: '${row['status'] ?? 'confirmed'}',
      notes: row['notes'] as String?,
      createdAt: _parseDate(row['created_at']) ?? DateTime.now(),
    );
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw == null) {
      return null;
    }
    return DateTime.tryParse('$raw');
  }

  static double _toDouble(Object? raw) {
    if (raw is num) {
      return raw.toDouble();
    }
    return double.tryParse('${raw ?? ''}') ?? 0;
  }

  // ---------------------------------------------------------------------------
  // Error mapping
  // ---------------------------------------------------------------------------

  static PurchaseException _mapInvalidResponse(
    FormatException error,
    StackTrace stackTrace, {
    required String operation,
  }) {
    AppLogger.error(
      'Invalid response during "$operation" (FormatException).',
      error,
      stackTrace,
    );
    return PurchaseException(
      type: PurchaseFailureType.invalidResponse,
      cause: error,
      stackTrace: stackTrace,
    );
  }

  static PurchaseException _mapPostgrest(
    supabase.PostgrestException error,
    StackTrace stackTrace, {
    required String operation,
  }) {
    final PurchaseFailureType type = _classifyPostgrest(error);

    AppLogger.warning(
      'PostgREST error during "$operation" mapped to ${type.name} '
      '(code: ${error.code ?? 'n/a'}).',
    );

    return PurchaseException(
      type: type,
      cause: error,
      stackTrace: stackTrace,
    );
  }

  static PurchaseException _mapAuth(
    supabase.AuthException error,
    StackTrace stackTrace, {
    required String operation,
  }) {
    AppLogger.warning(
      'Auth error during "$operation" mapped to unauthorized '
      '(code: ${error.code ?? 'n/a'}).',
    );

    return PurchaseException(
      type: PurchaseFailureType.unauthorized,
      cause: error,
      stackTrace: stackTrace,
    );
  }

  static PurchaseException _mapUnknown(
    Object error,
    StackTrace stackTrace, {
    required String operation,
  }) {
    final PurchaseFailureType type = _looksLikeNetworkFailure(error)
        ? PurchaseFailureType.network
        : PurchaseFailureType.unknown;

    AppLogger.error(
      'Unhandled error during "$operation" '
      '(runtimeType: ${error.runtimeType}, mapped: ${type.name}).',
      error,
      stackTrace,
    );

    return PurchaseException(
      type: type,
      cause: error,
      stackTrace: stackTrace,
    );
  }

  static PurchaseFailureType _classifyPostgrest(
    supabase.PostgrestException error,
  ) {
    final String code = (error.code ?? '').toUpperCase();
    final String message = error.message.toLowerCase();
    final String full = error.toString().toLowerCase();

    if (code == '23505') {
      if (full.contains('uniq_purchases_company_invoice_number') ||
          message.contains('invoice_number')) {
        return PurchaseFailureType.invoiceNumberConflict;
      }
      return PurchaseFailureType.invalidResponse;
    }

    if (code == '23503') {
      if (full.contains('purchases_supplier_company_fk')) {
        return PurchaseFailureType.supplierNotFound;
      }
      if (full.contains('purchases_branch_company_fk')) {
        return PurchaseFailureType.branchNotFound;
      }
      if (full.contains('purchase_items_product_company_fk')) {
        return PurchaseFailureType.productNotFound;
      }
      if (full.contains('purchase_items_unit_company_fk')) {
        return PurchaseFailureType.unitNotFound;
      }
      if (full.contains('purchase_items_purchase_company_fk')) {
        return PurchaseFailureType.notFound;
      }
      return PurchaseFailureType.notFound;
    }

    if (code == '23514') {
      if (message.contains('insufficient stock') ||
          full.contains('insufficient stock')) {
        return PurchaseFailureType.insufficientStock;
      }
      if (message.contains('without items') ||
          full.contains('cannot confirm purchase')) {
        return PurchaseFailureType.emptyPurchase;
      }
      if (message.contains('invalid purchase status transition') ||
          message.contains('cannot modify a') ||
          message.contains('must be created with status = draft') ||
          message.contains('cannot modify items of a')) {
        return PurchaseFailureType.invalidStatusTransition;
      }
      // ⬇️ إرجاع invalidResponse بدلاً من invalidStatusTransition كخطأ افتراضي
      return PurchaseFailureType.invalidResponse;
    }

    // The paid-amount guard (migration 202612120032) refuses with P0001 and a
    // stable message so the app can say what happened instead of showing a
    // raw database exception.
    if (code == 'P0001') {
      if (message.contains('shift_previous_day_open')) {
        return PurchaseFailureType.shiftPreviousDayOpen;
      }
      if (message.contains('shift_required')) {
        return PurchaseFailureType.shiftRequired;
      }
      if (message.contains('paid_amount_locked')) {
        return PurchaseFailureType.paidAmountLocked;
      }
      if (message.contains('paid_amount_mismatch')) {
        return PurchaseFailureType.paidAmountMismatch;
      }
      if (message.contains('return_exceeds_purchased')) {
        return PurchaseFailureType.returnExceedsPurchased;
      }
      if (message.contains('return_without_items')) {
        return PurchaseFailureType.returnWithoutItems;
      }
      if (message.contains('invalid_refund_method')) {
        return PurchaseFailureType.invalidRefundMethod;
      }
      if (message.contains('no_main_warehouse')) {
        return PurchaseFailureType.noMainWarehouse;
      }
      if (message.contains('no_cash_account')) {
        return PurchaseFailureType.noCashAccount;
      }
      if (message.contains('purchase_item_not_found')) {
        return PurchaseFailureType.purchaseItemNotFound;
      }
      if (message.contains('permission_denied')) {
        return PurchaseFailureType.unauthorized;
      }
      if (message.contains('invalid_return_quantity')) {
        return PurchaseFailureType.invalidResponse;
      }
    }

    if (code == 'PGRST116') {
      return PurchaseFailureType.notFound;
    }

    if (code.startsWith('42501') || code.startsWith('28')) {
      return PurchaseFailureType.unauthorized;
    }

    if (code.startsWith('42')) {
      return PurchaseFailureType.invalidResponse;
    }

    if (message.contains('permission denied') ||
        message.contains('row level security') ||
        message.contains('jwt')) {
      return PurchaseFailureType.unauthorized;
    }

    if (message.contains('insufficient stock')) {
      return PurchaseFailureType.insufficientStock;
    }
    if (message.contains('without items')) {
      return PurchaseFailureType.emptyPurchase;
    }
    if (message.contains('invalid purchase status transition') ||
        message.contains('cannot modify a') ||
        message.contains('cannot modify items of a')) {
      return PurchaseFailureType.invalidStatusTransition;
    }

    if (full.contains('uniq_purchases_company_invoice_number')) {
      return PurchaseFailureType.invoiceNumberConflict;
    }

    if (full.contains('purchases_supplier_company_fk')) {
      return PurchaseFailureType.supplierNotFound;
    }
    if (full.contains('purchases_branch_company_fk')) {
      return PurchaseFailureType.branchNotFound;
    }
    if (full.contains('purchase_items_product_company_fk')) {
      return PurchaseFailureType.productNotFound;
    }
    if (full.contains('purchase_items_unit_company_fk')) {
      return PurchaseFailureType.unitNotFound;
    }

    if (message.contains('duplicate key') ||
        message.contains('unique constraint')) {
      return PurchaseFailureType.invoiceNumberConflict;
    }

    if (message.contains('foreign key') ||
        message.contains('violates foreign key')) {
      return PurchaseFailureType.notFound;
    }

    if (_messageLooksLikeNetwork(message)) {
      return PurchaseFailureType.network;
    }

    return PurchaseFailureType.unknown;
  }

  static bool _looksLikeNetworkFailure(Object error) {
    final String description = error.toString().toLowerCase();
    return _messageLooksLikeNetwork(description);
  }

  static bool _messageLooksLikeNetwork(String value) {
    return value.contains('socket') ||
        value.contains('network') ||
        value.contains('connection') ||
        value.contains('timeout') ||
        value.contains('timed out') ||
        value.contains('unreachable') ||
        value.contains('failed host lookup') ||
        value.contains('clientexception');
  }
}
