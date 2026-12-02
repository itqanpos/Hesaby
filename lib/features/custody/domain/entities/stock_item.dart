// lib/features/custody/domain/entities/stock_item.dart

class WarehouseStockItem {
  final String productId;
  final String productName;
  final String? sku;
  final String? unitName;
  final double quantityOnHand;

  const WarehouseStockItem({
    required this.productId,
    required this.productName,
    this.sku,
    this.unitName,
    required this.quantityOnHand,
  });

  factory WarehouseStockItem.fromMap(Map<String, dynamic> m) => WarehouseStockItem(
    productId: m['product_id'] as String,
    productName: (m['product_name'] as String?) ?? '',
    sku: m['sku'] as String?,
    unitName: m['unit_name'] as String?,
    quantityOnHand: (m['quantity_on_hand'] as num?)?.toDouble() ?? 0,
  );
}
