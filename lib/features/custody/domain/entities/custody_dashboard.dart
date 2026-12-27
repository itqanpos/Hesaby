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
  bool get isProvisioned => treasuryId != null;

  factory CustodyDashboard.fromMap(Map<String, dynamic> m) => CustodyDashboard(
    salesRepId: m['sales_rep_id'] as String,
    companyId: m['company_id'] as String,
    repType: (m['rep_type'] as String?) ?? 'no_custody',
    treasuryId: m['treasury_id'] as String?,
    warehouseId: m['warehouse_id'] as String?,
    cashBalance: (m['cash_balance'] as num?)?.toDouble() ?? 0,
    cashLastMovement: m['cash_last_movement'] is String ? DateTime.tryParse(m['cash_last_movement'] as String) : null,
    totalStockQty: (m['total_stock_qty'] as num?)?.toDouble() ?? 0,
    distinctProducts: (m['distinct_products'] as num?)?.toInt() ?? 0,
    stockLastMovement: m['stock_last_movement'] is String ? DateTime.tryParse(m['stock_last_movement'] as String) : null,
  );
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

  /// قيمة العهدة بالتكلفة (نفس أساس تقييم المخزون) — الرقم اللي الموك
  /// بيعرضه تحت «العهدة».
  final double stockValueCost;

  /// مبيعات النهارده والتحصيل النهارده بتوقيت الشركة.
  final double todaySales;
  final double todayCollections;

  /// وردية مفتوحة للمندوب دلوقتي، ووقت فتحها.
  final bool shiftOpen;
  final DateTime? shiftOpenedAt;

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
    this.stockValueCost = 0,
    this.todaySales = 0,
    this.todayCollections = 0,
    this.shiftOpen = false,
    this.shiftOpenedAt,
  });

  bool get isCustody => repType == 'custody';
  bool get hasCash => cashBalance.abs() > 0.001;
  bool get hasStock => distinctProducts > 0;

  factory CustodyRepSummary.fromMap(Map<String, dynamic> m) => CustodyRepSummary(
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
    cashLastMovement: m['cash_last_movement'] is String ? DateTime.tryParse(m['cash_last_movement'] as String) : null,
    stockValueCost: (m['stock_value_cost'] as num?)?.toDouble() ?? 0,
    todaySales: (m['today_sales'] as num?)?.toDouble() ?? 0,
    todayCollections: (m['today_collections'] as num?)?.toDouble() ?? 0,
    shiftOpen: (m['shift_open'] as bool?) ?? false,
    shiftOpenedAt: m['shift_opened_at'] is String
        ? DateTime.tryParse(m['shift_opened_at'] as String)
        : null,
  );
}
