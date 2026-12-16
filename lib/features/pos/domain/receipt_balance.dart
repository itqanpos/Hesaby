// lib/features/pos/domain/receipt_balance.dart

import '../../sales/domain/entities/sale_entities.dart';

/// The two balance lines a receipt prints, and where they came from.
///
/// [fromSnapshot] is true when the figures are the ones the database froze on
/// the invoice (`sales.previous_balance` / `sales.new_balance`). The details
/// screen and a reprint read those same columns, so a receipt built this way
/// cannot disagree with them.
class ReceiptBalance {
  const ReceiptBalance({
    required this.previousBalance,
    required this.newBalance,
    required this.fromSnapshot,
  });

  /// The customer's balance before this invoice, or null for a cash customer.
  final double? previousBalance;

  /// The customer's balance after this invoice, or null for a cash customer.
  final double? newBalance;

  /// Whether the invoice's own snapshot supplied the figures.
  final bool fromSnapshot;
}

/// Picks the balance figures the receipt prints at the moment of the sale.
///
/// Why this exists: the sheet used to compute the balance from the cart's copy
/// of the customer balance (`customerBalance + total - paid`), while the
/// details screen and a reprint print the snapshot the database froze on the
/// invoice. The two drifted apart whenever the cart's copy was older than the
/// customer row — the customer got one balance on the receipt and a different
/// one on the same invoice's screen and reprint.
///
/// Rules:
/// * A cash customer has no balance, so both figures are null.
/// * When the confirmed invoice carries a snapshot, that snapshot wins: it is
///   the same fact every other surface reads.
/// * [balancePaidInThisSale] is money the cashier took toward the *old*
///   balance in this same transaction. The invoice snapshot is taken when the
///   invoice is confirmed, before that payment is recorded, so it is taken off
///   here instead of being lost.
/// * With no snapshot (an offline sale, which has no server row yet) the cart
///   arithmetic is the only thing available.
/// المبلغ اللي بيتكتب في «المدفوع» على الإيصال.
///
/// اللي اتحصّل فعلًا، مش اللي اتلقّاه الكاشير في إيده: الباقي اللي بيرجع
/// للعميل مش مدفوع. INV-2026-0125: فاتورة 610، العميل سلّم 1,000 ورجع له
/// 390 باقي — الإيصال كان بيطبع «مدفوع 1,000» والفاتورة مسجّلة 610.
double settledPaidAmount({
  required double tendered,
  required double changeDue,
}) =>
    tendered - changeDue;

ReceiptBalance receiptBalanceFor({
  required bool hasCustomer,
  required Sale? confirmedSale,
  required double cartCustomerBalance,
  required double saleTotal,
  required double settledAmount,
  double balancePaidInThisSale = 0,
}) {
  if (!hasCustomer) {
    return const ReceiptBalance(
      previousBalance: null,
      newBalance: null,
      fromSnapshot: false,
    );
  }

  if (confirmedSale != null && confirmedSale.hasBalanceSnapshot) {
    final double? frozenNew = confirmedSale.newBalance;
    return ReceiptBalance(
      previousBalance: confirmedSale.previousBalance,
      newBalance: frozenNew == null ? null : frozenNew - balancePaidInThisSale,
      fromSnapshot: true,
    );
  }

  return ReceiptBalance(
    previousBalance: cartCustomerBalance,
    newBalance: cartCustomerBalance + saleTotal - settledAmount,
    fromSnapshot: false,
  );
}
