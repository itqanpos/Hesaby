class StockRequest {
  final String id;
  final List<StockRequestItem> items;
  final String status;
  final String? adminNotes;
  final DateTime createdAt;

  const StockRequest({required this.id, required this.items, required this.status, this.adminNotes, required this.createdAt});

  factory StockRequest.fromMap(Map<String, dynamic> m) {
    final raw = m['items'] as List<dynamic>? ?? [];
    return StockRequest(
      id: m['id'] as String,
      items: raw.map((e) => StockRequestItem.fromMap(e as Map<String, dynamic>)).toList(),
      status: m['status'] as String? ?? 'pending',
      adminNotes: m['admin_notes'] as String?,
      createdAt: DateTime.tryParse(m['created_at'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

class StockRequestItem {
  final String productId;
  final String productName;
  final double quantity;

  const StockRequestItem({required this.productId, required this.productName, required this.quantity});

  factory StockRequestItem.fromMap(Map<String, dynamic> m) => StockRequestItem(
    productId: m['product_id'] as String? ?? '',
    productName: m['product_name'] as String? ?? '',
    quantity: (m['quantity'] as num?)?.toDouble() ?? 0,
  );
}
