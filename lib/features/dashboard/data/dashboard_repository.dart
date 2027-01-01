// lib/features/dashboard/data/dashboard_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/utils/logger.dart';
import '../../cash/domain/entities/cash_entities.dart';
import '../../cash/domain/repositories/cash_repository.dart';
import '../domain/entities/dashboard_models.dart';

/// قراءات لوحة التحكم.
///
/// كل استعلام مقيّد بالشركة (وبالفرع والكاشير لو الفلتر شغّال) وبالنافذة
/// الزمنية، فالأرقام على الشاشة بتيجي من الداتا نفسها مش من حساب محلي على
/// قايمة محمّلة جزئياً.
/// الداتا الخام اللي بتيجي من الشبكة، قبل أي تجميع.
class DashboardRawData {
  const DashboardRawData({
    required this.current,
    required this.previous,
    required this.trend,
    required this.previousTrend,
    required this.totals,
    required this.payments,
    required this.items,
    this.credits = const <Map<String, dynamic>>[],
    required this.drawer,
  });

  final List<Map<String, dynamic>> current;
  final List<Map<String, dynamic>> previous;
  final List<Map<String, dynamic>> trend;
  final List<Map<String, dynamic>> previousTrend;
  final Map<String, dynamic>? totals;
  final List<Map<String, dynamic>> payments;
  final List<Map<String, dynamic>> items;

  /// إشعارات دائنة على فواتير الفترة: `sale_id` + `credit_amount`.
  ///
  /// الجزء الدائن بس هو اللي بيقلل اللي على العميل — الجزء النقدي خرج من
  /// الخزنة فعلًا. نفس تعريف `sales_uncollected_total` على السيرفر.
  final List<Map<String, dynamic>> credits;
  final DrawerSummary? drawer;
}

class DashboardRepository {
  DashboardRepository({required SupabaseClient? client, required CashRepository cash})
      : _client = client,
        _cash = cash;

  final SupabaseClient? _client;
  final CashRepository _cash;

  static const int _chunkSize = 150;

  SupabaseClient _requireClient() {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw StateError('DashboardRepository: Supabase client is not available.');
    }
    return client;
  }

  /// كل طلبات الشبكة بتاعة الداشبورد، مرة واحدة.
  ///
  /// مفصولة عن [compose] عشان الشاشة ما تعيدش السحب لما مزوّد أسماء أو أرقام
  /// جانبية يخلص تحميله. قبل كده `load()` كانت بتتنفذ **سبع مرات** في أول
  /// رسم (واحد لكل مزوّد بيتغيّر من «بيحمّل» لـ«داتا»)، وكل مرة بتضرب
  /// ٤ طلبات على `sales` + `dashboard_totals` + `sale_payments` + `sale_items`.
  Future<DashboardRawData> loadSales({
    required String companyId,
    required DashboardPeriod period,
    String? branchId,
    String? cashierUserId,
    String? cashierName,
    String? currentUserId,
    String? currentUserName,
  }) async {
    final SupabaseClient client = _requireClient();

    // مخطط آخر ٧ أيام مستقل عن نافذة الفلترة: بيفضل بيجاوب على نفس السؤال.
    final DateTime today = DateTime.now();
    final DateTime trendFrom =
        DateTime(today.year, today.month, today.day).subtract(const Duration(days: 6));

    // الستة دول **مستقلين عن بعض**: كل واحد عنده مداه وحده، ومحدش بياخد ناتج
    // التاني. كانوا متسلسلين بـ`await` واحد ورا التاني = ٦ رحلات شبكة في
    // سلسلة (≈2.4 ثانية على 400 مللي للطلب)، وهي أطول سلسلة في الشاشة.
    // الأرقام ما بتتغيّرش: نفس الاستعلامات ونفس المدى، بس بالتوازي.
    final List<Object?> first = await Future.wait(<Future<Object?>>[
      _salesIn(
        client,
        companyId: companyId,
        branchId: branchId,
        cashierUserId: cashierUserId,
        from: period.from,
        to: period.to,
      ),
      _salesIn(
        client,
        companyId: companyId,
        branchId: branchId,
        cashierUserId: cashierUserId,
        from: period.previousFrom,
        to: period.previousTo,
      ),
      _salesIn(
        client,
        companyId: companyId,
        branchId: branchId,
        cashierUserId: cashierUserId,
        from: trendFrom,
        to: today,
      ),
      // الأسبوع اللي قبل آخر 7 أيام — أساس مقارنة «مقابل الأسبوع الماضي».
      _salesIn(
        client,
        companyId: companyId,
        branchId: branchId,
        cashierUserId: cashierUserId,
        from: trendFrom.subtract(const Duration(days: 7)),
        to: trendFrom.subtract(const Duration(milliseconds: 1)),
      ),
      // Server-side totals for the numbers a company sees as money: the row
      // based sums below are capped by PostgREST's row limit, so a company past
      // the cap would see a smaller total with nothing to say it was cut off.
      // Only used when no cashier filter is active — the function has no
      // per-cashier parameter, so its numbers would ignore that filter.
      if (cashierUserId == null)
        _dashboardTotals(
          client,
          companyId: companyId,
          branchId: branchId,
          from: period.from,
          to: period.to,
        )
      else
        Future<Map<String, dynamic>?>.value(null),
      // كارت الدرج مستقل عن كل اللي فوق.
      _drawer(
        companyId: companyId,
        cashierUserId: cashierUserId ?? currentUserId,
        cashierName: cashierName ?? currentUserName ?? 'الكاشير',
      ),
    ]);

    final List<Map<String, dynamic>> current =
        first[0]! as List<Map<String, dynamic>>;
    final List<Map<String, dynamic>> previous =
        first[1]! as List<Map<String, dynamic>>;
    final List<Map<String, dynamic>> trend =
        first[2]! as List<Map<String, dynamic>>;
    final List<Map<String, dynamic>> previousTrend =
        first[3]! as List<Map<String, dynamic>>;
    final Map<String, dynamic>? totals = first[4] as Map<String, dynamic>?;
    final DrawerSummary? drawer = first[5] as DrawerSummary?;

    // الدفعات والبنود محتاجة `saleIds` من الفواتير اللي فوق — فبيجوا بعدها،
    // لكن **مع بعض** مش واحد ورا التاني.
    final List<String> saleIds = current
        .where((Map<String, dynamic> row) => row['status'] == 'confirmed')
        .map((Map<String, dynamic> row) => '${row['id']}')
        .toList(growable: false);
    final List<Object?> second = await Future.wait(<Future<Object?>>[
      _paymentsFor(client, saleIds),
      _itemsFor(client, saleIds),
      _creditsFor(client, saleIds),
    ]);
    final List<Map<String, dynamic>> payments =
        second[0]! as List<Map<String, dynamic>>;
    final List<Map<String, dynamic>> items =
        second[1]! as List<Map<String, dynamic>>;
    final List<Map<String, dynamic>> credits =
        second[2]! as List<Map<String, dynamic>>;

    return DashboardRawData(
      current: current,
      previous: previous,
      trend: trend,
      previousTrend: previousTrend,
      totals: totals,
      payments: payments,
      items: items,
      credits: credits,
      drawer: drawer,
    );
  }

  /// تجميع اللقطة من الداتا الخام + الأسماء والأرقام الجانبية.
  ///
  /// **مفيش شبكة هنا.** نفس كود التجميع اللي كان جوه `load()`، منقول بالحرف.
  DashboardSnapshot compose({
    required DashboardRawData raw,
    required DashboardPeriod period,
    required Map<String, String> productNames,
    required Map<String, String> customerNames,
    required double receivables,
    required int receivablesCustomers,
    required int lowStockCount,
    required int outOfStockCount,
    required List<LowStockRow> lowStock,
    bool lowStockKnown = true,
    /// وقت الداتا. `null` = السحب ده لسه حاصل دلوقتي؛ لو الشاشة بتعرض نسخة
    /// محفوظة على الجهاز، بيتحط وقت حفظها عشان السطر ما يقولش «آخر تحديث»
    /// والوقت الحالي.
    DateTime? updatedAt,
  }) {
    final List<Map<String, dynamic>> current = raw.current;
    final List<Map<String, dynamic>> previous = raw.previous;
    final List<Map<String, dynamic>> trend = raw.trend;
    final List<Map<String, dynamic>> previousTrend = raw.previousTrend;
    final Map<String, dynamic>? totals = raw.totals;
    DrawerSummary? drawer = raw.drawer;

    final List<Map<String, dynamic>> confirmed = current
        .where((Map<String, dynamic> row) => row['status'] == 'confirmed')
        .toList(growable: false);
    final List<Map<String, dynamic>> confirmedPrevious = previous
        .where((Map<String, dynamic> row) => row['status'] == 'confirmed')
        .toList(growable: false);

    final List<Map<String, dynamic>> payments = raw.payments;
    final Map<String, String> methodBySale = <String, String>{};
    for (final Map<String, dynamic> row in payments) {
      final String saleId = '${row['sale_id']}';
      methodBySale.putIfAbsent(saleId, () => '${row['payment_method'] ?? ''}');
    }

    final Map<String, double> paymentsByMethod = <String, double>{};
    for (final Map<String, dynamic> row in payments) {
      final String method = '${row['payment_method'] ?? ''}';
      final String key = method.isEmpty ? 'other' : method;
      paymentsByMethod[key] = (paymentsByMethod[key] ?? 0) + _asDouble(row['amount']);
    }

    final List<Map<String, dynamic>> items = raw.items;
    final Map<String, double> revenueByProduct = <String, double>{};
    final Map<String, double> qtyByProduct = <String, double>{};
    for (final Map<String, dynamic> row in items) {
      final String productId = '${row['product_id']}';
      revenueByProduct[productId] =
          (revenueByProduct[productId] ?? 0) + _asDouble(row['line_total']);
      qtyByProduct[productId] =
          (qtyByProduct[productId] ?? 0) + _asDouble(row['quantity']);
    }
    final List<TopProductRow> topProducts = revenueByProduct.entries
        .map((MapEntry<String, double> e) => TopProductRow(
              productId: e.key,
              name: productNames[e.key] ?? 'صنف محذوف',
              revenue: e.value,
              quantity: qtyByProduct[e.key] ?? 0,
            ))
        .toList()
      ..sort((TopProductRow a, TopProductRow b) => b.revenue.compareTo(a.revenue));

    final List<RecentInvoiceRow> recent = confirmed
        // الجدول بيطول مع الشاشة، فبنجهّز صفوف أكتر وبيتعرض منها اللي يسع.
        .take(30)
        .map((Map<String, dynamic> row) {
          final String id = '${row['id']}';
          final String? customerId = row['customer_id'] as String?;
          return RecentInvoiceRow(
            id: id,
            number: '${row['invoice_number'] ?? '—'}',
            customerName: (customerId == null ? null : customerNames[customerId]) ?? 'عميل نقدي',
            at: _asDate(row['sale_date'] ?? row['created_at']),
            method: methodBySale[id] ?? 'credit',
            status: '${row['status']}',
            total: _asDouble(row['total']),
            paidAmount: _asDouble(row['paid_amount']),
            paymentStatus: '${row['payment_status'] ?? ''}',
          );
        })
        .toList(growable: false);

    final List<DailySalesPoint> daily = _dailySeries(trend, days: 7);
    final List<int> dailyInvoiceCounts = _dailyCounts(trend, days: 7);


    // فواتير الوردية ومتوسطها: من نفس صفوف الفترة المحمّلة، مفلترة على وقت
    // فتح الوردية والكاشير صاحبها — بدون استعلام إضافي.
    if (drawer != null) {
      final List<Map<String, dynamic>> shiftSales = confirmed
          .where((Map<String, dynamic> row) =>
              _asDate(row['sale_date'] ?? row['created_at'])
                  .isAfter(drawer!.openedAt))
          .toList(growable: false);
      final double shiftTotal = shiftSales.fold<double>(
          0, (double sum, Map<String, dynamic> row) => sum + _asDouble(row['total']));
      drawer = DrawerSummary(
        cashierName: drawer.cashierName,
        openedAt: drawer.openedAt,
        openingBalance: drawer.openingBalance,
        cashIn: drawer.cashIn,
        cashOut: drawer.cashOut,
        expected: drawer.expected,
        counted: drawer.counted,
        difference: drawer.difference,
        isOpen: drawer.isOpen,
        invoiceCount: shiftSales.length,
        averageInvoice: shiftSales.isEmpty ? 0 : shiftTotal / shiftSales.length,
      );
    }

    final double collectedTotal = confirmed.fold<double>(
        0, (double sum, Map<String, dynamic> row) => sum + _asDouble(row['paid_amount']));
    final double salesTotal = confirmed.fold<double>(
        0, (double sum, Map<String, dynamic> row) => sum + _asDouble(row['total']));

    // Numbers from the server replace the locally summed ones when it answers.
    final Map<String, dynamic>? periodTotals = _totalsBlock(totals, 'period');
    final Map<String, dynamic>? previousTotals = _totalsBlock(totals, 'previous');
    final List<DailySalesPoint>? serverDaily = _totalsDaily(totals);
    final List<int>? serverDailyCounts = _totalsDailyCounts(totals);
    final List<PaymentSlice>? serverPayments = _totalsPayments(totals);
    final List<TopProductRow>? serverTopProducts = _totalsTopProducts(totals);

    final double effectiveSalesTotal =
        periodTotals == null ? salesTotal : _asDouble(periodTotals['sales_total']);
    final double effectiveCollected =
        periodTotals == null ? collectedTotal : _asDouble(periodTotals['paid_total']);

    // «آجل» في رسم طرق الدفع = غير المحصل على فواتير الفترة، **بعد** الإشعارات
    // الدائنة. قبل كده كان (إجمالي − محصّل)، وده كان بيزوّد الرقم بالجزء الدائن
    // اللي المحاسب شافه: ١٦٤ في اللوحة بدل ٦٤ في كارت الفواتير لنفس الشركة.
    // نفس تعريف `sales_uncollected_total` على السيرفر: الجزء الدائن بس هو اللي
    // بيقلل اللي على العميل، والجزء النقدي خرج من الخزنة فعلًا.
    final Map<String, double> creditBySale = <String, double>{};
    for (final Map<String, dynamic> row in raw.credits) {
      final String saleId = '${row['sale_id']}';
      creditBySale[saleId] =
          (creditBySale[saleId] ?? 0) + _asDouble(row['credit_amount']);
    }
    double grossDue = 0;
    double creditsApplied = 0;
    for (final Map<String, dynamic> row in confirmed) {
      final double due =
          _asDouble(row['total']) - _asDouble(row['paid_amount']);
      if (due <= 0) continue;
      grossDue += due;
      final double credit = creditBySale['${row['id']}'] ?? 0;
      creditsApplied += credit < due ? credit : due;
    }
    final double periodCredit =
        grossDue - creditsApplied > 0 ? grossDue - creditsApplied : 0;

    return DashboardSnapshot(
      period: period,
      salesTotal: effectiveSalesTotal,
      previousSalesTotal: previousTotals == null
          ? confirmedPrevious.fold<double>(
              0, (double sum, Map<String, dynamic> row) => sum + _asDouble(row['total']))
          : _asDouble(previousTotals['sales_total']),
      invoiceCount: periodTotals == null
          ? confirmed.length
          : (periodTotals['invoices'] as num?)?.toInt() ?? confirmed.length,
      previousInvoiceCount: previousTotals == null
          ? confirmedPrevious.length
          : (previousTotals['invoices'] as num?)?.toInt() ?? confirmedPrevious.length,
      daily: serverDaily ?? daily,
      payments: serverPayments ??
          (paymentsByMethod.entries
              .map((MapEntry<String, double> e) =>
                  PaymentSlice(method: e.key, amount: e.value))
              .toList()
            ..sort((PaymentSlice a, PaymentSlice b) => b.amount.compareTo(a.amount))),
      topProducts: serverTopProducts ?? topProducts.take(5).toList(growable: false),
      recent: recent,
      receivables: receivables,
      receivablesCustomers: receivablesCustomers,
      lowStockCount: lowStockCount,
      outOfStockCount: outOfStockCount,
      lowStockKnown: lowStockKnown,
      drawer: drawer,
      previousWeekTotal: previousTrend
          .where((Map<String, dynamic> row) => row['status'] == 'confirmed')
          .fold<double>(
              0, (double sum, Map<String, dynamic> row) => sum + _asDouble(row['total'])),
      collectedTotal: effectiveCollected,
      creditTotal: periodCredit,
      lowStock: lowStock,
      updatedAt: updatedAt ?? DateTime.now(),
      dailyInvoiceCounts: serverDailyCounts ?? dailyInvoiceCounts,
    );
  }


  // ---------------------------------------------------------------------------
  // Server-side totals
  // ---------------------------------------------------------------------------

  /// Calls `dashboard_totals`, or returns null when it cannot be used.
  ///
  /// The function is optional: a project that has not run the migration yet
  /// answers with PGRST202 and the dashboard falls back to the sums it
  /// computes from loaded rows. A failure here must never break the screen.
  Future<Map<String, dynamic>?> _dashboardTotals(
    SupabaseClient client, {
    required String companyId,
    required String? branchId,
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final dynamic result = await client.rpc(
        'dashboard_totals',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_branch_id': branchId,
          'p_from': from.toUtc().toIso8601String(),
          'p_to': to.toUtc().toIso8601String(),
        },
      );
      if (result is Map<String, dynamic>) return result;
      if (result is Map) return result.cast<String, dynamic>();
      return null;
    } on Object catch (error) {
      AppLogger.warning(
        'dashboard_totals غير متاح، هنحسب من الصفوف المحمّلة: $error',
      );
      return null;
    }
  }

  static Map<String, dynamic>? _totalsBlock(
    Map<String, dynamic>? totals,
    String key,
  ) {
    final Object? block = totals?[key];
    if (block is Map<String, dynamic>) return block;
    if (block is Map) return block.cast<String, dynamic>();
    return null;
  }

  static List<DailySalesPoint>? _totalsDaily(Map<String, dynamic>? totals) {
    final Object? raw = totals?['daily'];
    if (raw is! List || raw.isEmpty) return null;
    final List<DailySalesPoint> points = <DailySalesPoint>[];
    for (final Object? item in raw) {
      if (item is! Map) continue;
      final DateTime? day = DateTime.tryParse('${item['day']}');
      if (day == null) continue;
      points.add(DailySalesPoint(
        day: day,
        total: _asDouble(item['sales_total']),
      ));
    }
    if (points.isEmpty) return null;
    points.sort((DailySalesPoint a, DailySalesPoint b) => a.day.compareTo(b.day));
    return points;
  }

  static List<int>? _totalsDailyCounts(Map<String, dynamic>? totals) {
    final Object? raw = totals?['daily'];
    if (raw is! List || raw.isEmpty) return null;
    final List<int> counts = <int>[];
    for (final Object? item in raw) {
      if (item is! Map) continue;
      if (DateTime.tryParse('${item['day']}') == null) continue;
      counts.add((item['invoices'] as num?)?.toInt() ?? 0);
    }
    return counts.isEmpty ? null : counts;
  }

  static List<PaymentSlice>? _totalsPayments(Map<String, dynamic>? totals) {
    final Object? raw = totals?['payments'];
    if (raw is! List) return null;
    final List<PaymentSlice> slices = <PaymentSlice>[];
    for (final Object? item in raw) {
      if (item is! Map) continue;
      final String method = '${item['method'] ?? ''}';
      slices.add(PaymentSlice(
        method: method.isEmpty ? 'other' : method,
        amount: _asDouble(item['amount']),
      ));
    }
    if (slices.isEmpty) return null;
    slices.sort((PaymentSlice a, PaymentSlice b) => b.amount.compareTo(a.amount));
    return slices;
  }

  static List<TopProductRow>? _totalsTopProducts(Map<String, dynamic>? totals) {
    final Object? raw = totals?['top_products'];
    if (raw is! List || raw.isEmpty) return null;
    final List<TopProductRow> rows = <TopProductRow>[];
    for (final Object? item in raw) {
      if (item is! Map) continue;
      rows.add(TopProductRow(
        productId: '${item['product_id'] ?? ''}',
        name: '${item['name'] ?? 'صنف محذوف'}',
        revenue: _asDouble(item['revenue']),
        quantity: _asDouble(item['quantity']),
      ));
    }
    return rows.isEmpty ? null : rows;
  }

  Future<List<Map<String, dynamic>>> _salesIn(
    SupabaseClient client, {
    required String companyId,
    required String? branchId,
    required String? cashierUserId,
    required DateTime from,
    required DateTime to,
  }) async {
    var query = client
        .from('sales')
        .select(
          'id, invoice_number, total, status, paid_amount, payment_status, '
          'customer_id, created_by, sale_date, created_at',
        )
        .eq('company_id', companyId)
        .gte('sale_date', from.toUtc().toIso8601String())
        .lte('sale_date', to.toUtc().toIso8601String());
    if (branchId != null) {
      query = query.eq('branch_id', branchId);
    }
    if (cashierUserId != null) {
      query = query.eq('created_by', cashierUserId);
    }
    final List<Map<String, dynamic>> rows =
        await query.order('sale_date', ascending: false);
    return rows;
  }

  Future<List<Map<String, dynamic>>> _paymentsFor(
    SupabaseClient client,
    List<String> saleIds,
  ) async {
    if (saleIds.isEmpty) return const <Map<String, dynamic>>[];
    final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
    for (int i = 0; i < saleIds.length; i += _chunkSize) {
      final int end = i + _chunkSize < saleIds.length ? i + _chunkSize : saleIds.length;
      final List<Map<String, dynamic>> page = await client
          .from('sale_payments')
          .select('sale_id, amount, payment_method')
          .inFilter('sale_id', saleIds.sublist(i, end));
      rows.addAll(page);
    }
    return rows;
  }

  Future<List<Map<String, dynamic>>> _itemsFor(
    SupabaseClient client,
    List<String> saleIds,
  ) async {
    if (saleIds.isEmpty) return const <Map<String, dynamic>>[];
    final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
    for (int i = 0; i < saleIds.length; i += _chunkSize) {
      final int end = i + _chunkSize < saleIds.length ? i + _chunkSize : saleIds.length;
      final List<Map<String, dynamic>> page = await client
          .from('sale_items')
          .select('sale_id, product_id, quantity, line_total')
          .inFilter('sale_id', saleIds.sublist(i, end));
      rows.addAll(page);
    }
    return rows;
  }

  Future<List<Map<String, dynamic>>> _creditsFor(
    SupabaseClient client,
    List<String> saleIds,
  ) async {
    if (saleIds.isEmpty) return const <Map<String, dynamic>>[];
    final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
    for (int i = 0; i < saleIds.length; i += _chunkSize) {
      final int end = i + _chunkSize < saleIds.length ? i + _chunkSize : saleIds.length;
      final List<Map<String, dynamic>> page = await client
          .from('sale_returns')
          .select('sale_id, credit_amount')
          .eq('status', 'confirmed')
          .inFilter('sale_id', saleIds.sublist(i, end));
      rows.addAll(page);
    }
    return rows;
  }

  Future<DrawerSummary?> _drawer({
    required String companyId,
    required String? cashierUserId,
    required String cashierName,
  }) async {
    if (cashierUserId == null) return null;
    final Shift? shift = await _cash.getActiveShift(companyId, cashierUserId);
    if (shift == null) return null;
    final List<CashTransaction> transactions = await _cash.listTransactions(
      companyId: companyId,
      shiftId: shift.id,
      limit: 10000,
    );
    double cashIn = 0;
    double cashOut = 0;
    for (final CashTransaction t in transactions) {
      if (t.direction == CashDirection.inFlow) {
        cashIn += t.amount;
      } else {
        cashOut += t.amount;
      }
    }
    final double expected = shift.openingBalance + cashIn - cashOut;
    return DrawerSummary(
      cashierName: cashierName,
      openedAt: shift.openedAt,
      openingBalance: shift.openingBalance,
      cashIn: cashIn,
      cashOut: cashOut,
      expected: expected,
      counted: shift.actualClosingBalance,
      difference: shift.difference,
      isOpen: shift.closedAt == null,
    );
  }

  List<DailySalesPoint> _dailySeries(
    List<Map<String, dynamic>> rows, {
    required int days,
  }) {
    final DateTime today = DateTime.now();
    final DateTime firstDay = DateTime(today.year, today.month, today.day)
        .subtract(Duration(days: days - 1));
    final List<DailySalesPoint> points = <DailySalesPoint>[];
    for (int i = 0; i < days; i++) {
      final DateTime day = firstDay.add(Duration(days: i));
      double total = 0;
      for (final Map<String, dynamic> row in rows) {
        if (row['status'] != 'confirmed') continue;
        final DateTime at = _asDate(row['sale_date'] ?? row['created_at']).toLocal();
        if (at.year == day.year && at.month == day.month && at.day == day.day) {
          total += _asDouble(row['total']);
        }
      }
      points.add(DailySalesPoint(day: day, total: total));
    }
    return points;
  }

  List<int> _dailyCounts(List<Map<String, dynamic>> rows, {required int days}) {
    final DateTime today = DateTime.now();
    final DateTime firstDay = DateTime(today.year, today.month, today.day)
        .subtract(Duration(days: days - 1));
    final List<int> counts = <int>[];
    for (int i = 0; i < days; i++) {
      final DateTime day = firstDay.add(Duration(days: i));
      int count = 0;
      for (final Map<String, dynamic> row in rows) {
        if (row['status'] != 'confirmed') continue;
        final DateTime at = _asDate(row['sale_date'] ?? row['created_at']).toLocal();
        if (at.year == day.year && at.month == day.month && at.day == day.day) {
          count++;
        }
      }
      counts.add(count);
    }
    return counts;
  }

  static double _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }

  static DateTime _asDate(Object? value) {
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value)?.toLocal() ?? DateTime.now();
    return DateTime.now();
  }
}
