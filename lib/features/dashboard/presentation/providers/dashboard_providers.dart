// lib/features/dashboard/presentation/providers/dashboard_providers.dart

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../cash/presentation/providers/cash_providers.dart';
import '../../../companies/domain/entities/company_member.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/presentation/providers/product_providers.dart';
import '../../../reports/domain/entities/financial_reports.dart';
import '../../../reports/domain/entities/inventory_reports.dart';
import '../../../reports/presentation/providers/reports_providers.dart';
import '../../../sales/domain/entities/sale_entities.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../../data/dashboard_repository.dart';
import '../../domain/entities/dashboard_models.dart';

/// الفلاتر اللي شريط الفلترة بيغيّرها.
class DashboardFilter extends Equatable {
  const DashboardFilter({
    this.period = const DashboardPeriod(DashboardPeriodType.today),
    this.branchId,
    this.cashierUserId,
  });

  final DashboardPeriod period;

  /// `null` يعني كل الفروع.
  final String? branchId;

  /// `null` يعني كل الكاشيرين.
  final String? cashierUserId;

  DashboardFilter copyWith({
    DashboardPeriod? period,
    String? branchId,
    String? cashierUserId,
    bool clearBranch = false,
    bool clearCashier = false,
  }) {
    return DashboardFilter(
      period: period ?? this.period,
      branchId: clearBranch ? null : (branchId ?? this.branchId),
      cashierUserId: clearCashier ? null : (cashierUserId ?? this.cashierUserId),
    );
  }

  @override
  List<Object?> get props => <Object?>[period, branchId, cashierUserId];
}

class DashboardFilterNotifier extends Notifier<DashboardFilter> {
  @override
  DashboardFilter build() {
    final String? branchId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentBranch?.id,
      ),
    );
    return DashboardFilter(branchId: branchId);
  }

  void setPeriod(DashboardPeriodType type) {
    state = state.copyWith(period: DashboardPeriod(type));
  }

  void setBranch(String? branchId) {
    state = branchId == null
        ? state.copyWith(clearBranch: true)
        : state.copyWith(branchId: branchId);
  }

  void setCashier(String? userId) {
    state = userId == null
        ? state.copyWith(clearCashier: true)
        : state.copyWith(cashierUserId: userId);
  }
}

final NotifierProvider<DashboardFilterNotifier, DashboardFilter>
    dashboardFilterProvider =
    NotifierProvider<DashboardFilterNotifier, DashboardFilter>(
  DashboardFilterNotifier.new,
);

final Provider<DashboardRepository> dashboardRepositoryProvider =
    Provider<DashboardRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return DashboardRepository(
    client: client,
    cash: ref.read(cashRepositoryProvider),
  );
});

/// شبكة الداشبورد وحدها: بتتابع الشركة والفلتر بس.
///
/// المزوّدات الجانبية (منتجات/عملاء/مخزون/مستحقات/أعضاء) بتُقرأ مرة واحدة وقت
/// السحب بـ`read` مش `watch`. قبل كده كانت `watch` على **ستة** مزوّدات، وكل
/// واحد فيهم بيعدي من «بيحمّل» لـ«داتا» فبيعيد تشغيل السحب — ٧ تنفيذات في
/// أول رسم، وكل تنفيذ ٧ طلبات (٤ على `sales` + `dashboard_totals` +
/// `sale_payments` + `sale_items`) = ٢٨ طلب على `sales` لوحدها.
final FutureProvider<DashboardRawData?> dashboardSalesProvider =
    FutureProvider<DashboardRawData?>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  final DashboardFilter filter = ref.watch(dashboardFilterProvider);
  if (companyId == null) return null;

  // العضو الحالي **مدخل** للسحب (منه بيتبني كارت الدرج)، فبنستناه بدل ما
  // نقراه لحظة السحب: لو قاريناه قبل ما يوصل، كارت الدرج بيغيب للكاشير.
  // الاستناه بيخلي السحب يتنفذ مرة واحدة بعد ما يوصل، مش مرة لكل مزوّد.
  final CompanyMember? currentMember = await ref
      .watch(currentMemberProvider.future)
      .catchError((Object _) => null);
  final List<CompanyMember> members =
      ref.read(membersProvider).valueOrNull ?? const <CompanyMember>[];
  String? cashierName;
  for (final CompanyMember member in members) {
    if (member.userId == filter.cashierUserId) {
      cashierName = member.displayName ?? member.email;
      break;
    }
  }

  return ref.read(dashboardRepositoryProvider).loadSales(
        companyId: companyId,
        period: filter.period,
        branchId: filter.branchId,
        cashierUserId: filter.cashierUserId,
        cashierName: cashierName,
        currentUserId: currentMember?.userId,
        currentUserName: currentMember?.displayName,
      );
});

/// كل أرقام الشاشة في لقطة واحدة.
///
/// **مفيش شبكة هنا:** بياخد الداتا الخام من [dashboardSalesProvider] ويجمّعها
/// مع الأسماء والأرقام الجانبية. لو مزوّد أسماء خلص تحميله بعد السحب، الشاشة
/// بتعيد التجميع بس — مش السحب.
final FutureProvider<DashboardSnapshot> dashboardDataProvider =
    FutureProvider<DashboardSnapshot>((ref) async {
  final DashboardFilter filter = ref.watch(dashboardFilterProvider);
  final DashboardRawData? raw = await ref.watch(dashboardSalesProvider.future);
  if (raw == null) {
    return DashboardSnapshot.empty(filter.period);
  }

  final List<Product> products =
      ref.watch(productsProvider).valueOrNull ?? const <Product>[];
  final List<Customer> customers =
      ref.watch(customersProvider).valueOrNull ?? const <Customer>[];
  final AsyncValue<List<LowStockItem>> lowStockAsync =
      ref.watch(lowStockProvider);
  final List<LowStockItem> lowStock =
      lowStockAsync.valueOrNull ?? const <LowStockItem>[];
  final ReceivablesReport receivables =
      ref.watch(receivablesProvider).valueOrNull ?? ReceivablesReport.empty();

  return ref.read(dashboardRepositoryProvider).compose(
        raw: raw,
        period: filter.period,
        productNames: <String, String>{
          for (final Product p in products) p.id: p.name,
        },
        customerNames: <String, String>{
          for (final Customer c in customers) c.id: c.name,
        },
        receivables: receivables.totalBalance,
        receivablesCustomers: receivables.customerCount,
        lowStockKnown: lowStockAsync.hasValue,
        lowStockCount: lowStock.length,
        outOfStockCount: lowStock
            .where((LowStockItem item) => item.quantityOnHand <= 0)
            .length,
        lowStock: lowStock
            .map((LowStockItem item) => LowStockRow(
                  name: item.productName,
                  quantity: item.quantityOnHand,
                  minStock: item.minStock,
                ))
            .toList(growable: false),
      );
});
