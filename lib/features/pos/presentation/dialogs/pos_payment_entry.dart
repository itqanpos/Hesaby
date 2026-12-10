// lib/features/pos/presentation/dialogs/pos_payment_entry.dart

import 'package:flutter/material.dart';
import '../../../../l10n/app_localizations.dart';

abstract final class PosPaymentMethod {
  static const String cash = 'cash';
  static const String card = 'card';
  static const String instapay = 'instapay';
  static const String bankTransfer = 'bank_transfer';
  static const String other = 'other';

  static const List<String> all = <String>[
    cash,
    card,
    instapay,
    bankTransfer,
    other,
  ];

  static String label(String method) => switch (method) {
        cash => L10n.current.cash,
        card => L10n.current.card,
        instapay => 'InstaPay',
        bankTransfer => L10n.current.bankTransfer,
        _ => L10n.current.other,
      };

  static IconData icon(String method) => switch (method) {
        cash => Icons.payments_outlined,
        card => Icons.credit_card,
        instapay => Icons.phone_iphone,
        bankTransfer => Icons.account_balance_outlined,
        _ => Icons.more_horiz,
      };
}

// ============================================================================
// Payment entry
// ============================================================================

class PosPaymentEntry {
  PosPaymentEntry({
    required this.method,
    required this.amount,
  }) : controller = TextEditingController(
          text: _formatAmount(amount),
        );

  String method;
  double amount;
  final TextEditingController controller;

  void dispose() => controller.dispose();

  /// الحقل بيبدأ فاضي: الكاشير هو اللي بيكتب المبلغ.
  static String _formatAmount(double value) {
    if (value.abs() < 0.005) return '';
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(2);
  }
}
