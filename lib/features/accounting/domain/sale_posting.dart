// lib/features/accounting/domain/sale_posting.dart

import '../../../core/money/money.dart';
import '../../sales/domain/entities/sale_entities.dart';
import '../../sales/domain/entities/sale_payment.dart';
import 'default_chart.dart';
import 'entities/journal_entry.dart';

/// The accounts a sale posts to.
///
/// Slice 1 uses the seeded chart as-is. A company that renames or renumbers
/// its accounts passes its own codes; the posting rules stay the same.
class SalePostingAccounts {
  const SalePostingAccounts({
    this.cash = GlCodes.cash,
    this.bank = GlCodes.bank,
    this.receivable = GlCodes.receivable,
    this.revenue = GlCodes.salesRevenue,
    this.discount = GlCodes.salesDiscount,
    this.vatPayable = GlCodes.vatPayable,
  });

  /// Money received in the drawer.
  final String cash;

  /// Money received by card, InstaPay, bank transfer, or anything else that
  /// does not land in the drawer.
  final String bank;

  final String receivable;
  final String revenue;

  /// The contra-revenue account a discount is posted to, instead of netting
  /// it into revenue.
  final String discount;

  final String vatPayable;
}

/// A sale whose own figures do not add up, or whose money was not recorded in
/// a way the journal can post. Nothing is written when this is thrown.
class SalePostingException implements Exception {
  const SalePostingException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Builds the journal entry for a confirmed sale.
///
/// The shape, for an invoice of `total = subtotal - discount + tax`:
///
/// * debit the drawer for every cash leg, and the bank account for every other
///   leg (`sale_payments` is the record of what was actually collected);
/// * debit the customer for whatever is still owed;
/// * debit «خصم مسموح به» for the discount, so revenue stays gross and the
///   discount is visible in the accounts instead of hidden inside a net figure;
/// * credit «إيرادات المبيعات» for the subtotal;
/// * credit «ضريبة القيمة المضافة المستحقة» for the tax.
///
/// Debits then equal `paid + (total - paid) + discount = subtotal + tax`, which
/// is exactly the credits. Nothing is rounded or forced: if the invoice's own
/// numbers do not satisfy the identity, this throws instead of posting a
/// difference somewhere.
///
/// Not in this slice: cost of goods sold (needs a cost basis decision), and
/// customer balance payments taken at the counter (a separate document).
JournalEntryDraft buildSaleJournalDraft({
  required Sale sale,
  required List<SalePayment> payments,
  SalePostingAccounts accounts = const SalePostingAccounts(),
}) {
  if (sale.status != SaleStatus.confirmed) {
    throw SalePostingException(
      'Only a confirmed invoice is posted; ${sale.invoiceNumber ?? sale.id} '
      'is ${sale.status}.',
    );
  }

  final Money subtotal = Money.fromDouble(sale.subtotal);
  final Money discount = Money.fromDouble(sale.discount);
  final Money tax = Money.fromDouble(sale.taxAmount);
  final Money total = Money.fromDouble(sale.total);

  final Money expectedTotal = subtotal - discount + tax;
  if (expectedTotal != total) {
    throw SalePostingException(
      'Invoice ${sale.invoiceNumber ?? sale.id} does not add up: '
      'subtotal $subtotal - discount $discount + tax $tax '
      '!= total $total.',
    );
  }

  // What was actually collected, per tender.
  Money cashIn = Money.zero;
  Money bankIn = Money.zero;
  for (final SalePayment payment in payments) {
    final Money amount = Money.fromDouble(payment.amount);
    if (amount.units <= 0) continue;
    if (payment.method == 'cash') {
      cashIn = cashIn + amount;
    } else {
      bankIn = bankIn + amount;
    }
  }
  final Money collected = cashIn + bankIn;
  final Money invoicePaid = Money.fromDouble(sale.paidAmount);

  if (invoicePaid.units > 0 && collected.units == 0) {
    throw SalePostingException(
      'Invoice ${sale.invoiceNumber ?? sale.id} records '
      '${invoicePaid.toDouble()} paid but no payment row says how. '
      'Posting it would guess which account received the money.',
    );
  }
  if (collected != invoicePaid) {
    throw SalePostingException(
      'Invoice ${sale.invoiceNumber ?? sale.id} says '
      '${invoicePaid.toDouble()} paid, but its payment rows add up to '
      '${collected.toDouble()}.',
    );
  }
  if (collected.units > total.units) {
    throw SalePostingException(
      'Invoice ${sale.invoiceNumber ?? sale.id} collected more than its total; '
      'an overpayment belongs to the customer balance, not to this invoice.',
    );
  }

  final Money owed = total - collected;

  final List<JournalLine> lines = <JournalLine>[
    if (cashIn.units > 0)
      JournalLine(accountCode: accounts.cash, debit: cashIn),
    if (bankIn.units > 0)
      JournalLine(accountCode: accounts.bank, debit: bankIn),
    if (owed.units > 0)
      JournalLine(accountCode: accounts.receivable, debit: owed),
    if (discount.units > 0)
      JournalLine(accountCode: accounts.discount, debit: discount),
    if (subtotal.units > 0)
      JournalLine(accountCode: accounts.revenue, credit: subtotal),
    if (tax.units > 0)
      JournalLine(accountCode: accounts.vatPayable, credit: tax),
  ];

  final JournalEntryDraft draft = JournalEntryDraft(
    entryDate: sale.saleDate,
    sourceType: 'sale',
    sourceId: sale.id,
    memo: sale.invoiceNumber == null
        ? null
        : 'فاتورة ${sale.invoiceNumber}',
    lines: lines,
  );
  draft.validate();
  return draft;
}
