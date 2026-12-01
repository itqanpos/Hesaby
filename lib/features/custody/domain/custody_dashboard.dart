class CustodyDashboard {
  final String salesRepId;
  final String companyId;
  final String repType;
  final String? treasuryId;
  final String? warehouseId;
  final double cashBalance;
  final DateTime? cashLastMovement;
  final double totalStockQty;
  final int distinctProducts;
  final DateTime? stockLastMovement;

  const CustodyDashboard({
    required this.salesRepId,
    required this.companyId,
    required this.repType,
    this.treasuryId,
    this.warehouseId,
    required this.cashBalance,
    this.cashLastMovement,
    required this.totalStockQty,
    required this.distinctProducts,
    this.stockLastMovement,
  });

  bool get isCustody => repType == 'custody';
  bool get hasStock => distinctProducts > 0;
  bool get hasCash => cashBalance.abs() > 0.001;

  factory CustodyDashboard.fromMap(Map<String, dynamic> m) {
    return CustodyDashboard(
      salesRepId: m['sales_rep_id'] as String,
      companyId: m['company_id'] as String,
      repType: (m['rep_type'] as String?) ?? 'no_custody',
      treasuryId: m['treasury_id'] as String?,
      warehouseId: m['warehouse_id'] as String?,
      cashBalance: (m['cash_balance'] as num?)?.toDouble() ?? 0,
      cashLastMovement: _parseTs(m['cash_last_movement']),
      totalStockQty: (m['total_stock_qty'] as num?)?.toDouble() ?? 0,
      distinctProducts: (m['distinct_products'] as num?)?.toInt() ?? 0,
      stockLastMovement: _parseTs(m['stock_last_movement']),
    );
  }

  static DateTime? _parseTs(dynamic v) =>
      v is String ? DateTime.tryParse(v) : null;
}

class CustodyRepSummary {
  final String salesRepId;
  final String userId;
  final String fullName;
  final String repType;
  final String? treasuryId;
  final String? warehouseId;
  final bool isProvisioned;
  final double cashBalance;
  final double totalStockQty;
  final int distinctProducts;
  final DateTime? cashLastMovement;

  const CustodyRepSummary({
    required this.salesRepId,
    required this.userId,
    required this.fullName,
    required this.repType,
    this.treasuryId,
    this.warehouseId,
    required this.isProvisioned,
    required this.cashBalance,
    required this.totalStockQty,
    required this.distinctProducts,
    this.cashLastMovement,
  });

  factory CustodyRepSummary.fromMap(Map<String, dynamic> m) {
    return CustodyRepSummary(
      salesRepId: m['sales_rep_id'] as String,
      userId: m['user_id'] as String,
      fullName: (m['full_name'] as String?) ?? 'بدون اسم',
      repType: (m['rep_type'] as String?) ?? 'no_custody',
      treasuryId: m['treasury_id'] as String?,
      warehouseId: m['warehouse_id'] as String?,
      isProvisioned: (m['is_provisioned'] as bool?) ?? false,
      cashBalance: (m['cash_balance'] as num?)?.toDouble() ?? 0,
      totalStockQty: (m['total_stock_qty'] as num?)?.toDouble() ?? 0,
      distinctProducts: (m['distinct_products'] as num?)?.toInt() ?? 0,
      cashLastMovement: m['cash_last_movement'] is String
          ? DateTime.tryParse(m['cash_last_movement'] as String)
          : null,
    );
  }
}
