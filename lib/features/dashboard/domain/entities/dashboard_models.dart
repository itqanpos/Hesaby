// lib/features/dashboard/domain/entities/dashboard_models.dart

import 'package:equatable/equatable.dart';

/// نوافذ الفلترة الأربعة اللي شريط الفلترة بيعرضها.
enum DashboardPeriodType { today, yesterday, thisWeek, thisMonth }

/// نافذة زمنية مقفولة، ومعاها النافذة اللي قبلها بنفس الطول، فكل مؤشر
/// يقدر يقول اتجاهه (اليوم مقابل أمس، الأسبوع مقابل الأسبوع اللي فات).
class DashboardPeriod extends Equatable {
  const DashboardPeriod(this.type);

  final DashboardPeriodType type;

  static DateTime _startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime _endOfDay(DateTime d) =>
      DateTime(d.year, d.month, d.day, 23, 59, 59, 999);

  DateTime get from {
    final DateTime now = DateTime.now();
    switch (type) {
      case DashboardPeriodType.today:
        return _startOfDay(now);
      case DashboardPeriodType.yesterday:
        return _startOfDay(now).subtract(const Duration(days: 1));
      case DashboardPeriodType.thisWeek:
        return _startOfDay(now).subtract(Duration(days: now.weekday - 1));
      case DashboardPeriodType.thisMonth:
        return DateTime(now.year, now.month, 1);
    }
  }

  DateTime get to {
    final DateTime now = DateTime.now();
    switch (type) {
      case DashboardPeriodType.today:
        return _endOfDay(now);
      case DashboardPeriodType.yesterday:
        return _endOfDay(now.subtract(const Duration(days: 1)));
      case DashboardPeriodType.thisWeek:
      case DashboardPeriodType.thisMonth:
        return now;
    }
  }

  Duration get span => to.difference(from);

  DateTime get previousFrom => from.subtract(span);

  DateTime get previousTo => from.subtract(const Duration(milliseconds: 1));

  String get label => switch (type) {
        DashboardPeriodType.today => 'اليوم',
        DashboardPeriodType.yesterday => 'أمس',
        DashboardPeriodType.thisWeek => 'هذا الأسبوع',
        DashboardPeriodType.thisMonth => 'هذا الشهر',
      };

  String get salesLabel => switch (type) {
        DashboardPeriodType.today => 'مبيعات اليوم',
        DashboardPeriodType.yesterday => 'مبيعات أمس',
        DashboardPeriodType.thisWeek => 'مبيعات الأسبوع',
        DashboardPeriodType.thisMonth => 'مبيعات الشهر',
      };

  String get invoicesLabel => switch (type) {
        DashboardPeriodType.today => 'فواتير اليوم',
        DashboardPeriodType.yesterday => 'فواتير أمس',
        DashboardPeriodType.thisWeek => 'فواتير الأسبوع',
        DashboardPeriodType.thisMonth => 'فواتير الشهر',
      };

  String get comparisonLabel => switch (type) {
        DashboardPeriodType.today => 'عن أمس',
        DashboardPeriodType.yesterday => 'عن أول أمس',
        DashboardPeriodType.thisWeek => 'عن الأسبوع اللي فات',
        DashboardPeriodType.thisMonth => 'عن الشهر اللي فات',
      };

  @override
  List<Object?> get props => <Object?>[type];
}

/// نقطة واحدة في مخطط آخر ٧ أيام.
class DailySalesPoint extends Equatable {
  const DailySalesPoint({required this.day, required this.total});

  final DateTime day;
  final double total;

  @override
  List<Object?> get props => <Object?>[day, total];
}

/// حصة طريقة دفع واحدة من إجمالي الفترة.
class PaymentSlice extends Equatable {
  const PaymentSlice({required this.method, required this.amount});

  final String method;
  final double amount;

  String get label => switch (method) {
        'cash' => 'نقدي',
        'card' => 'بطاقة',
        'instapay' => 'إنستاباي',
        'bank_transfer' => 'تحويل بنكي',
        _ => 'أخرى',
      };

  @override
  List<Object?> get props => <Object?>[method, amount];
}

/// صنف واحد في «أفضل الأصناف بالإيراد».
class TopProductRow extends Equatable {
  const TopProductRow({required this.productId, required this.name, required this.revenue});

  final String productId;
  final String name;
  final double revenue;

  @override
  List<Object?> get props => <Object?>[productId, name, revenue];
}

/// صف واحد في جدول «أحدث الفواتير».
class RecentInvoiceRow extends Equatable {
  const RecentInvoiceRow({
    required this.id,
    required this.number,
    required this.customerName,
    required this.at,
    required this.method,
    required this.status,
    required this.total,
  });

  final String id;
  final String number;
  final String customerName;
  final DateTime at;
  final String method;
  final String status;
  final double total;

  String get methodLabel => switch (method) {
        'cash' => 'نقدي',
        'card' => 'بطاقة',
        'instapay' => 'إنستاباي',
        'bank_transfer' => 'تحويل بنكي',
        'credit' => 'آجل',
        _ => 'أخرى',
      };

  String get statusLabel => switch (status) {
        'confirmed' => 'مؤكدة',
        'draft' => 'مسودة',
        'cancelled' => 'ملغاة',
        _ => status,
      };

  @override
  List<Object?> get props => <Object?>[id, number, customerName, at, method, status, total];
}

/// ملخص درج الكاشير من الوردية المفتوحة.
class DrawerSummary extends Equatable {
  const DrawerSummary({
    required this.cashierName,
    required this.openedAt,
    required this.openingBalance,
    required this.cashIn,
    required this.cashOut,
    required this.expected,
    this.counted,
    this.difference,
    required this.isOpen,
  });

  final String cashierName;
  final DateTime openedAt;
  final double openingBalance;
  final double cashIn;
  final double cashOut;
  final double expected;
  final double? counted;
  final double? difference;
  final bool isOpen;

  @override
  List<Object?> get props => <Object?>[
        cashierName,
        openedAt,
        openingBalance,
        cashIn,
        cashOut,
        expected,
        counted,
        difference,
        isOpen,
      ];
}

/// كل اللي الشاشة محتاجاه في لقطة واحدة.
class DashboardSnapshot extends Equatable {
  const DashboardSnapshot({
    required this.period,
    required this.salesTotal,
    required this.previousSalesTotal,
    required this.invoiceCount,
    required this.previousInvoiceCount,
    required this.daily,
    required this.payments,
    required this.topProducts,
    required this.recent,
    required this.receivables,
    required this.receivablesCustomers,
    required this.lowStockCount,
    required this.outOfStockCount,
    this.drawer,
  });

  final DashboardPeriod period;
  final double salesTotal;
  final double previousSalesTotal;
  final int invoiceCount;
  final int previousInvoiceCount;
  final List<DailySalesPoint> daily;
  final List<PaymentSlice> payments;
  final List<TopProductRow> topProducts;
  final List<RecentInvoiceRow> recent;
  final double receivables;
  final int receivablesCustomers;
  final int lowStockCount;
  final int outOfStockCount;
  final DrawerSummary? drawer;

  /// نسبة التغيّر عن النافذة السابقة، أو `null` لما مفيش أساس نقارن بيه.
  double? get salesChangeRatio {
    if (previousSalesTotal <= 0) return null;
    return (salesTotal - previousSalesTotal) / previousSalesTotal;
  }

  int get invoiceChange => invoiceCount - previousInvoiceCount;

  double get paymentsTotal =>
      payments.fold<double>(0, (double sum, PaymentSlice s) => sum + s.amount);

  static DashboardSnapshot empty(DashboardPeriod period) => DashboardSnapshot(
        period: period,
        salesTotal: 0,
        previousSalesTotal: 0,
        invoiceCount: 0,
        previousInvoiceCount: 0,
        daily: const <DailySalesPoint>[],
        payments: const <PaymentSlice>[],
        topProducts: const <TopProductRow>[],
        recent: const <RecentInvoiceRow>[],
        receivables: 0,
        receivablesCustomers: 0,
        lowStockCount: 0,
        outOfStockCount: 0,
      );

  @override
  List<Object?> get props => <Object?>[
        period,
        salesTotal,
        previousSalesTotal,
        invoiceCount,
        previousInvoiceCount,
        daily,
        payments,
        topProducts,
        recent,
        receivables,
        receivablesCustomers,
        lowStockCount,
        outOfStockCount,
        drawer,
      ];
}
