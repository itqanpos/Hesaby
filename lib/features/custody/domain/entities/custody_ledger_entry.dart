class CustodyLedgerEntry {
  final String id;
  final DateTime transactionDate;
  final String direction;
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

  factory CustodyLedgerEntry.fromMap(Map<String, dynamic> m) => CustodyLedgerEntry(
    id: m['id'] as String,
    transactionDate: DateTime.tryParse((m['transaction_date'] as String?) ?? '')?.toLocal() ?? DateTime.now(),
    direction: (m['direction'] as String?) ?? 'in',
    amount: (m['amount'] as num?)?.toDouble() ?? 0,
    sourceType: (m['source_type'] as String?) ?? '',
    reference: m['reference'] as String?,
    notes: m['notes'] as String?,
  );
}

/// حركة على بضاعة عهدة المندوب: القيمة بالتكلفة والرصيد بعدها.
class CustodyStockMovement {
  final String id;
  final DateTime movedAt;
  final String movementType;
  final double quantity;
  final double unitCost;
  final double value;
  final double balanceAfter;
  final String? referenceType;
  final String? notes;

  const CustodyStockMovement({
    required this.id,
    required this.movedAt,
    required this.movementType,
    required this.quantity,
    required this.unitCost,
    required this.value,
    required this.balanceAfter,
    this.referenceType,
    this.notes,
  });

  bool get isIncoming => quantity > 0;

  String get typeLabel => switch (movementType) {
        'transfer_in' => 'تحويل عهدة',
        'transfer_out' => 'استرجاع عهدة',
        'return_in' => 'مرتجع بضاعة',
        'return_out' => 'استرجاع بضاعة',
        'sale_out' => 'فاتورة بيع',
        'adjustment_in' => 'تسوية إضافة',
        'adjustment_out' => 'تسوية خصم',
        'purchase_in' => 'شراء',
        // عهدة مندوب: النوعين اللي محرك المخزون بيكتبهم لما بضاعة تتحرك
        // لعهدة مندوب أو ترجع منها — كانوا بيطلعوا بالكود الإنجليزي على شاشة
        // تفاصيل عهدة المندوب. نفس نص صفحة حركات المخزون.
        'custody_in' => 'عهدة للمندوب',
        'custody_out' => 'عهدة مرتجعة',
        'opening_balance' => 'رصيد افتتاحي',
        _ => movementType,
      };

  factory CustodyStockMovement.fromMap(Map<String, dynamic> m) =>
      CustodyStockMovement(
        id: m['movement_id'] as String,
        movedAt:
            DateTime.tryParse((m['moved_at'] as String?) ?? '')?.toLocal() ??
                DateTime.now(),
        movementType: (m['movement_type'] as String?) ?? '',
        quantity: (m['quantity'] as num?)?.toDouble() ?? 0,
        unitCost: (m['unit_cost'] as num?)?.toDouble() ?? 0,
        value: (m['value'] as num?)?.toDouble() ?? 0,
        balanceAfter: (m['balance_after'] as num?)?.toDouble() ?? 0,
        referenceType: m['reference_type'] as String?,
        notes: m['notes'] as String?,
      );
}

/// ملخص تحصيل المندوب النهارده.
class CustodyCollectionSummary {
  final int customersCount;
  final double collectionsTotal;

  const CustodyCollectionSummary({
    required this.customersCount,
    required this.collectionsTotal,
  });

  factory CustodyCollectionSummary.fromMap(Map<String, dynamic> m) =>
      CustodyCollectionSummary(
        customersCount: (m['customers_count'] as num?)?.toInt() ?? 0,
        collectionsTotal: (m['collections_total'] as num?)?.toDouble() ?? 0,
      );
}
