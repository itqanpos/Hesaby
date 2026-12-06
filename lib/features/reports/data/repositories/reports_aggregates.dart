// lib/features/reports/data/repositories/reports_aggregates.dart

// ============================================================================
// Internal aggregation helpers
// ============================================================================

class ProductAgg {
  double quantity = 0;
  double revenue = 0;
  final Set<String> saleIds = <String>{};

  void add(double qty, double rev, String saleId) {
    quantity += qty;
    revenue += rev;
    if (saleId.isNotEmpty) {
      saleIds.add(saleId);
    }
  }
}

class ProfitAgg {
  double quantity = 0;
  double revenue = 0;
  double cost = 0;
  final Set<String> saleIds = <String>{};

  void addSale(double qty, double rev, String saleId) {
    quantity += qty;
    revenue += rev;
    if (saleId.isNotEmpty) {
      saleIds.add(saleId);
    }
  }

  void addCost(double value) {
    cost += value;
  }
}

class CustomerAgg {
  int count = 0;
  double spent = 0;
  double paid = 0;

  void add(double total, double paidAmount) {
    count++;
    spent += total;
    paid += paidAmount;
  }

  void addStandalonePayment(double amount) {
    paid += amount;
  }
}

class CashierAgg {
  int count = 0;
  double sales = 0;
  double paid = 0;

  void add(double total, double paidAmount) {
    count++;
    sales += total;
    paid += paidAmount;
  }
}

class ValuationAgg {
  double quantity = 0;
  double costValue = 0;

  void add(double qty, double value) {
    quantity += qty;
    costValue += value;
  }
}

class SupplierAgg {
  int count = 0;
  double purchases = 0;
  double paid = 0;

  void add(double total, double paidAmount) {
    count++;
    purchases += total;
    paid += paidAmount;
  }

  void addStandalonePayment(double amount) {
    paid += amount;
  }
}

class AgingCustomer {
  AgingCustomer({
    required this.id,
    required this.name,
    required this.balance,
    this.phone,
  });

  final String id;
  final String name;
  final String? phone;
  final double balance;
}

class AgingSupplier {
  AgingSupplier({
    required this.id,
    required this.name,
    this.phone,
  });

  final String id;
  final String name;
  final String? phone;
}

class AgingSale {
  AgingSale({required this.date, required this.total});

  final DateTime date;
  final double total;
}
