// test/features/accounting/sale_journal_test.dart
//
// قبول أول شريحة محاسبة: بيعة تجريبية بتتترجم لقيد مزدوج متوازن.
//
// الأرقام كلها من صف بيع بنفس شكل صف `sales` الحقيقي (subtotal, discount,
// tax_amount, total, paid_amount + سطور `sale_payments`). الاسم والعميل
// تجريبيين، مفيش أي بيانات عميل حقيقي هنا.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/money/money.dart';
import 'package:hesabi/features/accounting/domain/default_chart.dart';
import 'package:hesabi/features/accounting/domain/entities/journal_entry.dart';
import 'package:hesabi/features/accounting/domain/sale_posting.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/entities/sale_payment.dart';

final DateTime _at = DateTime(2026, 12, 12, 18);

Sale _sale({
  double subtotal = 100,
  double discount = 0,
  double tax = 15,
  double? total,
  double paid = 115,
  String status = SaleStatus.confirmed,
  String invoiceNumber = 'INV-ACCT-1',
}) {
  return Sale(
    id: 'sale-acct-1',
    companyId: 'company-1',
    branchId: 'branch-1',
    saleDate: _at,
    status: status,
    subtotal: subtotal,
    discount: discount,
    taxAmount: tax,
    total: total ?? (subtotal - discount + tax),
    paidAmount: paid,
    paymentStatus: paid >= (total ?? (subtotal - discount + tax))
        ? PaymentStatus.paid
        : PaymentStatus.partial,
    createdAt: _at,
    updatedAt: _at,
    customerId: 'customer-1',
    invoiceNumber: invoiceNumber,
  );
}

/// The amount on one side of one account, in units, for readable assertions.
int _debit(JournalEntryDraft draft, String code) => draft.lines
    .where((JournalLine l) => l.accountCode == code)
    .fold(0, (int sum, JournalLine l) => sum + l.debit.units);

int _credit(JournalEntryDraft draft, String code) => draft.lines
    .where((JournalLine l) => l.accountCode == code)
    .fold(0, (int sum, JournalLine l) => sum + l.credit.units);

int _money(double value) => Money.fromDouble(value).units;

void main() {
  group('a sale posts as a balanced entry', () {
    test('cash sale with tax: drawer debit, revenue and VAT credits', () {
      final JournalEntryDraft draft = buildSaleJournalDraft(
        sale: _sale(subtotal: 100, tax: 15, paid: 115),
        payments: <SalePayment>[const SalePayment(amount: 115, method: 'cash')],
      );

      expect(draft.isBalanced, isTrue);
      expect(draft.totalDebit, draft.totalCredit);
      expect(_debit(draft, GlCodes.cash), _money(115));
      expect(_credit(draft, GlCodes.salesRevenue), _money(100));
      expect(_credit(draft, GlCodes.vatPayable), _money(15));
      expect(_debit(draft, GlCodes.receivable), 0,
          reason: 'مدفوعة بالكامل، فمفيش مديونية على العميل');
      expect(draft.sourceType, 'sale');
      expect(draft.sourceId, 'sale-acct-1');
    });

    test('credit sale: the whole invoice lands on the customer', () {
      final JournalEntryDraft draft = buildSaleJournalDraft(
        sale: _sale(subtotal: 200, tax: 0, paid: 0),
        payments: const <SalePayment>[],
      );

      expect(draft.isBalanced, isTrue);
      expect(_debit(draft, GlCodes.receivable), _money(200));
      expect(_credit(draft, GlCodes.salesRevenue), _money(200));
      expect(_debit(draft, GlCodes.cash), 0);
    });

    test('part payment: drawer for what was collected, customer for the rest',
        () {
      final JournalEntryDraft draft = buildSaleJournalDraft(
        sale: _sale(subtotal: 200, tax: 30, paid: 80),
        payments: <SalePayment>[const SalePayment(amount: 80, method: 'cash')],
      );

      expect(draft.isBalanced, isTrue);
      expect(_debit(draft, GlCodes.cash), _money(80));
      expect(_debit(draft, GlCodes.receivable), _money(150),
          reason: 'الإجمالي 230 − المدفوع 80');
    });

    test('split payment: cash to the drawer, card to the bank', () {
      final JournalEntryDraft draft = buildSaleJournalDraft(
        sale: _sale(subtotal: 100, tax: 15, paid: 115),
        payments: <SalePayment>[
          const SalePayment(amount: 50, method: 'cash'),
          const SalePayment(amount: 65, method: 'card'),
        ],
      );

      expect(draft.isBalanced, isTrue);
      expect(_debit(draft, GlCodes.cash), _money(50));
      expect(_debit(draft, GlCodes.bank), _money(65));
      expect(_credit(draft, GlCodes.salesRevenue), _money(100));
    });

    test('InstaPay and bank transfer are not drawer cash', () {
      final JournalEntryDraft draft = buildSaleJournalDraft(
        sale: _sale(subtotal: 100, tax: 0, paid: 100),
        payments: <SalePayment>[
          const SalePayment(amount: 60, method: 'instapay'),
          const SalePayment(amount: 40, method: 'bank_transfer'),
        ],
      );

      expect(_debit(draft, GlCodes.cash), 0);
      expect(_debit(draft, GlCodes.bank), _money(100));
      expect(draft.isBalanced, isTrue);
    });

    test('a discount is shown on its own account, revenue stays gross', () {
      final JournalEntryDraft draft = buildSaleJournalDraft(
        sale: _sale(subtotal: 100, discount: 10, tax: 13.5, paid: 103.5),
        payments: <SalePayment>[
          const SalePayment(amount: 103.5, method: 'cash'),
        ],
      );

      expect(draft.isBalanced, isTrue);
      expect(_debit(draft, GlCodes.cash), _money(103.5));
      expect(_debit(draft, GlCodes.salesDiscount), _money(10));
      expect(_credit(draft, GlCodes.salesRevenue), _money(100),
          reason: 'الإيراد بيظهر إجمالي والخصم في حسابه، مش مدفون في الرقم');
      expect(_credit(draft, GlCodes.vatPayable), _money(13.5));
    });

    test('four-decimal amounts still balance exactly', () {
      final JournalEntryDraft draft = buildSaleJournalDraft(
        sale: _sale(subtotal: 222.2222, tax: 33.3333, paid: 255.5555),
        payments: <SalePayment>[
          const SalePayment(amount: 255.5555, method: 'cash'),
        ],
      );

      expect(draft.isBalanced, isTrue);
      expect(_debit(draft, GlCodes.cash), _money(255.5555));
      expect(_credit(draft, GlCodes.salesRevenue), _money(222.2222));
      expect(_credit(draft, GlCodes.vatPayable), _money(33.3333));
    });
  });

  group('a sale that cannot be posted says why, and writes nothing', () {
    test('a draft invoice is not posted', () {
      expect(
        () => buildSaleJournalDraft(
          sale: _sale(status: SaleStatus.draft, paid: 0),
          payments: const <SalePayment>[],
        ),
        throwsA(isA<SalePostingException>()),
      );
    });

    test('money recorded as paid with no payment row is refused', () {
      expect(
        () => buildSaleJournalDraft(
          sale: _sale(paid: 115),
          payments: const <SalePayment>[],
        ),
        throwsA(isA<SalePostingException>().having(
          (SalePostingException e) => e.message,
          'message',
          contains('no payment row'),
        )),
      );
    });

    test('payment rows that disagree with the paid amount are refused', () {
      expect(
        () => buildSaleJournalDraft(
          sale: _sale(paid: 115),
          payments: <SalePayment>[const SalePayment(amount: 100, method: 'cash')],
        ),
        throwsA(isA<SalePostingException>()),
      );
    });

    test('an invoice whose totals do not add up is refused', () {
      expect(
        () => buildSaleJournalDraft(
          sale: _sale(subtotal: 100, tax: 15, total: 120, paid: 120),
          payments: <SalePayment>[const SalePayment(amount: 120, method: 'cash')],
        ),
        throwsA(isA<SalePostingException>().having(
          (SalePostingException e) => e.message,
          'message',
          contains('does not add up'),
        )),
      );
    });

    test('collecting more than the invoice total is refused', () {
      expect(
        () => buildSaleJournalDraft(
          sale: _sale(subtotal: 100, tax: 0, paid: 100),
          payments: <SalePayment>[const SalePayment(amount: 130, method: 'cash')],
        ),
        throwsA(isA<SalePostingException>()),
      );
    });
  });

  test('every built entry carries a debit and a credit line', () {
    final JournalEntryDraft draft = buildSaleJournalDraft(
      sale: _sale(subtotal: 100, tax: 15, paid: 115),
      payments: <SalePayment>[const SalePayment(amount: 115, method: 'cash')],
    );

    expect(draft.lines.where((JournalLine l) => l.isDebit), isNotEmpty);
    expect(draft.lines.where((JournalLine l) => !l.isDebit), isNotEmpty);
    for (final JournalLine line in draft.lines) {
      expect(
        line.debit.units == 0 || line.credit.units == 0,
        isTrue,
        reason: 'السطر ${line.accountCode} مش ممكن يكون مدين ودائن مع بعض',
      );
    }
    // وpayload اللي بيتبعت لـgl_post_entry بيتحمل نفس السطور.
    expect(draft.toJsonLines(), hasLength(draft.lines.length));
  });
}
