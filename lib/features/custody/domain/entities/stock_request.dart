class StockRequest {
  final String id;
  final List<StockRequestItem> items;
  final String status;
  final String? adminNotes;
  final DateTime createdAt;

  /// اسم المندوب صاحب الطلب (من `admin_list_stock_requests`).
  final String repName;

  /// فرع المندوب. `null` لو الفرع اتشال — الطلب بيفضل ظاهر.
  final String? branchName;

  /// سعر البيع **الحالي** × الكمية، مجموع على البنود.
  /// `null` لو أي بند منتجه اتشال أو ملوش سعر — مش صفر.
  final double? amount;

  const StockRequest({
    required this.id,
    required this.items,
    required this.status,
    this.adminNotes,
    required this.createdAt,
    this.repName = '',
    this.branchName,
    this.amount,
  });

  /// المبلغ معروف ولا لأ. الفرق مهم في الشاشة: «—» مش «0.00».
  bool get hasAmount => amount != null;

  factory StockRequest.fromMap(Map<String, dynamic> m) {
    final raw = m['items'] as List<dynamic>? ?? [];
    return StockRequest(
      id: m['id'] as String,
      items: raw.map((e) => StockRequestItem.fromMap(e as Map<String, dynamic>)).toList(),
      status: m['status'] as String? ?? 'pending',
      adminNotes: m['admin_notes'] as String?,
      createdAt: DateTime.tryParse(m['created_at'] as String? ?? '') ?? DateTime.now(),
      repName: m['rep_name'] as String? ?? '',
      branchName: m['branch_name'] as String?,
      amount: (m['amount'] as num?)?.toDouble(),
    );
  }
}

class StockRequestItem {
  final String productId;
  final String productName;
  final double quantity;

  /// اسم وحدة الصنف («كيس»، «1ك»). `null` لو المنتج اتشال.
  final String? unitName;

  const StockRequestItem({
    required this.productId,
    required this.productName,
    required this.quantity,
    this.unitName,
  });

  factory StockRequestItem.fromMap(Map<String, dynamic> m) => StockRequestItem(
    productId: m['product_id'] as String? ?? '',
    productName: m['product_name'] as String? ?? '',
    quantity: (m['quantity'] as num?)?.toDouble() ?? 0,
    unitName: m['unit_name'] as String?,
  );
}
