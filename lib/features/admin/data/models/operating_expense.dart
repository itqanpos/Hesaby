// lib/features/admin/data/models/operating_expense.dart

import 'package:flutter/foundation.dart';

import 'admin_report_rows.dart' show parseAdminDate;

/// A platform operating expense (`operating_expenses`).
@immutable
class OperatingExpense {
  const OperatingExpense({
    required this.id,
    required this.title,
    required this.amount,
    required this.category,
    required this.expenseDate,
    this.notes,
  });

  final String id;
  final String title;
  final double amount;
  final String category;
  final DateTime expenseDate;
  final String? notes;

  factory OperatingExpense.fromMap(Map<String, dynamic> map) {
    return OperatingExpense(
      id: map['id'] as String,
      title: map['title'] as String? ?? 'مصروف',
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      category: map['category'] as String? ?? 'other',
      expenseDate: parseAdminDate(map['expense_date']) ?? DateTime.now(),
      notes: map['notes'] as String?,
    );
  }

  String get categoryLabel {
    switch (category) {
      case 'hosting':
        return 'استضافة';
      case 'domains':
        return 'نطاقات';
      case 'support':
        return 'دعم فني';
      case 'development':
        return 'تطوير';
      default:
        return 'أخرى';
    }
  }
}
