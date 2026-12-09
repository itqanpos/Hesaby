// lib/features/sales/domain/sale_payment_legs.dart

import 'entities/sale_payment.dart';

/// Rounds a money value to the scale `sale_payments.amount` stores
/// (`numeric(14,2)`), so the legs and the invoice total cannot disagree by a
/// fraction of a piaster.
double _toPaymentScale(double value) => double.parse(value.toStringAsFixed(2));

/// The payment legs in the shape the sale RPCs take (`p_payments`).
///
/// Legs that are zero or negative are dropped: `sale_payments` rejects
/// `amount <= 0`, and a zero leg means "nothing paid", not a payment method.
List<Map<String, dynamic>> buildSalePaymentsPayload(
  List<SalePayment> payments,
) {
  final List<Map<String, dynamic>> payload = <Map<String, dynamic>>[];
  for (final SalePayment payment in payments) {
    final double amount = _toPaymentScale(payment.amount);
    if (amount <= 0) continue;
    payload.add(<String, dynamic>{
      'amount': amount,
      'payment_method': payment.method,
      if (payment.shiftId != null && payment.shiftId!.isNotEmpty)
        'shift_id': payment.shiftId,
    });
  }
  return payload;
}

/// How much the sale is actually paid with.
///
/// With legs, the money that moved is their sum, and the database stores the
/// same number as `paid_amount`. Without legs, the caller's amount is all there
/// is.
double salePaidAmount({
  required List<SalePayment> payments,
  required double fallback,
}) {
  final List<Map<String, dynamic>> payload = buildSalePaymentsPayload(payments);
  if (payload.isEmpty) return _toPaymentScale(fallback);

  double sum = 0;
  for (final Map<String, dynamic> leg in payload) {
    sum += leg['amount'] as double;
  }
  return _toPaymentScale(sum);
}
