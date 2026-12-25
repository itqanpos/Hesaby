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
        // «آجل مبيعات الفترة» مش «آجل»: الرقم ده مبيعات الفترة اللي لسه ما
        // اتحصّلتش (ناقص الإشعارات الدائنة)، ومش رصيد العملاء الإجمالي.
        // الاسم المجرد كان بيخلي صاحب المحل يقراه كسؤال «عملائي مديونين بكام؟»
        // ويطلع برقمين مع كارت «المستحق على العملاء».
        'credit' => 'آجل مبيعات الفترة',
        _ => 'أخرى',
      };

  @override
  List<Object?> get props => <Object?>[method, amount];
}

/// صنف واحد في «أفضل الأصناف بالإيراد».
class TopProductRow extends Equatable {
  const TopProductRow({
    required this.productId,
    required this.name,
    required this.revenue,
    this.quantity = 0,
  });

  final String productId;
  final String name;
  final double revenue;
  final double quantity;

  @override
  List<Object?> get props => <Object?>[productId, name, revenue, quantity];
}

/// صف واحد في «مخزون منخفض».
class LowStockRow extends Equatable {
  const LowStockRow({
    required this.name,
    required this.quantity,
    required this.minStock,
  });

  final String name;
  final double quantity;
  final double minStock;

  /// نسبة الكمية الحالية من الحد الأدنى (0..1) لشريط الكارت.
  double get ratio {
    if (minStock <= 0) return 0;
    final double r = quantity / minStock;
    return r < 0 ? 0 : (r > 1 ? 1 : r);
  }

  @override
  List<Object?> get props => <Object?>[name, quantity, minStock];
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
    this.paidAmount = 0,
    this.paymentStatus = '',
  });

  final String id;
  final String number;
  final String customerName;
  final DateTime at;
  final String method;
  final String status;
  final double total;
  final double paidAmount;
  final String paymentStatus;

  bool get isFullyPaid => paymentStatus == 'paid';
  bool get isPartiallyPaid => paymentStatus == 'partial';

  String get methodLabel => switch (method) {
        'cash' => 'نقدي',
        'card' => 'بطاقة',
        'instapay' => 'إنستاباي',
        'bank_transfer' => 'تحويل بنكي',
        'credit' => 'آجل',
        _ => 'أخرى',
      };

  /// «—» لما الحالة لسه ما وصلتش: الشارة الفاضية (حبة فيها نقطة من غير نص)
  /// كانت بتقرا كأن الصف بلا حالة (طارق، ٢٥ ديسمبر).
  String get statusLabel {
    if (status.trim().isEmpty) return '—';
    return switch (status) {
      'confirmed' => isFullyPaid ? 'مدفوعة' : (isPartiallyPaid ? 'جزئية' : 'آجلة'),
      'draft' => 'مسودة',
      'cancelled' => 'مرتجعة',
      _ => status,
    };
  }

  /// لون البادج: أخضر مدفوعة، برتقالي آجلة، أزرق جزئية، أحمر مرتجعة.
  String get statusTone => switch (status) {
        'confirmed' => isFullyPaid ? 'ok' : (isPartiallyPaid ? 'info' : 'warn'),
        'cancelled' => 'bad',
        _ => 'flat',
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
    this.invoiceCount = 0,
    this.averageInvoice = 0,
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
  final int invoiceCount;
  final double averageInvoice;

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
        invoiceCount,
        averageInvoice,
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
    this.lowStockKnown = true,
    this.drawer,
    this.previousWeekTotal = 0,
    this.collectedTotal = 0,
    this.creditTotal = 0,
    this.lowStock = const <LowStockRow>[],
    this.updatedAt,
    this.dailyInvoiceCounts = const <int>[],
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

  /// هل أرقام المخزون المنخفض معروفة فعلًا؟ `false` معناها إن تقرير المخزون
  /// لسه بيحمّل أو فشل — والشاشة بتعرض «—» بدل صفر كدّاب.
  final bool lowStockKnown;
  final DrawerSummary? drawer;
  final double previousWeekTotal;
  final double collectedTotal;
  final double creditTotal;
  final List<LowStockRow> lowStock;
  final DateTime? updatedAt;
  final List<int> dailyInvoiceCounts;

  /// إجمالي آخر 7 أيام.
  double get weekTotal =>
      daily.fold<double>(0, (double sum, DailySalesPoint p) => sum + p.total);

  /// نسبة تغيّر الأسبوع مقابل اللي قبله.
  double? get weekChangeRatio {
    if (previousWeekTotal <= 0) return null;
    return (weekTotal - previousWeekTotal) / previousWeekTotal;
  }

  /// متوسط الأسبوع اليومي (خط المتوسط في المخطط).
  double get weekAverage => daily.isEmpty ? 0 : weekTotal / daily.length;

  /// إجمالي المدفوعات مقسوم على طرق الدفع، مع شريحة «آجل» للفواتير غير المدفوعة.
  List<PaymentSlice> get paymentSlices {
    final List<PaymentSlice> out = payments
        .where((PaymentSlice p) => p.method != 'credit')
        .toList(growable: true);
    if (creditTotal > 0) {
      out.add(PaymentSlice(method: 'credit', amount: creditTotal));
    }
    out.sort((PaymentSlice a, PaymentSlice b) => b.amount.compareTo(a.amount));
    return out;
  }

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
        lowStockKnown,
        drawer,
      ];
}
