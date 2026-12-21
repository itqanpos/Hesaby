// lib/features/sales/data/repositories/sales_repository_impl.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../../core/utils/logger.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/sale_payment.dart';
import '../../domain/repositories/sales_repository.dart';
import '../datasources/sales_remote_datasource.dart';
import '../models/sale_models.dart';
import '../models/sale_payment_model.dart';
import 'sales_failure_helpers.dart';

// ============================================================================
// SalesRepositoryImpl
// ============================================================================

/// Concrete implementation of [SalesRepository] backed by Supabase.
class SalesRepositoryImpl implements SalesRepository {
  const SalesRepositoryImpl(this._remoteDataSource);

  final SalesRemoteDataSource _remoteDataSource;

  @override
  Future<List<Sale>> listSales(
    String companyId, {
    String? branchId,
    String? status,
    int? limit,
  }) async {
    try {
      final List<SaleModel> models = await _remoteDataSource.listSales(
        companyId,
        branchId: branchId,
        status: status,
        limit: limit,
      );
      return models
          .map((SaleModel model) => model.toEntity())
          .toList(growable: false);
    } on FormatException catch (error, stackTrace) {
      throw _mapSaleInvalidResponse(error, stackTrace, operation: 'listSales');
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapSalePostgrest(error, stackTrace, operation: 'listSales');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapSaleAuth(error, stackTrace, operation: 'listSales');
    } on SaleException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapSaleUnknown(error, stackTrace, operation: 'listSales');
    }
  }

  @override
  Future<List<Sale>> listSalesPage({
    required String companyId,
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
    try {
      final List<SaleModel> models = await _remoteDataSource.listSalesPage(
        companyId,
        offset: offset,
        pageSize: pageSize,
        branchId: branchId,
        status: status,
        paymentStatus: paymentStatus,
        search: search,
        fromDate: fromDate,
        toDate: toDate,
        excludeDrafts: excludeDrafts,
      );
      return models
          .map((SaleModel model) => model.toEntity())
          .toList(growable: false);
    } on FormatException catch (error, stackTrace) {
      throw _mapSaleInvalidResponse(error, stackTrace,
          operation: 'listSalesPage');
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapSalePostgrest(error, stackTrace, operation: 'listSalesPage');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapSaleAuth(error, stackTrace, operation: 'listSalesPage');
    } on SaleException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapSaleUnknown(error, stackTrace, operation: 'listSalesPage');
    }
  }

  @override
  Future<Sale> getSale(String saleId) async {
    try {
      final SaleModel model = await _remoteDataSource.getSale(saleId);
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapSaleInvalidResponse(error, stackTrace, operation: 'getSale');
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapSalePostgrest(error, stackTrace, operation: 'getSale');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapSaleAuth(error, stackTrace, operation: 'getSale');
    } on SaleException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapSaleUnknown(error, stackTrace, operation: 'getSale');
    }
  }

  @override
  Future<List<SaleItem>> listSaleItems(String saleId) async {
    try {
      final List<SaleItemModel> models =
          await _remoteDataSource.listSaleItems(saleId);
      return models
          .map((SaleItemModel model) => model.toEntity())
          .toList(growable: false);
    } on FormatException catch (error, stackTrace) {
      throw _mapSaleInvalidResponse(
        error,
        stackTrace,
        operation: 'listSaleItems',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapSalePostgrest(error, stackTrace, operation: 'listSaleItems');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapSaleAuth(error, stackTrace, operation: 'listSaleItems');
    } on SaleException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapSaleUnknown(error, stackTrace, operation: 'listSaleItems');
    }
  }

  @override
  Future<List<SalePayment>> listSalePayments(String saleId) async {
    try {
      final List<SalePaymentModel> models =
          await _remoteDataSource.listSalePayments(saleId);
      return models
          .map((SalePaymentModel model) => model.toEntity())
          .toList(growable: false);
    } on FormatException catch (error, stackTrace) {
      throw _mapSaleInvalidResponse(
        error,
        stackTrace,
        operation: 'listSalePayments',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapSalePostgrest(error, stackTrace, operation: 'listSalePayments');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapSaleAuth(error, stackTrace, operation: 'listSalePayments');
    } on SaleException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapSaleUnknown(error, stackTrace, operation: 'listSalePayments');
    }
  }

  @override
  Future<Map<String, double>> paidTotalsBySale(String companyId) async {
    try {
      return await _remoteDataSource.loadPaidTotalsBySale(companyId);
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapSalePostgrest(error, stackTrace, operation: 'paidTotalsBySale');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapSaleAuth(error, stackTrace, operation: 'paidTotalsBySale');
    } on SaleException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapSaleUnknown(error, stackTrace, operation: 'paidTotalsBySale');
    }
  }

  @override
  Future<Map<String, double>> confirmedReturnsBySale(String companyId) async {
    try {
      return await _remoteDataSource.loadConfirmedReturnsBySale(companyId);
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapSalePostgrest(
        error,
        stackTrace,
        operation: 'confirmedReturnsBySale',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapSaleAuth(
        error,
        stackTrace,
        operation: 'confirmedReturnsBySale',
      );
    } on SaleException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapSaleUnknown(
        error,
        stackTrace,
        operation: 'confirmedReturnsBySale',
      );
    }
  }

  @override
  Future<Sale> createSale({
    required String companyId,
    required String branchId,
    String? customerId,
    required DateTime saleDate,
    List<SaleItemDraft> items = const <SaleItemDraft>[],
    String? invoiceNumber,
    double discount = 0,
    double taxAmount = 0,
    double paidAmount = 0,
    String? notes,
    List<SalePayment> payments = const <SalePayment>[],
    String? clientUuid,
  }) async {
    // المدفوع ما يعديش إجمالي الفاتورة، ومجموع الدفعات ما يعديش المدفوع:
    // أي زيادة على الاتنين دول فلوس مالهاش مكان، فبنرفضها هنا بدل ما تتبعت
    // للسيرفر وتضيع.
    final double itemsTotal = items.fold<double>(
      0,
      (double sum, SaleItemDraft item) => sum + (item.quantity * item.unitPrice),
    );
    final double expectedTotal = itemsTotal - discount + taxAmount;
    if (paidAmount > expectedTotal + 0.01) {
      throw const SaleException(type: SalesFailureType.invalidPayment);
    }
    final double paymentsTotal = payments.fold<double>(
      0,
      (double sum, SalePayment payment) => sum + payment.amount,
    );
    if (paymentsTotal > paidAmount + 0.01) {
      throw const SaleException(type: SalesFailureType.invalidPayment);
    }

    try {
      final SaleModel model = await _remoteDataSource.createSale(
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
        payments: payments,
        clientUuid: clientUuid,
      );
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapSaleInvalidResponse(
        error,
        stackTrace,
        operation: 'createSale',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapSalePostgrest(error, stackTrace, operation: 'createSale');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapSaleAuth(error, stackTrace, operation: 'createSale');
    } on SaleException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapSaleUnknown(error, stackTrace, operation: 'createSale');
    }
  }

  @override
  Future<String?> findIdByClientUuid({
    required String companyId,
    required String clientUuid,
  }) {
    return _remoteDataSource.findIdByClientUuid(
      companyId: companyId,
      clientUuid: clientUuid,
    );
  }

  @override
  Future<Sale> updateDraft({
    required String saleId,
    required String companyId,
    required String branchId,
    String? customerId,
    required DateTime saleDate,
    required List<SaleItemDraft> items,
    String? invoiceNumber,
    double discount = 0,
    double taxAmount = 0,
    double paidAmount = 0,
    String? notes,
    List<SalePayment> payments = const <SalePayment>[],
  }) async {
    try {
      final SaleModel model = await _remoteDataSource.updateDraft(
        saleId: saleId,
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
        payments: payments,
      );
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapSaleInvalidResponse(error, stackTrace, operation: 'updateDraft');
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapSalePostgrest(error, stackTrace, operation: 'updateDraft');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapSaleAuth(error, stackTrace, operation: 'updateDraft');
    } on SaleException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapSaleUnknown(error, stackTrace, operation: 'updateDraft');
    }
  }

  @override
  Future<Sale> confirmSale(String saleId) async {
    try {
      final SaleModel model = await _remoteDataSource.confirmSale(saleId);
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapSaleInvalidResponse(
        error,
        stackTrace,
        operation: 'confirmSale',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapSalePostgrest(error, stackTrace, operation: 'confirmSale');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapSaleAuth(error, stackTrace, operation: 'confirmSale');
    } on SaleException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapSaleUnknown(error, stackTrace, operation: 'confirmSale');
    }
  }

  @override
  Future<Sale?> findDraftByInvoiceNumber({
    required String companyId,
    required String invoiceNumber,
  }) async {
    try {
      final SaleModel? model = await _remoteDataSource.findDraftByInvoiceNumber(
        companyId: companyId,
        invoiceNumber: invoiceNumber,
      );
      return model?.toEntity();
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapSalePostgrest(
        error,
        stackTrace,
        operation: 'findDraftByInvoiceNumber',
      );
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapSaleAuth(
        error,
        stackTrace,
        operation: 'findDraftByInvoiceNumber',
      );
    } on Object catch (error, stackTrace) {
      throw _mapSaleUnknown(
        error,
        stackTrace,
        operation: 'findDraftByInvoiceNumber',
      );
    }
  }

  @override
  Future<void> deleteDraft(String saleId) async {
    try {
      final bool deleted = await _remoteDataSource.deleteDraftSale(saleId);
      if (!deleted) {
        throw const SaleException(
          type: SalesFailureType.unauthorized,
          cause: 'المسودة مش موجودة أو مش مسموح تحذفها.',
        );
      }
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapSalePostgrest(error, stackTrace, operation: 'deleteDraft');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapSaleAuth(error, stackTrace, operation: 'deleteDraft');
    } on SaleException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapSaleUnknown(error, stackTrace, operation: 'deleteDraft');
    }
  }

  @override
  Future<Sale> cancelSale(String saleId) async {
    try {
      final SaleModel model = await _remoteDataSource.cancelSale(saleId);
      return model.toEntity();
    } on FormatException catch (error, stackTrace) {
      throw _mapSaleInvalidResponse(
        error,
        stackTrace,
        operation: 'cancelSale',
      );
    } on supabase.PostgrestException catch (error, stackTrace) {
      throw _mapSalePostgrest(error, stackTrace, operation: 'cancelSale');
    } on supabase.AuthException catch (error, stackTrace) {
      throw _mapSaleAuth(error, stackTrace, operation: 'cancelSale');
    } on SaleException {
      rethrow;
    } on Object catch (error, stackTrace) {
      throw _mapSaleUnknown(error, stackTrace, operation: 'cancelSale');
    }
  }
}


// ============================================================================
// Sale error mapping
// ============================================================================

SaleException _mapSaleInvalidResponse(
  FormatException error,
  StackTrace stackTrace, {
  required String operation,
}) {
  AppLogger.error(
    'Sale invalid response during "$operation" (FormatException).',
    error,
    stackTrace,
  );
  return SaleException(
    type: SalesFailureType.invalidResponse,
    cause: error,
    stackTrace: stackTrace,
  );
}

SaleException _mapSalePostgrest(
  supabase.PostgrestException error,
  StackTrace stackTrace, {
  required String operation,
}) {
  final SalesFailureType type = classifySalePostgrest(error);

  AppLogger.warning(
    'Sale PostgREST error during "$operation" mapped to ${type.name} '
    '(code: ${error.code ?? 'n/a'}).',
  );

  return SaleException(
    type: type,
    cause: error,
    stackTrace: stackTrace,
  );
}

SaleException _mapSaleAuth(
  supabase.AuthException error,
  StackTrace stackTrace, {
  required String operation,
}) {
  AppLogger.warning(
    'Sale auth error during "$operation" mapped to unauthorized '
    '(code: ${error.code ?? 'n/a'}).',
  );
  return SaleException(
    type: SalesFailureType.unauthorized,
    cause: error,
    stackTrace: stackTrace,
  );
}

SaleException _mapSaleUnknown(
  Object error,
  StackTrace stackTrace, {
  required String operation,
}) {
  final SalesFailureType type = looksLikeNetworkFailure(error)
      ? SalesFailureType.network
      : SalesFailureType.unknown;

  AppLogger.error(
    'Unhandled sale error during "$operation" '
    '(runtimeType: ${error.runtimeType}, mapped: ${type.name}).',
    error,
    stackTrace,
  );

  return SaleException(
    type: type,
    cause: error,
    stackTrace: stackTrace,
  );
}

SalesFailureType classifySalePostgrest(
  supabase.PostgrestException error,
) {
  final String code = (error.code ?? '').toUpperCase();
  final String message = error.message.toLowerCase();
  final String full = error.toString().toLowerCase();

  // The database refuses a cash movement that cannot join a shift of today.
  if (message.contains('shift_previous_day_open') || full.contains('shift_previous_day_open')) {
    return SalesFailureType.shiftPreviousDayOpen;
  }
  if (message.contains('shift_required') || full.contains('shift_required')) {
    return SalesFailureType.shiftRequired;
  }

  // الفاتورة عليها مبلغ مدفوع ومفيهاش sale_payments: القاعدة بترفض تأكيدها
  // بدل ما تتسجل كاش بالكامل.
  if (message.contains('sale_payment_legs_missing') ||
      full.contains('sale_payment_legs_missing')) {
    return SalesFailureType.paymentLegsMissing;
  }

  if (code == '23505') {
    if (full.contains('uniq_sales_company_invoice_number') ||
        message.contains('invoice_number')) {
      return SalesFailureType.invoiceNumberConflict;
    }
    return SalesFailureType.invalidResponse;
  }

  if (code == '23503') {
    if (full.contains('sales_customer_company_fk')) {
      return SalesFailureType.customerNotFound;
    }
    if (full.contains('sales_branch_company_fk')) {
      return SalesFailureType.branchNotFound;
    }
    if (full.contains('sale_items_product_company_fk')) {
      return SalesFailureType.productNotFound;
    }
    if (full.contains('sale_items_unit_company_fk')) {
      return SalesFailureType.unitNotFound;
    }
    if (full.contains('sale_items_sale_company_fk')) {
      return SalesFailureType.notFound;
    }
    return SalesFailureType.notFound;
  }

  // عهدة المندوب: القاعدة بترفض الحركة لما مخزن العهدة مالوش رصيد كفاية.
  // النص "insufficient custody stock" مش فيه "insufficient stock" ورا بعض،
  // فكان بيقع على التصنيف العام بدل رسالة «الكمية مش كافية».
  if (message.contains('insufficient custody stock') ||
      full.contains('insufficient custody stock')) {
    return SalesFailureType.insufficientStock;
  }

  if (code == '23514') {
    if (message.contains('insufficient stock') ||
        full.contains('insufficient stock')) {
      return SalesFailureType.insufficientStock;
    }
    if (message.contains('without items') ||
        full.contains('cannot confirm sale')) {
      return SalesFailureType.emptySale;
    }
    if (full.contains('sales_paid_amount_not_exceeding_total') ||
        message.contains('paid_amount')) {
      return SalesFailureType.invalidPayment;
    }
    if (message.contains('invalid sale status transition') ||
        message.contains('cannot modify a') ||
        message.contains('must be created with status = draft') ||
        message.contains('cannot modify items of a')) {
      return SalesFailureType.invalidStatusTransition;
    }
    return SalesFailureType.invalidStatusTransition;
  }

  if (code == 'PGRST116') {
    return SalesFailureType.notFound;
  }

  if (code.startsWith('42501') || code.startsWith('28')) {
    return SalesFailureType.unauthorized;
  }

  if (code.startsWith('42')) {
    return SalesFailureType.invalidResponse;
  }

  if (message.contains('permission denied') ||
      message.contains('row level security') ||
      message.contains('jwt')) {
    return SalesFailureType.unauthorized;
  }

  if (message.contains('insufficient stock')) {
    return SalesFailureType.insufficientStock;
  }
  if (message.contains('without items')) {
    return SalesFailureType.emptySale;
  }
  if (message.contains('invalid sale status transition') ||
      message.contains('cannot modify a') ||
      message.contains('cannot modify items of a')) {
    return SalesFailureType.invalidStatusTransition;
  }

  if (full.contains('uniq_sales_company_invoice_number')) {
    return SalesFailureType.invoiceNumberConflict;
  }
  if (full.contains('sales_paid_amount_not_exceeding_total')) {
    return SalesFailureType.invalidPayment;
  }
  if (full.contains('sales_customer_company_fk')) {
    return SalesFailureType.customerNotFound;
  }
  if (full.contains('sales_branch_company_fk')) {
    return SalesFailureType.branchNotFound;
  }
  if (full.contains('sale_items_product_company_fk')) {
    return SalesFailureType.productNotFound;
  }
  if (full.contains('sale_items_unit_company_fk')) {
    return SalesFailureType.unitNotFound;
  }

  if (message.contains('duplicate key') ||
      message.contains('unique constraint')) {
    return SalesFailureType.invoiceNumberConflict;
  }

  if (message.contains('foreign key') ||
      message.contains('violates foreign key')) {
    return SalesFailureType.notFound;
  }

  if (messageLooksLikeNetwork(message)) {
    return SalesFailureType.network;
  }

  return SalesFailureType.unknown;
}
