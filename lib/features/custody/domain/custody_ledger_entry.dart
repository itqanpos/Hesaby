class CustodyLedgerEntry {
  final String id;
  final DateTime transactionDate;
  final String direction; // 'in' | 'out'
  final double amount;
  final String sourceType;
  final String? reference;
  final String? notes;

  const CustodyLedgerEntry({
    required this.id,
    required this.transactionDate,
    required this.direction,
    required this.amount,
    required this.sourceType,
    this.reference,
    this.notes,
  });

  bool get isIncoming => direction == 'in';

  String get sourceLabel {
    switch (sourceType) {
      case 'custody_transfer_in':
        return 'توريد عهدة';
      case 'custody_transfer_out':
        return 'استرجاع عهدة';
      case 'opening':
        return 'رصيد افتتاحي';
      case 'customer_payment':
        return 'تحصيل عميل';
      case 'sale':
        return 'فاتورة بيع';
      case 'sale_return':
        return 'مرتجع بيع';
      case 'expense':
        return 'مصروف';
      case 'salary':
        return 'راتب';
      case 'advance':
        return 'سلفة';
      case 'manual':
        return 'تسوية يدوية';
      default:
        return sourceType;
    }
  }

  factory CustodyLedgerEntry.fromMap(Map<String, dynamic> m) {
    return CustodyLedgerEntry(
      id: m['id'] as String,
      transactionDate:
          DateTime.tryParse(m['transaction_date'] as String? ?? '') ??
              DateTime.now(),
      direction: (m['direction'] as String?) ?? 'in',
      amount: (m['amount'] as num?)?.toDouble() ?? 0,
      sourceType: (m['source_type'] as String?) ?? '',
      reference: m['reference'] as String?,
      notes: m['notes'] as String?,
    );
  }
}
