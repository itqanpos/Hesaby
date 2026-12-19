// lib/features/sales/data/repositories/returns_repository_impl.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../../core/utils/logger.dart';
import '../../domain/entities/sale_return.dart';
import '../../domain/repositories/sales_repository.dart';
import '../datasources/sales_remote_datasource.dart';
import '../models/sale_return_model.dart';
import 'sales_failure_helpers.dart';

// ============================================================================
// ReturnsRepositoryImpl
// ============================================================================

/// Concrete implementation of [ReturnsRepository] backed by Supabase.
class ReturnsRepositoryImpl implements ReturnsRepository {
  const ReturnsRepositoryImpl(this._remoteDataSource);

  final SalesRemoteDataSource _remoteDataSource;

  @override
  Future<List<SaleReturn>> listReturns(
    String companyId, {
    String? branchId,
    String? saleId,
    String? status,
    int? limit,
  }) async {
    try {
      final List<SaleReturnModel> models =
          await _remoteDataSource.listReturns(
        companyId,
        branchId: branchId,
        saleId: saleId,
        status: status,
        limit: limit,
      );
      return models
          .map((SaleReturnModel model) => model.toEntity())
          .toList(growable: false);
    } on FormatException catch (error, stackTrace) {
      throw _mapReturnInvalidResponse(error, stackTrace, operation: 'listReturns');
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapReturnPostgrest(error, stackTrace, operation: 'listReturns');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapReturnAuth(error, stackTrace, operation: 'listReturns');
    } on ReturnException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapReturnUnknown(error, stackTrace, operation: 'listReturns');
    }
  }

  @override
  Future<SaleReturn> getReturn(String returnId) async {
    try {
      final SaleReturnModel model =
          await _remoteDataSource.getReturn(returnId);
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapReturnInvalidResponse(error, stackTrace, operation: 'getReturn');
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapReturnPostgrest(error, stackTrace, operation: 'getReturn');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapReturnAuth(error, stackTrace, operation: 'getReturn');
    } on ReturnException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapReturnUnknown(error, stackTrace, operation: 'getReturn');
    }
  }

  @override
  Future<List<SaleReturnItem>> listReturnItems(String returnId) async {
    try {
      final List<SaleReturnItemModel> models =
          await _remoteDataSource.listReturnItems(returnId);
      return models
          .map((SaleReturnItemModel model) => model.toEntity())
          .toList(growable: false);
    } on FormatException catch (error, stackTrace) {
      throw _mapReturnInvalidResponse(
        error,
        stackTrace,
        operation: 'listReturnItems',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapReturnPostgrest(error, stackTrace, operation: 'listReturnItems');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapReturnAuth(error, stackTrace, operation: 'listReturnItems');
    } on ReturnException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapReturnUnknown(error, stackTrace, operation: 'listReturnItems');
    }
  }

  @override
  Future<List<SaleReturn>> listReturnsForSale(String saleId) async {
    try {
      final List<SaleReturnModel> models =
          await _remoteDataSource.listReturnsForSale(saleId);
      return models
          .map((SaleReturnModel model) => model.toEntity())
          .toList(growable: false);
    } on FormatException catch (error, stackTrace) {
      throw _mapReturnInvalidResponse(
        error,
        stackTrace,
        operation: 'listReturnsForSale',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapReturnPostgrest(
        error,
        stackTrace,
        operation: 'listReturnsForSale',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapReturnAuth(error, stackTrace, operation: 'listReturnsForSale');
    } on ReturnException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapReturnUnknown(
        error,
        stackTrace,
        operation: 'listReturnsForSale',
      );
    }
  }

  // ⬇️ تم تعديل الدالة لاستقبال saleId كاختياري (String?)
  @override
  Future<SaleReturn> createReturn({
    required String companyId,
    required String branchId,
    String? saleId, // ⬅️ الآن اختياري
    String? customerId,
    required DateTime returnDate,
    required List<SaleReturnItemDraft> items,
    String refundMethod = 'credit_note',
    String? notes,
  }) async {
    try {
      final SaleReturnModel model = await _remoteDataSource.createReturn(
        companyId: companyId,
        branchId: branchId,
        saleId: saleId, // سيتم تمرير null للبيانات المستقلة
        customerId: customerId,
        returnDate: returnDate,
        items: items,
        refundMethod: refundMethod,
        notes: notes,
      );
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapReturnInvalidResponse(
        error,
        stackTrace,
        operation: 'createReturn',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapReturnPostgrest(error, stackTrace, operation: 'createReturn');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapReturnAuth(error, stackTrace, operation: 'createReturn');
    } on ReturnException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapReturnUnknown(error, stackTrace, operation: 'createReturn');
    }
  }

  // ⬇️ تم تعديل الدالة لاستقبال saleId كاختياري (String?)
  @override
  Future<SaleReturn> updateDraft({
    required String returnId,
    required String companyId,
    required String branchId,
    String? saleId, // ⬅️ الآن اختياري
    String? customerId,
    required DateTime returnDate,
    required List<SaleReturnItemDraft> items,
    String refundMethod = 'credit_note',
    String? notes,
  }) async {
    try {
      final SaleReturnModel model =
          await _remoteDataSource.updateReturnDraft(
        returnId: returnId,
        companyId: companyId,
        branchId: branchId,
        saleId: saleId,
        customerId: customerId,
        returnDate: returnDate,
        items: items,
        refundMethod: refundMethod,
        notes: notes,
      );
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapReturnInvalidResponse(
        error,
        stackTrace,
        operation: 'updateReturnDraft',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapReturnPostgrest(
        error,
        stackTrace,
        operation: 'updateReturnDraft',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapReturnAuth(error, stackTrace, operation: 'updateReturnDraft');
    } on ReturnException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapReturnUnknown(
        error,
        stackTrace,
        operation: 'updateReturnDraft',
      );
    }
  }

  @override
  Future<SaleReturn> confirmReturn(String returnId) async {
    try {
      final SaleReturnModel model =
          await _remoteDataSource.confirmReturn(returnId);
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapReturnInvalidResponse(
        error,
        stackTrace,
        operation: 'confirmReturn',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapReturnPostgrest(error, stackTrace, operation: 'confirmReturn');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapReturnAuth(error, stackTrace, operation: 'confirmReturn');
    } on ReturnException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapReturnUnknown(error, stackTrace, operation: 'confirmReturn');
    }
  }

  @override
  Future<SaleReturn> cancelReturn(String returnId) async {
    try {
      final SaleReturnModel model =
          await _remoteDataSource.cancelReturn(returnId);
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapReturnInvalidResponse(
        error,
        stackTrace,
        operation: 'cancelReturn',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapReturnPostgrest(error, stackTrace, operation: 'cancelReturn');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapReturnAuth(error, stackTrace, operation: 'cancelReturn');
    } on ReturnException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapReturnUnknown(error, stackTrace, operation: 'cancelReturn');
    }
  }
  @override
  Future<void> deleteDraftReturn(String returnId) async {
    try {
      final bool deleted = await _remoteDataSource.deleteDraftReturn(returnId);
      if (!deleted) {
        throw const ReturnException(
          type: ReturnFailureType.unauthorized,
          cause: 'المسودة مش موجودة أو مش مسموح تحذفها.',
        );
      }
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapReturnPostgrest(
        error,
        stackTrace,
        operation: 'deleteDraftReturn',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapReturnAuth(error, stackTrace, operation: 'deleteDraftReturn');
    } on ReturnException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapReturnUnknown(
        error,
        stackTrace,
        operation: 'deleteDraftReturn',
      );
    }
  }

  @override
  Future<Map<String, double>> returnableQuantities({
    required String companyId,
    required List<String> productIds,
  }) async {
    try {
      return await _remoteDataSource.fetchReturnableQuantities(
        companyId: companyId,
        productIds: productIds,
      );
    } on Object catch (error, stackTrace) {
      // The ceiling is a guard on the screen, not a reason to block it: an
      // unreadable count means "no ceiling here", and the database still
      // refuses an over-return when the return is confirmed.
      AppLogger.error(
        'Could not read the returnable quantities.',
        error,
        stackTrace,
      );
      return const <String, double>{};
    }
  }
}


// ============================================================================
// Return error mapping
// ============================================================================

ReturnException _mapReturnInvalidResponse(
  FormatException error,
  StackTrace stackTrace, {
  required String operation,
}) {
  AppLogger.error(
    'Return invalid response during "$operation" (FormatException).',
    error,
    stackTrace,
  );
  return ReturnException(
    type: ReturnFailureType.invalidResponse,
    cause: error,
    stackTrace: stackTrace,
  );
}

ReturnException _mapReturnPostgrest(
  supabase.PostgrestException error,
  StackTrace stackTrace, {
  required String operation,
}) {
  final ReturnFailureType type = _classifyReturnPostgrest(error);

  AppLogger.warning(
    'Return PostgREST error during "$operation" mapped to ${type.name} '
    '(code: ${error.code ?? 'n/a'}).',
  );

  return ReturnException(
    type: type,
    cause: error,
    stackTrace: stackTrace,
  );
}

ReturnException _mapReturnAuth(
  supabase.AuthException error,
  StackTrace stackTrace, {
  required String operation,
}) {
  AppLogger.warning(
    'Return auth error during "$operation" mapped to unauthorized '
    '(code: ${error.code ?? 'n/a'}).',
  );
  return ReturnException(
    type: ReturnFailureType.unauthorized,
    cause: error,
    stackTrace: stackTrace,
  );
}

ReturnException _mapReturnUnknown(
  Object error,
  StackTrace stackTrace, {
  required String operation,
}) {
  final ReturnFailureType type = looksLikeNetworkFailure(error)
      ? ReturnFailureType.network
      : ReturnFailureType.unknown;

  AppLogger.error(
    'Unhandled return error during "$operation" '
    '(runtimeType: ${error.runtimeType}, mapped: ${type.name}).',
    error,
    stackTrace,
  );

  return ReturnException(
    type: type,
    cause: error,
    stackTrace: stackTrace,
  );
}

ReturnFailureType _classifyReturnPostgrest(supabase.PostgrestException error) {
  final String code = (error.code ?? '').toUpperCase();
  final String message = error.message.toLowerCase();
  final String full = error.toString().toLowerCase();

  // The database refuses a cash refund that cannot join a shift of today.
  if (message.contains('shift_previous_day_open') || full.contains('shift_previous_day_open')) {
    return ReturnFailureType.shiftPreviousDayOpen;
  }
  if (message.contains('shift_required') || full.contains('shift_required')) {
    return ReturnFailureType.shiftRequired;
  }

  if (code == '23505') {
    return ReturnFailureType.invalidResponse;
  }

  if (code == '23503') {
    if (full.contains('sale_return_items_sale_item_company_fk') ||
        message.contains('original sale item not found')) {
      return ReturnFailureType.referenceNotFound;
    }
    if (full.contains('sale_returns_sale_company_fk')) {
      return ReturnFailureType.referenceNotFound;
    }
    if (full.contains('sale_returns_customer_company_fk')) {
      return ReturnFailureType.referenceNotFound;
    }
    return ReturnFailureType.referenceNotFound;
  }

  if (code == '23514') {
    if (message.contains('exceeds remaining returnable quantity')) {
      return ReturnFailureType.excessiveQuantity;
    }
    if (message.contains('refund exceeds the amount collected')) {
      return ReturnFailureType.refundExceedsCollected;
    }
    if (message.contains('standalone return requires a customer')) {
      return ReturnFailureType.standaloneReturnRequiresCustomer;
    }
    if (message.contains('without items')) {
      return ReturnFailureType.emptyReturn;
    }
    if (message.contains('credit_note refund requires a customer')) {
      return ReturnFailureType.creditNoteRequiresCustomer;
    }
    if (message.contains('non-confirmed sale')) {
      return ReturnFailureType.saleNotConfirmed;
    }
    if (message.contains('cannot modify items of a')) {
      return ReturnFailureType.invalidStatusTransition;
    }
    if (message.contains('cannot modify a confirmed return')) {
      return ReturnFailureType.immutableConfirmedReturn;
    }
    if (message.contains('cannot modify a cancelled return')) {
      return ReturnFailureType.invalidStatusTransition;
    }
    if (message.contains('cannot delete a')) {
      return ReturnFailureType.invalidStatusTransition;
    }
    return ReturnFailureType.invalidStatusTransition;
  }

  if (code == 'PGRST116') {
    return ReturnFailureType.notFound;
  }

  if (code.startsWith('42501') || code.startsWith('28')) {
    return ReturnFailureType.unauthorized;
  }

  if (code.startsWith('42')) {
    return ReturnFailureType.invalidResponse;
  }

  if (message.contains('permission denied') ||
      message.contains('row level security') ||
      message.contains('jwt')) {
    return ReturnFailureType.unauthorized;
  }

  if (message.contains('exceeds remaining returnable quantity')) {
    return ReturnFailureType.excessiveQuantity;
  }
  if (message.contains('refund exceeds the amount collected')) {
    return ReturnFailureType.refundExceedsCollected;
  }
  if (message.contains('standalone return requires a customer')) {
    return ReturnFailureType.standaloneReturnRequiresCustomer;
  }
  if (message.contains('without items')) {
    return ReturnFailureType.emptyReturn;
  }
  if (message.contains('credit_note refund requires a customer')) {
    return ReturnFailureType.creditNoteRequiresCustomer;
  }
  if (message.contains('non-confirmed sale')) {
    return ReturnFailureType.saleNotConfirmed;
  }

  if (messageLooksLikeNetwork(message)) {
    return ReturnFailureType.network;
  }

  return ReturnFailureType.unknown;
}
