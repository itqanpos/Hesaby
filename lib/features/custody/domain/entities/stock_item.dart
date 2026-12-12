// lib/features/custody/domain/entities/stock_item.dart

class WarehouseStockItem {
  final String productId;
  final String productName;
  final String? sku;
  final String? unitName;
  final double quantityOnHand;

  /// The whole branch's quantity for this product, when the server sends it.
  /// «المتاح» in the transfer dialog is the warehouse's own quantity; this is
  /// shown underneath so the shop can still see the branch total.
  final double? branchQuantityOnHand;

  const WarehouseStockItem({
    required this.productId,
    required this.productName,
    this.sku,
    this.unitName,
    required this.quantityOnHand,
    this.branchQuantityOnHand,
  });

  factory WarehouseStockItem.fromMap(Map<String, dynamic> m) => WarehouseStockItem(
    productId: m['product_id'] as String,
    productName: (m['product_name'] as String?) ?? '',
    sku: m['sku'] as String?,
    unitName: m['unit_name'] as String?,
    quantityOnHand: (m['quantity_on_hand'] as num?)?.toDouble() ?? 0,
    branchQuantityOnHand: (m['branch_quantity_on_hand'] as num?)?.toDouble(),
  );
}
