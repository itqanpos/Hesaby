// lib/features/custody/domain/entities/custody_ledger_entry.dart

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

  String get sourceLabel => switch (sourceType) {
        'custody_transfer_in' => 'توريد عهدة',
        'custody_transfer_out' => 'استرجاع عهدة',
        'opening' => 'رصيد افتتاحي',
        'customer_payment' => 'تحصيل عميل',
        'sale' => 'فاتورة بيع',
        'sale_return' => 'مرتجع بيع',
        'expense' => 'مصروف',
        'salary' => 'راتب',
        'advance' => 'سلفة',
        'manual' => 'تسوية يدوية',
        _ => sourceType,
      };

  factory CustodyLedgerEntry.fromMap(Map<String, dynamic> m) {
    return CustodyLedgerEntry(
      id: m['id'] as String,
      transactionDate: DateTime.tryParse(
            (m['transaction_date'] as String?) ?? '',
          )?.toLocal() ??
          DateTime.now(),
      direction: (m['direction'] as String?) ?? 'in',
      amount: (m['amount'] as num?)?.toDouble() ?? 0,
      sourceType: (m['source_type'] as String?) ?? '',
      reference: m['reference'] as String?,
      notes: m['notes'] as String?,
    );
  }
}
