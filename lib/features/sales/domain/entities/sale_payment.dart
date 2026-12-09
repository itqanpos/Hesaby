// lib/features/sales/domain/entities/sale_payment.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// One `sale_payments` row: how much of a sale was paid and by which method.
///
/// Receipts print the method per row; without this the printed receipt falls
/// back to "آجل" on every sale.
@immutable
class SalePayment extends Equatable {
  const SalePayment({required this.amount, required this.method, this.shiftId});

  final double amount;
  final String method;

  /// The shift the money belongs to. A cash leg carries it so the database
  /// stamps the cash movement with it instead of working the shift out itself.
  final String? shiftId;

  @override
  List<Object?> get props => <Object?>[amount, method, shiftId];
}
