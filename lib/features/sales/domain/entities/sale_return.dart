// lib/features/sales/domain/entities/sale_return.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import '../../../../core/money/money.dart';

// ============================================================================
// Return status constants
// ============================================================================

abstract final class ReturnStatus {
  static const String draft = 'draft';
  static const String confirmed = 'confirmed';
  static const String cancelled = 'cancelled';

  static const List<String> all = <String>[draft, confirmed, cancelled];
}

// ============================================================================
// Refund method constants
// ============================================================================

abstract final class RefundMethod {
  static const String cash = 'cash';
  static const String card = 'card';
  static const String creditNote = 'credit_note';
  static const String none = 'none';

  static const List<String> all = <String>[cash, card, creditNote, none];
}

// ============================================================================
// Sale return
// ============================================================================

@immutable
class SaleReturn extends Equatable {
  const SaleReturn({
    required this.id,
    required this.companyId,
    required this.branchId,
    this.saleId, // ✅ nullable — يدعم المرتجع المستقل
    required this.returnDate,
    required this.status,
    required this.subtotal,
    required this.discount,
    required this.taxAmount,
    required this.total,
    required this.refundMethod,
    required this.createdAt,
    required this.updatedAt,
    this.cashRefundAmount = 0,
    this.creditAmount = 0,
    this.customerId,
    this.returnNumber,
    this.notes,
    this.createdBy,
    this.confirmedAt,
    this.cancelledAt,
    this.cancelledBy,
  });

  final String id;
  final String companyId;
  final String branchId;
  final String? saleId; // ✅ nullable
  final String? customerId;
  final String? returnNumber;
  final DateTime returnDate;
  final String status;
  final double subtotal;
  final double discount;
  final double taxAmount;
  final double total;
  final String refundMethod;

  /// The part of [total] paid out in cash or by card when the return was
  /// confirmed. Capped at what was actually collected on the invoice, minus
  /// the cash and card refunds already confirmed on it.
  final double cashRefundAmount;

  /// The part of [total] credited to the customer's balance. Together with
  /// [cashRefundAmount] it makes up [total].
  final double creditAmount;

  final String? notes;
  final String? createdBy;
  final DateTime? confirmedAt;
  final DateTime? cancelledAt;

  /// The auth user who cancelled the return, stamped by the database from
  /// `auth.uid()`. Null when the return was cancelled from SQL.
  final String? cancelledBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  // ---------------------------------------------------------------------------
  // Convenience getters
  // ---------------------------------------------------------------------------

  bool get isDraft => status == ReturnStatus.draft;
  bool get isConfirmed => status == ReturnStatus.confirmed;
  bool get isCancelled => status == ReturnStatus.cancelled;
  bool get canEdit => isDraft;
  bool get canTransition => isDraft || isConfirmed;

  bool get hasSale => saleId != null; // ✅ جديد
  bool get hasCustomer => customerId != null;
  bool get hasReturnNumber =>
      returnNumber != null && returnNumber!.trim().isNotEmpty;
  bool get hasNotes => notes != null && notes!.trim().isNotEmpty;
  bool get wasConfirmed => confirmedAt != null;
  bool get wasCancelled => cancelledAt != null;

  bool get isCashRefund => refundMethod == RefundMethod.cash;
  bool get isCardRefund => refundMethod == RefundMethod.card;
  bool get isCreditNote => refundMethod == RefundMethod.creditNote;
  bool get isNoRefund => refundMethod == RefundMethod.none;

  /// True when the return moves the customer's balance: a credit note always
  /// does, and a cash or card return does for the part it could not pay out.
  bool get affectsCustomerBalance =>
      customerId != null && (creditAmount > 0 || isCreditNote);

  /// True when the return both pays something out and leaves a credit on the
  /// customer's account.
  bool get isSplitRefund => cashRefundAmount > 0 && creditAmount > 0;

  @override
  List<Object?> get props => <Object?>[
        id,
        companyId,
        branchId,
        saleId,
        customerId,
        returnNumber,
        returnDate,
        status,
        subtotal,
        discount,
        taxAmount,
        total,
        refundMethod,
        cashRefundAmount,
        creditAmount,
        notes,
        createdBy,
        confirmedAt,
        cancelledAt,
        cancelledBy,
        createdAt,
        updatedAt,
      ];

  @override
  String toString() =>
      'SaleReturn(id: $id, saleId: $saleId, status: $status, '
      'total: $total, refundMethod: $refundMethod)';
}

// ============================================================================
// Sale return item
// ============================================================================

@immutable
class SaleReturnItem extends Equatable {
  const SaleReturnItem({
    required this.id,
    required this.companyId,
    required this.returnId,
    this.saleItemId, // ✅ nullable
    required this.productId,
    required this.unitId,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    required this.createdAt,
    required this.updatedAt,
    this.notes,
  });

  final String id;
  final String companyId;
  final String returnId;
  final String? saleItemId; // ✅ nullable
  final String productId;
  final String unitId;
  final double quantity;
  final double unitPrice;
  final double lineTotal;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get hasNotes => notes != null && notes!.trim().isNotEmpty;
  double get value => lineTotal;

  @override
  List<Object?> get props => <Object?>[
        id,
        companyId,
        returnId,
        saleItemId,
        productId,
        unitId,
        quantity,
        unitPrice,
        lineTotal,
        notes,
        createdAt,
        updatedAt,
      ];

  @override
  String toString() =>
      'SaleReturnItem(id: $id, returnId: $returnId, '
      'saleItemId: $saleItemId, quantity: $quantity)';
}

// ============================================================================
// Sale return item draft — ✅ التعديل الجوهري هنا
// ============================================================================

@immutable
class SaleReturnItemDraft extends Equatable {
  const SaleReturnItemDraft({
    this.saleItemId, // ✅ بدون required — nullable
    required this.productId,
    required this.unitId,
    required this.quantity,
    required this.unitPrice,
    this.notes,
  });

  /// `null` للمرتجعات المستقلة (بدون فاتورة أصلية).
  final String? saleItemId; // ✅ String? — يقبل null
  final String productId;
  final String unitId;
  final double quantity;
  final double unitPrice;
  final String? notes;

  double get lineTotal =>
      Money.fromDouble(unitPrice).times(quantity).toDouble();

  @override
  List<Object?> get props => <Object?>[
        saleItemId,
        productId,
        unitId,
        quantity,
        unitPrice,
        notes,
      ];

  @override
  String toString() =>
      'SaleReturnItemDraft(saleItemId: $saleItemId, '
      'quantity: $quantity, unitPrice: $unitPrice)';
}
