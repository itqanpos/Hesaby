// lib/features/purchases/domain/repositories/purchase_repository.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../entities/purchase.dart';
import '../entities/purchase_item.dart';
import '../entities/purchase_return.dart';
import '../entities/purchase_return_receipt.dart';

@immutable
class PurchaseItemDraft extends Equatable {
  const PurchaseItemDraft({
    required this.productId,
    required this.unitId,
    required this.quantity,
    required this.unitCost,
    this.notes,
  });

  final String productId;
  final String unitId;
  final double quantity;
  final double unitCost;
  final String? notes;

  @override
  List<Object?> get props =>
      <Object?>[productId, unitId, quantity, unitCost, notes];

  @override
  String toString() =>
      'PurchaseItemDraft(productId: $productId, unitId: $unitId, '
      'quantity: $quantity, unitCost: $unitCost)';
}

enum PurchaseFailureType {
  network,
  unauthorized,
  notFound,
  /// The update ran but matched no row, so the purchase is unchanged.
  ///
  /// Distinct from [notFound]: the row exists (it was just read), but the
  /// statement that was supposed to move it did nothing. Saying "not found"
  /// sends the user looking for a deleted invoice instead of retrying.
  updateNotApplied,
  invalidStatusTransition,
  emptyPurchase,
  invoiceNumberConflict,
  supplierNotFound,
  branchNotFound,
  productNotFound,
  unitNotFound,
  insufficientStock,
  /// The cash movement behind a paid purchase was refused because the person
  /// has no open shift at all. Nothing was saved.
  shiftRequired,
  /// The person **has** an open shift, but it belongs to an earlier day. The
  /// database refuses a cash movement that cannot join a shift of today, so
  /// the drawer would be closed on the wrong day. Nothing was saved.
  shiftPreviousDayOpen,
  /// The paid amount of a confirmed purchase was changed. The database keeps
  /// it frozen after confirmation, because the cash movement already happened.
  paidAmountLocked,
  /// Confirmation was refused because the paid amount does not match the
  /// supplier payments recorded on the invoice.
  paidAmountMismatch,
  /// الكمية المطلوب ترجيعها أكبر من المشتراة في بند الفاتورة بعد خصم
  /// المرتجعات السابقة.
  returnExceedsPurchased,
  /// مرتجع بدون بنود.
  returnWithoutItems,
  /// طريقة استرداد غير معروفة.
  invalidRefundMethod,
  /// الفرع مالوش مخزن رئيسي، فمش معروف فين ترجع الكميات.
  noMainWarehouse,
  /// مفيش حساب كاش/بطاقة افتراضي للشركة، فمش ممكن تسجيل الاسترداد.
  noCashAccount,
  /// بند الفاتورة اللي بيتحاول نرجّعه مش موجود في الشركة.
  purchaseItemNotFound,
  invalidResponse,
  unknown,
}

@immutable
class PurchaseException extends Equatable implements Exception {
  const PurchaseException({
    required this.type,
    this.cause,
    this.stackTrace,
  });

  final PurchaseFailureType type;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  List<Object?> get props => <Object?>[type];

  @override
  String toString() => 'PurchaseException(type: ${type.name})';
}

abstract interface class PurchaseRepository {
  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  Future<List<Purchase>> listPurchases(
    String companyId, {
    String? branchId,
    String? status,
    int? limit,
  });

  Future<Purchase> getPurchase(String purchaseId);

  Future<List<PurchaseItem>> listPurchaseItems(String purchaseId);

  /// مرتجعات الشراء المسجّلة على فاتورة (أو كل مرتجعات الشركة لو مفيش رقم).
  Future<List<PurchaseReturn>> listPurchaseReturns({
    required String companyId,
    String? purchaseId,
  });

  /// بنود مرتجع واحد، جاهزة لبناء مستند الطباعة.
  Future<List<PurchaseReturnItemRow>> listPurchaseReturnItems(
    String returnId,
  );

  /// الكمية المرتجعة فعليًا لكل بند فاتورة، مفتاحها `purchase_item_id`.
  Future<Map<String, double>> returnedQuantities(String purchaseId);

  /// المدفوع لكل فاتورة في الشركة، مفتاحه `purchase_id`.
  ///
  /// نفس تعريف شاشة الموردين بالظبط (`paid_amount` + الدفعات المسجلة)،
  /// عشان الشاشتين ما يختلفوش على نفس البيانات.
  Future<Map<String, double>> paidTotalsByPurchase(String companyId);

  /// مرتجعات الشراء المؤكدة لكل فاتورة، مفتاحه `purchase_id`.
  Future<Map<String, double>> confirmedReturnsByPurchase(String companyId);

  /// يسجّل مرتجع شراء كامل عبر `create_purchase_return` ويرجّع الهيدر.
  ///
  /// الدالة في قاعدة البيانات بتعمل الهيدر والبنود وحركة المخزون السالبة،
  /// وحركة كاش `in` لو الاسترداد نقدي أو بطاقة.
  Future<PurchaseReturn> createPurchaseReturn({
    required String companyId,
    required String branchId,
    required String supplierId,
    required String purchaseId,
    required DateTime returnDate,
    required List<PurchaseReturnDraft> items,
    required String refundMethod,
    String? notes,
  });

  // ---------------------------------------------------------------------------
  // Writes
  // ---------------------------------------------------------------------------

  // ⬇️ إضافة paidAmount و paymentMethod
  Future<Purchase> createPurchase({
    required String companyId,
    required String branchId,
    required String supplierId,
    required DateTime purchaseDate,
    List<PurchaseItemDraft> items,
    String? invoiceNumber,
    double discount,
    double taxAmount,
    double paidAmount,
    String paymentMethod,
    String? notes,
    String? warehouseId,
    /// 'draft' لـ«حفظ كمسودة» و'confirmed' لـ«حفظ وتأكيد».
    String status,
  });

  // ⬇️ إضافة paidAmount و paymentMethod
  Future<Purchase> updateDraft({
    required String purchaseId,
    required String companyId,
    required String branchId,
    required String supplierId,
    required DateTime purchaseDate,
    required List<PurchaseItemDraft> items,
    String? invoiceNumber,
    double discount,
    double taxAmount,
    double paidAmount,
    String paymentMethod,
    String? notes,
  });

  Future<Purchase> confirmPurchase(String purchaseId);

  Future<Purchase> cancelPurchase(String purchaseId);

  /// حذف مسودة نهائيًا (المؤكدة تتلغي مش بتتحذف).
  Future<void> deleteDraft(String purchaseId);
}
