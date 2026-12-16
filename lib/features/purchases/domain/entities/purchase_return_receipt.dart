// lib/features/purchases/domain/entities/purchase_return_receipt.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import 'purchase_return.dart';

/// بند مرتجع كما هو مخزّن في `purchase_return_items`.
///
/// `unitId` بيتحوّل لاسم الوحدة في طبقة العرض، لأن المستودع مش بيعرف الوحدات.
@immutable
class PurchaseReturnItemRow extends Equatable {
  const PurchaseReturnItemRow({
    required this.productName,
    required this.unitId,
    required this.quantity,
    required this.unitCost,
    required this.lineTotal,
  });

  /// الاسم اللي القاعدة كتبته وقت التسجيل (`fill_item_product_name`).
  final String productName;
  final String unitId;
  final double quantity;
  final double unitCost;
  final double lineTotal;

  @override
  List<Object?> get props =>
      <Object?>[productName, unitId, quantity, unitCost, lineTotal];
}

/// سطر في مستند مرتجع الشراء.
@immutable
class PurchaseReturnReceiptLine extends Equatable {
  const PurchaseReturnReceiptLine({
    required this.productName,
    required this.unitName,
    required this.quantity,
    required this.unitCost,
    required this.lineTotal,
  });

  final String productName;
  final String unitName;
  final double quantity;
  final double unitCost;
  final double lineTotal;

  @override
  List<Object?> get props =>
      <Object?>[productName, unitName, quantity, unitCost, lineTotal];
}

/// سناب شوت مرتجع شراء جاهز للطباعة.
///
/// مستقل زي `PurchaseReceipt`: طبقة الطباعة بتشوف الحقول اللي بتظهر على
/// الورق بس.
@immutable
class PurchaseReturnReceipt extends Equatable {
  const PurchaseReturnReceipt({
    required this.returnId,
    required this.returnNumber,
    required this.returnDate,
    required this.companyName,
    required this.branchName,
    required this.supplierName,
    required this.refundMethod,
    required this.lines,
    required this.total,
    required this.status,
    this.purchaseInvoiceNumber,
    this.notes,
    this.footer,
  });

  final String returnId;
  final String returnNumber;
  final DateTime returnDate;
  final String companyName;
  final String branchName;
  final String supplierName;

  /// واحد من [PurchaseRefundMethod].
  final String refundMethod;

  /// الفاتورة الأصلية اللي المرتجع مسجّل عليها، لو موجودة.
  final String? purchaseInvoiceNumber;

  final List<PurchaseReturnReceiptLine> lines;
  final double total;

  /// `confirmed` أو `cancelled`.
  final String status;

  final String? notes;
  final String? footer;

  // ---------------------------------------------------------------------------
  // Convenience
  // ---------------------------------------------------------------------------

  String get refundLabel => PurchaseRefundMethod.label(refundMethod);

  bool get isConfirmed => status == 'confirmed';

  int get lineCount => lines.length;

  bool get hasNotes => notes != null && notes!.trim().isNotEmpty;

  bool get hasOriginalInvoice =>
      purchaseInvoiceNumber != null &&
      purchaseInvoiceNumber!.trim().isNotEmpty;

  /// المبلغ اللي بيتخصم من مستحق المورد.
  ///
  /// التلات طرق (credit / cash / card) بتنقّص رصيد المورد: النقدي والبطاقة
  /// بيدخلوا الخزنة بس المورد برضه بيتخصم منه.
  double get supplierBalanceImpact => total;

  @override
  List<Object?> get props => <Object?>[
        returnId,
        returnNumber,
        returnDate,
        companyName,
        branchName,
        supplierName,
        refundMethod,
        purchaseInvoiceNumber,
        lines,
        total,
        status,
        notes,
        footer,
      ];
}
