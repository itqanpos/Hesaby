// lib/features/sales/domain/entities/return_receipt.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// A single line in a printed return receipt.
@immutable
class ReturnReceiptLine extends Equatable {
  const ReturnReceiptLine({
    required this.productName,
    required this.unitName,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  final String productName;
  final String unitName;
  final double quantity;
  final double unitPrice;
  final double lineTotal;

  @override
  List<Object?> get props =>
      [productName, unitName, quantity, unitPrice, lineTotal];
}

/// Immutable snapshot of a return, prepared for printing.
///
/// Deliberately separate from `SaleReturn` (domain) and from `Receipt`
/// (POS) so that the printer layer does not depend on either: it only sees
/// the fields that actually appear on the printed document.
@immutable
class ReturnReceipt extends Equatable {
  const ReturnReceipt({
    required this.returnId,
    required this.returnNumber,
    required this.dateTime,
    required this.companyName,
    required this.branchName,
    required this.lines,
    required this.total,
    required this.refundMethodLabel,
    this.netAmount = 0,
    this.taxAmount = 0,
    this.cashRefundAmount = 0,
    this.creditAmount = 0,
    this.saleInvoiceNumber,
    this.customerName,
    this.notes,
    this.cashierName,
    this.footer,
  });

  final String returnId;
  final String? returnNumber;
  final DateTime dateTime;
  final String companyName;
  final String branchName;
  final List<ReturnReceiptLine> lines;
  final double total;

  /// The returned goods' value after the invoice discount, before VAT.
  final double netAmount;

  /// The returned goods' share of the invoice VAT. Non-zero makes the printed
  /// document a tax credit note: it states the VAT being reversed.
  final double taxAmount;

  /// The part paid out in cash or by card when the return was confirmed.
  final double cashRefundAmount;

  /// The part credited to the customer's balance.
  final double creditAmount;

  bool get hasTax => taxAmount > 0;

  bool get isSplitRefund => cashRefundAmount > 0 && creditAmount > 0;

  /// Localized label (e.g. "رصيد", "نقدي"). The printer treats this as a
  /// plain string.
  final String refundMethodLabel;

  final String? saleInvoiceNumber;
  final String? customerName;
  final String? notes;
  final String? cashierName;

  /// Optional footer text printed at the bottom of the return receipt.
  ///
  /// When `null` or empty, the PDF builder falls back to a built-in
  /// default (`'شكرًا لتعاملكم معنا'`). The value is normally sourced from
  /// `company_settings.receipt_footer`, mirroring the behaviour of the POS
  /// receipt.
  final String? footer;

  int get lineCount => lines.length;
  bool get hasCustomer =>
      customerName != null && customerName!.trim().isNotEmpty;
  bool get hasSaleInvoice =>
      saleInvoiceNumber != null && saleInvoiceNumber!.trim().isNotEmpty;
  bool get hasNotes => notes != null && notes!.trim().isNotEmpty;
  bool get hasCashier =>
      cashierName != null && cashierName!.trim().isNotEmpty;

  /// Whether the receipt carries a custom footer.
  bool get hasFooter => footer != null && footer!.trim().isNotEmpty;

  @override
  List<Object?> get props => <Object?>[
        returnId,
        returnNumber,
        dateTime,
        companyName,
        branchName,
        lines,
        total,
        refundMethodLabel,
        netAmount,
        taxAmount,
        cashRefundAmount,
        creditAmount,
        saleInvoiceNumber,
        customerName,
        notes,
        cashierName,
        footer,
      ];
}
