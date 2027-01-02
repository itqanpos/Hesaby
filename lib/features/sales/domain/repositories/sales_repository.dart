// lib/features/sales/domain/repositories/sales_repository.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../entities/customer_adjustment.dart';
import '../entities/customer_payment.dart';
import '../entities/customer_statement.dart';
import '../entities/sale_entities.dart';
import '../entities/sale_payment.dart';
import '../entities/sale_return.dart';

// ============================================================================
// Customer repository
// ============================================================================

enum CustomerFailureType {
  network,

  /// The database answered, but could not finish the work in time: a statement
  /// timeout, a connection-pool timeout, or a 502/503/504 from a proxy in front
  /// of it. It says nothing about the shop's internet, and it is worth retrying.
  serverBusy,
  unauthorized,
  notFound,
  nameConflict,
  codeConflict,
  phoneConflict,
  inUse,
  invalidAmount,
  insufficientBalance,
  invalidResponse,
  shiftRequired,
  unknown,
}

@immutable
class CustomerException extends Equatable implements Exception {
  const CustomerException({
    required this.type,
    this.cause,
    this.stackTrace,
  });

  final CustomerFailureType type;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  List<Object?> get props => <Object?>[type];

  @override
  String toString() => 'CustomerException(type: ${type.name})';
}

abstract interface class CustomerRepository {
  Future<List<Customer>> listCustomers(
    String companyId, {
    bool includeInactive = false,
  });

  Future<Customer> getCustomer(String customerId);

  Future<Customer> createCustomer({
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
  });

  Future<Customer> updateCustomer({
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
  });

  Future<void> deleteCustomer(String customerId);

  Future<List<CustomerPayment>> listPayments(
    String customerId, {
    int? limit,
  });

  Future<CustomerPayment> recordPayment({
    required String companyId,
    required String customerId,
    required double amount,
    required String method,
    String? reference,
    String? notes,
    String? shiftId,

    /// مفتاح البيعة اللي الدفعة دي اتولدت منها. الميجريشن بتربط دفعة سداد
    /// الرصيد القديم بالفاتورة بيه (`customer_payments.client_uuid =
    /// sales.client_uuid`)، فمن غيره الـsnapshot بيفضل ناقصها.
    String? clientUuid,
  });

  Future<List<CustomerAdjustment>> listAdjustments(
    String customerId, {
    DateTime? fromDate,
    DateTime? toDate,
  });

  Future<CustomerAdjustment> addAdjustment({
    required String companyId,
    required String customerId,
    required double amount,
    required String reason,
    String? notes,
  });

  Future<CustomerStatement> buildStatement({
    required String customerId,
    DateTime? fromDate,
    DateTime? toDate,
  });

  /// The customer's balance immediately before [before], summed from the
  /// ledger entries themselves (confirmed sales, returns, payments and
  /// adjustments). Never read from the stored customers.balance column, so it
  /// stays correct while that column is being repaired.
  Future<double> customerBalanceBefore({
    required String customerId,
    required DateTime before,
  });
}

// ============================================================================
// Sales repository
// ============================================================================

enum SalesFailureType {
  network,
  unauthorized,
  notFound,
  invalidStatusTransition,
  emptySale,
  invoiceNumberConflict,
  customerNotFound,
  branchNotFound,
  productNotFound,
  unitNotFound,
  insufficientStock,
  invalidPayment,

  /// الفاتورة معاها مبلغ مدفوع بس مفيهاش أرجل دفع، والقاعدة بترفض تأكيدها.
  paymentLegsMissing,
  shiftRequired,
  shiftPreviousDayOpen,
  refreshFailed,
  invalidResponse,

  /// The database is behind the app: a sale RPC the app needs is not there.
  /// This is the deploy window, not something the user can fix by retrying.
  serverOutOfDate,

  /// التطبيق مش جاهز أوفلاين: مفيش سياق شركة/فرع على الجهاز.
  ///
  /// الحالة دي معناها إن التطبيق عمره ما اشتغل والنت شغال بعد التحديث،
  /// فمفيش نسخة محفوظة يسجّل عليها. الحل عند المستخدم: فتحة واحدة أونلاين.
  offlineNotReady,

  /// الفاتورة ما اتسجلتش على الجهاز: التخزين رفض الحفظ (مساحة ممتلئة).
  ///
  /// الحالة دي مالهاش دعوة بالشبكة: البيعة **مش** في الطابور، فمفيش حاجة
  /// هتترفع بعدين. الشاشة لازم تقول كده بصراحة بدل «تعذّر إتمام البيع».
  storageFull,
  unknown,
}

@immutable
class SaleException extends Equatable implements Exception {
  const SaleException({
    required this.type,
    this.cause,
    this.stackTrace,
  });

  final SalesFailureType type;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  List<Object?> get props => <Object?>[type];

  @override
  String toString() => 'SaleException(type: ${type.name})';
}

abstract interface class SalesRepository {
  Future<List<Sale>> listSales(
    String companyId, {
    String? branchId,
    String? status,
    int? limit,
  });

  /// One page of the invoices list, newest first.
  ///
  /// [offset] is the number of invoices already loaded. Pagination is by
  /// window rather than by `limit` because PostgREST caps a single response:
  /// with a growing `limit` everything past the cap is unreachable.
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
  });

  Future<Sale> getSale(String saleId);

  Future<List<SaleItem>> listSaleItems(String saleId);

  Future<List<SalePayment>> listSalePayments(String saleId);

  /// المدفوع لكل فاتورة في الشركة، مفتاحه `sale_id`.
  ///
  /// تعريف واحد (`paid_amount` + `sale_payments`) بتستخدمه شاشة الفواتير
  /// وشاشة تفاصيل الفاتورة، عشان ما يطلعوش رقمين مختلفين.
  Future<Map<String, double>> paidTotalsBySale(String companyId);

  /// مرتجعات البيع المؤكدة لكل فاتورة، مفتاحه `sale_id`.
  Future<Map<String, double>> confirmedReturnsBySale(String companyId);

  Future<Sale> createSale({
    required String companyId,
    required String branchId,
    String? customerId,
    required DateTime saleDate,
    List<SaleItemDraft> items,
    String? invoiceNumber,
    double discount,
    double taxAmount,
    double paidAmount,
    String? notes,
    List<SalePayment> payments = const <SalePayment>[],
    /// مفتاح تكرار للسلة الواحدة: إعادة الإرسال بنفس المفتاح بترجّع نفس
    /// الفاتورة بدل ما تعمل نسخة تانية.
    String? clientUuid,
  });

  /// الفاتورة اللي اتسجلت بالمفتاح ده، أو null لو مفيش.
  Future<String?> findIdByClientUuid({
    required String companyId,
    required String clientUuid,
  });

  Future<Sale> updateDraft({
    required String saleId,
    required String companyId,
    required String branchId,
    String? customerId,
    required DateTime saleDate,
    required List<SaleItemDraft> items,
    String? invoiceNumber,
    double discount,
    double taxAmount,
    double paidAmount,
    String? notes,
    List<SalePayment> payments = const <SalePayment>[],
  });

  Future<Sale> confirmSale(String saleId);

  Future<Sale> cancelSale(String saleId);

  /// أول مسودة بنفس رقم الفاتورة (لمنع التكرار)، أو null.
  Future<Sale?> findDraftByInvoiceNumber({
    required String companyId,
    required String invoiceNumber,
  });

  /// حذف مسودة فاتورة نهائيًا (المؤكدة بتتلغي مش بتتحذف).
  ///
  /// المسودة مالهاش حركة مخزون ولا حركة نقدية — دي بتتعمل وقت التأكيد —
  /// فالحذف مش بيمس أي رصيد.
  Future<void> deleteDraft(String saleId);
}

// ============================================================================
// Returns repository
// ============================================================================

enum ReturnFailureType {
  network,
  unauthorized,
  notFound,
  saleNotConfirmed,
  emptyReturn,
  excessiveQuantity,
  refundExceedsCollected,
  standaloneReturnRequiresCustomer,
  creditNoteRequiresCustomer,
  invalidStatusTransition,
  immutableConfirmedReturn,
  referenceNotFound,
  shiftRequired,
  shiftPreviousDayOpen,
  invalidResponse,
  unknown,
}

@immutable
class ReturnException extends Equatable implements Exception {
  const ReturnException({
    required this.type,
    this.cause,
    this.stackTrace,
  });

  final ReturnFailureType type;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  List<Object?> get props => <Object?>[type];

  @override
  String toString() => 'ReturnException(type: ${type.name})';
}

abstract interface class ReturnsRepository {
  Future<List<SaleReturn>> listReturns(
    String companyId, {
    String? branchId,
    String? saleId,
    String? status,
    int? limit,
  });

  Future<SaleReturn> getReturn(String returnId);

  Future<List<SaleReturnItem>> listReturnItems(String returnId);

  Future<List<SaleReturn>> listReturnsForSale(String saleId);

  // ✅ saleId اختياري (String?) لدعم المرتجع المستقل
  Future<SaleReturn> createReturn({
    required String companyId,
    required String branchId,
    String? saleId, // ← هنا التغيير الأساسي
    String? customerId,
    required DateTime returnDate,
    required List<SaleReturnItemDraft> items,
    String refundMethod,
    String? notes,
  });

  // ✅ saleId اختياري (String?) لدعم المرتجع المستقل
  Future<SaleReturn> updateDraft({
    required String returnId,
    required String companyId,
    required String branchId,
    String? saleId, // ← هنا التغيير الأساسي
    String? customerId,
    required DateTime returnDate,
    required List<SaleReturnItemDraft> items,
    String refundMethod,
    String? notes,
  });

  Future<SaleReturn> confirmReturn(String returnId);

  Future<SaleReturn> cancelReturn(String returnId);

  /// حذف مسودة مرتجع نهائيًا (المؤكد بيتلغي مش بيتحذف).
  Future<void> deleteDraftReturn(String returnId);

  /// How much of each product can still be returned: sold on confirmed
  /// invoices minus what already came back on confirmed returns.
  ///
  /// A product that never sold on a confirmed invoice is absent from the map.
  /// The caller treats "absent" as "no ceiling".
  Future<Map<String, double>> returnableQuantities({
    required String companyId,
    required List<String> productIds,
  });
}
