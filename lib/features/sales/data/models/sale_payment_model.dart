// lib/features/sales/data/models/sale_payment_model.dart

import '../../domain/entities/sale_payment.dart';

/// Data-layer representation of a `sale_payments` row.
///
/// PostgREST can deliver `numeric` columns as `String`; both shapes are
/// accepted so a string amount does not break the receipt. Parsing failures
/// raise [FormatException], which the repository maps to
/// `SaleException(invalidResponse)`.
class SalePaymentModel {
  const SalePaymentModel({required this.amount, required this.method});

  factory SalePaymentModel.fromMap(Map<String, dynamic> map) {
    return SalePaymentModel(
      amount: _toDouble(map['amount']),
      method: (map['payment_method'] as String?) ?? 'cash',
    );
  }

  final double amount;
  final String method;

  SalePayment toEntity() => SalePayment(amount: amount, method: method);

  static double _toDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) {
      final double? parsed = double.tryParse(value);
      if (parsed != null) return parsed;
    }
    throw FormatException('sale_payments.amount is not a number: ' + value.toString());
  }
}
