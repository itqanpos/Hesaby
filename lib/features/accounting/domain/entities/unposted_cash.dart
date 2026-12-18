// lib/features/accounting/domain/entities/unposted_cash.dart

import 'package:equatable/equatable.dart';

import '../../../../core/money/money.dart';

/// حركات خزنة من نوع مستند واحد مالهاش قيد محاسبي مرحّل.
class UnpostedCashRow extends Equatable {
  const UnpostedCashRow({
    required this.sourceType,
    required this.movements,
    required this.amount,
  });

  final String sourceType;
  final int movements;
  final Money amount;

  factory UnpostedCashRow.fromJson(Map<String, dynamic> json) {
    return UnpostedCashRow(
      sourceType: json['source_type'] as String? ?? '',
      movements: (json['movements'] as num?)?.toInt() ?? 0,
      amount: Money.fromDouble((json['amount'] as num?)?.toDouble() ?? 0),
    );
  }

  @override
  List<Object?> get props => <Object?>[sourceType, movements, amount];
}
