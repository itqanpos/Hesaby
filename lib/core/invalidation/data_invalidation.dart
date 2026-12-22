// lib/core/invalidation/data_invalidation.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/accounting/presentation/providers/accounting_providers.dart';
import '../../features/cash/presentation/providers/cash_providers.dart';
import '../../features/custody/presentation/providers/custody_providers.dart'
    as custody;
import '../../features/dashboard/presentation/providers/dashboard_providers.dart';
import '../../features/cash/presentation/providers/cash_report_providers.dart';
import '../../features/inventory/presentation/providers/inventory_providers.dart';
import '../../features/reports/presentation/providers/reports_providers.dart';
import '../../features/purchases/presentation/providers/purchase_providers.dart';
import '../../features/sales/presentation/providers/sales_providers.dart';
import '../../features/suppliers/presentation/providers/supplier_stats_providers.dart';
import '../../features/warehouses/presentation/providers/pos_warehouse_provider.dart';

/// Central invalidation helpers.
///
/// Every write operation that changes data visible on another screen must
/// call the matching helper below *after* the write succeeds. Riverpod then
/// rebuilds every affected provider on the next frame, so no screen shows
/// stale data after a sale, purchase, product edit, etc.
///
/// Why this exists:
///   The app does not use realtime subscriptions. Providers cache their
///   result until invalidated. When a mutation happens — usually inside a
///   dialog that belongs to a feature the user is not currently looking at
///   — the screens that read the mutated data must be told to refetch.
///   Doing this centrally avoids the "forgot to invalidate X" class of bugs.
///
/// Family providers are invalidated wholesale via `ref.invalidate(family)`:
/// Riverpod 2.x clears every instance, which is exactly what we want after
/// a write (all period variations are now stale).
abstract final class DataInvalidation {
  // ---------------------------------------------------------------------------
  // Accounting (اليومية والتقارير)
  // ---------------------------------------------------------------------------

  /// كل شاشة بتقرا القيود أو بتجمّع منها.
  ///
  /// إلغاء فاتورة أو تأكيد مرتجع بيولّد قيد عكسي في القاعدة، لكن الشاشة كانت
  /// بتفضل على «54 قيد / قيود معكوسة 0» لحد ما المستخدم يعمل refresh بإيده،
  /// لأن مفيش أي حاجة بتقول للشاشة إن القيود اتغيرت. القايمة دي هي اللي
  /// بتقولها.
  static final List<ProviderOrFamily> _accountingProviders =
      <ProviderOrFamily>[
    journalProvider,
    entryLinesProvider,
    trialBalanceProvider,
    balanceSheetProvider,
    incomeStatementProvider,
    vatReportProvider,
    glAccountsProvider,
    openingBalancesProvider,
    // القيود اللي فشلت في الترحيل بتتحرك مع نفس الحركات.
    postingErrorsProvider,
  ];

  static void _afterAccountingChange(WidgetRef ref) {
    for (final ProviderOrFamily provider in _accountingProviders) {
      ref.invalidate(provider);
    }
  }

  static void _afterAccountingChangeFromNotifier(Ref ref) {
    for (final ProviderOrFamily provider in _accountingProviders) {
      ref.invalidate(provider);
    }
  }

  // ---------------------------------------------------------------------------
  // Sale
  // ---------------------------------------------------------------------------

  /// After a sale is created, confirmed, cancelled, or a sale return is
  /// confirmed/cancelled.
  ///
  /// Affected screens:
  /// * Sales list (`salesProvider`).
  /// * Customer list + statement + payments (balance moved).
  /// * Dashboard: low stock, receivables.
  /// * Reports: sales summary, top products, top customers, cashier,
  ///   profit & loss, customer aging, stock valuation, dead stock.
  /// Providers that go stale when a sale moves (confirmed, cancelled, paid).
  static final List<ProviderOrFamily> _saleProviders = <ProviderOrFamily>[
    // ---- Sales feature ----
    salesProvider,
    customersProvider,
    customerStatementProvider,
    customerPaymentsProvider,
    returnsProvider,
    // كروت «اليوم» و«هذا الشهر» و«غير محصل» في شاشة فواتير البيع بتقرا من
    // RPC `dashboard_totals` و`sales_uncollected_total`، وكانت بتفضل بأرقام
    // قبل البيع لحد ما المستخدم يعمل ريفريش بنفسه. الفاتورة تظهر في القايمة
    // فوق والكارت واقف على رقمه القديم.
    salesDayMonthTotalsProvider,
    salesUncollectedTotalsProvider,
    // ---- Inventory feature ----
    // The sale wrote a stock movement, so the balances the POS tiles read are
    // stale until these are refetched. Without this the tile keeps showing the
    // pre-sale quantity until a full reload, and a product that just sold out
    // still looks available. A cancellation writes the opposite movement, so
    // the same list has to be refreshed there too.
    inventoryBalancesProvider,
    stockMovementsProvider,
    // ---- Reports feature ----
    lowStockProvider,
    receivablesProvider,
    customerAgingProvider,
    salesSummaryProvider,
    topProductsProvider,
    topCustomersProvider,
    salesByCashierProvider,
    profitLossProvider,
    // «الربح من كل منتج» كان ناقص من القايمة دي: بيع جديد مكانش بيحدّثه،
    // فالتقرير يفضل بأرقام قبل البيع لحد ما الشاشة تتقفل وتتفتح.
    productProfitProvider,
    stockValuationProvider,
    deadStockProvider,
  ];

  static void afterSale(WidgetRef ref) {
    _afterAccountingChange(ref);
    // ---- Sales feature ----
    ref.invalidate(salesProvider);
    ref.invalidate(customersProvider);
    ref.invalidate(customerStatementProvider);
    ref.invalidate(customerPaymentsProvider);
    ref.invalidate(returnsProvider);
    ref.invalidate(salesDayMonthTotalsProvider);
    ref.invalidate(salesUncollectedTotalsProvider);

    // ---- Inventory feature ----
    // The sale wrote a stock movement, so the balances the POS tiles read are
    // stale until these are refetched. Without this the tile keeps showing the
    // pre-sale quantity until a full reload, and a product that just sold out
    // still looks available. القايمة كلها (مش رصيد الفرع بس) عشان شارة
    // المخزن المختار تتنفّض كمان.
    for (final ProviderOrFamily provider in _stockProviders) {
      ref.invalidate(provider);
    }

    // ---- Reports feature ----
    ref.invalidate(lowStockProvider);
    ref.invalidate(receivablesProvider);
    ref.invalidate(customerAgingProvider);
    ref.invalidate(salesSummaryProvider);
    ref.invalidate(topProductsProvider);
    ref.invalidate(topCustomersProvider);
    ref.invalidate(salesByCashierProvider);
    ref.invalidate(profitLossProvider);
    ref.invalidate(productProfitProvider);
    ref.invalidate(stockValuationProvider);
    ref.invalidate(deadStockProvider);

    _afterCashMovement(ref);
  }

  /// نفس [afterSale] لكن من notifier (بيمسك `Ref` مش `WidgetRef`).
  ///
  /// **القاعدة:** النوتيفاير ما بينضّفش نفسه؛ اللي ناداه هو اللي ينضّفه بعد
  /// ما يرجع. تنضيف النوتيفاير لنفسه وهو لسه شغال بيهدّ حالته من تحته،
  /// والصح إن الشاشة تعمل `ref.invalidate` بعد الـ`await`، أو النوتيفاير
  /// يعمل `refresh()` لنفسه في الآخر زي ما هو مكتوب هنا.
  static void afterSaleFromNotifier(Ref ref) {
    _afterAccountingChangeFromNotifier(ref);
    for (final ProviderOrFamily provider in _saleProviders) {
      // The notifier that calls this *is* `salesProvider`. Invalidating it from
      // inside itself is what Riverpod forbids ("a provider cannot depend on
      // itself") and it asserts in debug; the caller reloads the list itself.
      if (provider == salesProvider) continue;
      ref.invalidate(provider);
    }
    // نفس قايمة المخزون: رصيد المخزن المختار وشارة نقطة البيع.
    for (final ProviderOrFamily provider in _stockProviders) {
      ref.invalidate(provider);
    }
    for (final ProviderOrFamily provider in _cashProviders) {
      ref.invalidate(provider);
    }
  }

  // ---------------------------------------------------------------------------
  // Product
  // ---------------------------------------------------------------------------

  /// After a product is created, updated, deleted, or its units change.
  static void afterProductChange(WidgetRef ref) {
    ref.invalidate(lowStockProvider);
    ref.invalidate(stockValuationProvider);
    ref.invalidate(deadStockProvider);
    ref.invalidate(topProductsProvider);
    ref.invalidate(profitLossProvider);
    // Sales list shows product names on each row — refresh so renames are
    // reflected without a full page reload.
    ref.invalidate(salesProvider);
  }

  // ---------------------------------------------------------------------------
  // Customer
  // ---------------------------------------------------------------------------

  /// After a customer is created, updated, deleted, or a standalone payment
  /// or adjustment is recorded.
  static void afterCustomerChange(WidgetRef ref) {
    ref.invalidate(customersProvider);
    ref.invalidate(customerStatementProvider);
    ref.invalidate(customerPaymentsProvider);
    ref.invalidate(receivablesProvider);
    ref.invalidate(customerAgingProvider);
    ref.invalidate(topCustomersProvider);
    ref.invalidate(salesProvider);

    _afterCashMovement(ref);
  }

  // ---------------------------------------------------------------------------
  // Purchase / supplier
  // ---------------------------------------------------------------------------

  /// Providers that go stale when a purchase moves.
  ///
  /// `supplierBalancesProvider` is the one that used to be missed: confirming
  /// a purchase left the supplier list showing the old balance (100 instead of
  /// 110) until a full reload, which reads as "the supplier balance is wrong".
  ///
  /// **`purchasesProvider` آخر القايمة عن قصد.** الـnotifier اللي بينادي
  /// [afterPurchaseFromNotifier] هو نفسه `purchasesProvider`، وإبطال المزوّد
  /// من جوه نفسه مش مسموح في Riverpod («a provider cannot depend on itself»).
  /// لو حصل قبل الباقي بيمنع الحلقة كلها من إنها تكمل، فمزوّدات المخزون
  /// (رصيد المخزن وشارة نقطة البيع) ماكانتش بتتنفّض وشارة الكمية تفضل على
  /// رقم قبل الشراء لحد reload كامل. الترتيب ده + التخطي في الدالة تحت
  /// بيضمنوا إن أي رمي محتمل يحصل بعد ما الباقي اتنفّض.
  static final List<ProviderOrFamily> _purchaseProviders = <ProviderOrFamily>[
    supplierBalancesProvider,
    lowStockProvider,
    stockValuationProvider,
    deadStockProvider,
    payablesProvider,
    supplierAgingProvider,
    profitLossProvider,
    productProfitProvider,
    // Confirming a purchase writes stock movements, so the inventory screens
    // are stale too.
    inventoryBalancesProvider,
    stockMovementsProvider,
    // وده اللي كان ناقص: الشراء بيكتب حركة مخزون، وشارة نقطة البيع بتقرا
    // `warehouse_balances` (رصيد المخزن المختار) مش رصيد الفرع. القايمة دي
    // كانت بتنفّض رصيد الفرع وبس، فالشارة تفضل على رقم قبل الشراء لحد reload
    // كامل — نفس باج طارق على 815 بس جاي من مسار الشراء بدل التحويل.
    warehouseStockProvider,
    posStockMapProvider,
    // الأخير عن قصد — شوف التعليق فوق القايمة.
    purchasesProvider,
  ];

  /// After a purchase is created, updated, deleted, or a supplier payment
  /// is recorded.
  static void afterPurchase(WidgetRef ref) {
    _afterAccountingChange(ref);
    for (final ProviderOrFamily provider in _purchaseProviders) {
      ref.invalidate(provider);
    }
    _afterCashMovement(ref);
  }

  /// Same as [afterPurchase] but for a notifier, which holds a `Ref` rather
  /// than a `WidgetRef`. Both invalidate the same list.
  static void afterPurchaseFromNotifier(Ref ref) {
    _afterAccountingChangeFromNotifier(ref);
    for (final ProviderOrFamily provider in _purchaseProviders) {
      // الـnotifier اللي بينادي الدالة دي *هو* `purchasesProvider`: إبطاله من
      // جوه نفسه بيرمي «a provider cannot depend on itself» في أي بناء فيه
      // assertions (debug/profile وكل التستات)، وبيمنع باقي القايمة من إنها
      // تتنفّض. الشاشة بتعمل `_reload()` بنفسها بعد كده، فمفيش داعي نبطله
      // من هنا. نفس الحماية موجودة في [afterSaleFromNotifier].
      if (provider == purchasesProvider) continue;
      ref.invalidate(provider);
    }
    for (final ProviderOrFamily provider in _cashProviders) {
      ref.invalidate(provider);
    }
  }

  // ---------------------------------------------------------------------------
  // Stock (any path that writes a stock movement)
  // ---------------------------------------------------------------------------

  /// Providers that go stale whenever a stock movement is written, whoever
  /// wrote it: a purchase saved already confirmed, a custody hand-over or
  /// return, a transfer between warehouses, an adjustment.
  ///
  /// `inventoryBalancesProvider` is the one that matters most: it is a
  /// non-autoDispose family and it is what every quantity badge reads (POS
  /// results, POS tiles, inventory screen, purchase search). A write path that
  /// forgets to invalidate it leaves the POS showing the pre-write quantity for
  /// the rest of the session — an item that was out still reads 0 after it was
  /// bought, and closing/reopening a home-screen PWA often just resumes the
  /// suspended page, so it looks permanent to the user.
  static final List<ProviderOrFamily> _stockProviders = <ProviderOrFamily>[
    inventoryBalancesProvider,
    stockMovementsProvider,
    // رصيد المخزن المختار وشارة الكارت في نقطة البيع: البادج بيقرا من
    // `warehouse_balances` مش من `inventory_balances` بتاع الفرع، فالحركة
    // كانت بتنفّض رصيد الفرع وتسيب شارة المخزن على رقم قبل البيع لحد reload
    // كامل (باج طارق على 815: 26960 → 26959 والشارة واقفة). الاتنين لازم
    // يتنفّضوا مع بعض.
    warehouseStockProvider,
    posStockMapProvider,
    // العهدة عندها `warehouseStockProvider` تاني (قايمة أصناف مش خريطة)،
    // ودايلوج التحويل بيقرا منه المتاح في المخزن اللي بنحوّل منه. من غير
    // السطر ده التحويل بيكتب الحركة والدايلوج بيفضل على رقم قبل التحويل.
    custody.warehouseStockProvider,
    lowStockProvider,
    stockValuationProvider,
    deadStockProvider,
    topProductsProvider,
    productProfitProvider,
    profitLossProvider,
  ];

  static void afterStockMovement(WidgetRef ref) {
    for (final ProviderOrFamily provider in _stockProviders) {
      ref.invalidate(provider);
    }
  }

  /// Same as [afterStockMovement] but for a notifier, which holds a `Ref`.
  static void afterStockMovementFromNotifier(Ref ref) {
    for (final ProviderOrFamily provider in _stockProviders) {
      ref.invalidate(provider);
    }
  }

  // ---------------------------------------------------------------------------
  // Cash
  // ---------------------------------------------------------------------------

  /// كل حاجة بتتغيّر لما فلوس تتحرك في الخزنة أو الوردية.
  ///
  /// الخزنة بتكاش رصيدها وقايمة حركاتها، والورديات بتحسب الدرج. قبل كده كل
  /// شاشة كانت بتنضّف قايمة مختلفة بإيديها — `cash_register_page` 7 مزوّدات،
  /// `close_shift_dialog` 8، `shifts_page` 3 — وكل واحدة ناقصة حاجة:
  /// `cashReportsProvider` كان ناقص من التلاتة، فتقفيل وردية أو مصروف بيسيب
  /// تقرير الخزنة على أرقامه القديمة لحد ما الشاشة تتقفل وتتفتح.
  /// `treasuryBalancesProvider` و`drawerCashProvider` و`cashDayTotalsProvider`
  /// و`openShiftsProvider` كانوا ناقصين من شاشة الخزنة نفسها.
  ///
  /// القايمة هنا **واحدة**، وأي شاشة بتكتب فلوس بتنادي `afterCashMovement`
  /// أو `afterShiftChange` — مش `ref.invalidate` لمزوّد أو اتنين. المزوّد
  /// اللي بيتنسى ما بيبانش كخطأ، بيبان كرقم قديم على شاشة تانية بعد ساعة.
  static final List<ProviderOrFamily> _cashProviders = <ProviderOrFamily>[
    // الرصيد والحركات.
    cashOverviewProvider,
    cashTransactionsProvider,
    treasuryBalancesProvider,
    drawerCashProvider,
    cashAccountsProvider,
    cashCategoriesProvider,
    // الورديات.
    activeShiftProvider,
    todayShiftsProvider,
    openShiftsProvider,
    shiftByIdProvider,
    shiftTransactionsProvider,
    // تقارير الخزنة بالمدى الزمني.
    cashReportsProvider,
    cashDayTotalsProvider,
    // كارت «ملخص الوردية» في الداشبورد بيقرا حركات الوردية من نفس الجدول،
    // وكان بيفضل على أرقامه القديمة بعد أي بيع أو مرتجع أو مصروف لحد ما
    // المستخدم يعمل إعادة تحميل كاملة. المرتجع النقدي بالذات كان بيتسجل في
    // القاعدة (حركة out مربوطة بالوردية) والداشبورد لسه بيقول مرتجعات 0.
    dashboardSalesProvider,
  ];

  /// بعد أي حركة نقد فعلية: مصروف، تحصيل، إيداع، سحب، أو بيع/مرتجع نقدي.
  ///
  /// بتنضّف الخزنة **والحسابات**: الحركة النقدية بتعمل قيد، والقيد بيغيّر
  /// ميزان المراجعة والأرباح والخسائر.
  static void afterCashMovement(WidgetRef ref) {
    _afterCashMovement(ref);
  }

  /// بعد فتح أو تقفيل وردية.
  ///
  /// نفس قايمة الخزنة، **من غير** تنضيف مزوّدات الحسابات: الوردية بتغيّر
  /// حالة الدرج وحالة الوردية، مش القيود — وده كان مكتوب صراحةً في دالة
  /// تقفيل الوردية، فمحترمينه بدل ما نوسّع التنضيف بلا سبب.
  static void afterShiftChange(WidgetRef ref) {
    for (final ProviderOrFamily provider in _cashProviders) {
      ref.invalidate(provider);
    }
  }

  static void _afterCashMovement(WidgetRef ref) {
    _afterAccountingChange(ref);
    for (final ProviderOrFamily provider in _cashProviders) {
      ref.invalidate(provider);
    }
  }

  /// نفس [_afterCashMovement] لكن من notifier (بيمسك `Ref` مش `WidgetRef`).
  ///
  /// الحركة النقدية اليدوية كانت بتعمل invalidate لـ`cashOverviewProvider`
  /// بس، فتقرير الخزنة (`cashReportsProvider`) يفضل بأرقامه القديمة لحد ما
  /// الشاشة تتقفل وتتفتح. الاختبار الحي هو اللي كشفها: الخزنة 742→747
  /// والتقرير واقف على 742.
  ///
  /// **القاعدة:** النوتيفاير ما بينضّفش نفسه؛ اللي ناداه هو اللي ينضّفه بعد
  /// ما يرجع. تنضيف النوتيفاير لنفسه وهو لسه شغال بيهدّ حالته من تحته،
  /// والصح إن الشاشة تعمل `ref.invalidate` بعد الـ`await`، أو النوتيفاير
  /// يعمل `refresh()` لنفسه في الآخر زي ما هو مكتوب هنا. عشان كده [caller]
  /// بيتخطّى.
  static void afterCashMovementFromNotifier(
    Ref ref, {
    ProviderOrFamily? caller,
  }) {
    _afterAccountingChangeFromNotifier(ref);
    for (final ProviderOrFamily provider in _cashProviders) {
      if (provider == caller) continue;
      ref.invalidate(provider);
    }
  }

  // ---------------------------------------------------------------------------
  // Expenses / payroll
  // ---------------------------------------------------------------------------

  /// بعد تسجيل مصروف أو تعديله أو حذفه.
  ///
  /// المصروف بيدخل في «المصروفات التشغيلية» جوه الأرباح والخسائر، وبيحرّك
  /// الخزنة. قبل كده كان بيحدّث الخزنة بس، فالتقرير يفضل بأرقام قديمة.
  static void afterExpenseFromNotifier(Ref ref) {
    _afterAccountingChangeFromNotifier(ref);
    for (final ProviderOrFamily provider in <ProviderOrFamily>[
      profitLossProvider,
      productProfitProvider,
    ]) {
      ref.invalidate(provider);
    }
    for (final ProviderOrFamily provider in _cashProviders) {
      ref.invalidate(provider);
    }
  }

  /// بعد صرف راتب أو سلفة أو حذفها.
  ///
  /// الرواتب بتحرّك «الرواتب (استحقاق)» في الأرباح والخسائر، والسلفة بتحرّك
  /// الخزنة.
  static void afterPayrollFromNotifier(Ref ref) {
    _afterAccountingChangeFromNotifier(ref);
    for (final ProviderOrFamily provider in <ProviderOrFamily>[
      profitLossProvider,
      productProfitProvider,
    ]) {
      ref.invalidate(provider);
    }
    for (final ProviderOrFamily provider in _cashProviders) {
      ref.invalidate(provider);
    }
  }
}
