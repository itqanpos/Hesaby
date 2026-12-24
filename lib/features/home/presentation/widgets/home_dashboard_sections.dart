// lib/features/home/presentation/widgets/home_dashboard_sections.dart

import 'package:flutter/material.dart';
import 'home_common_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../../app/theme/app_colors.dart';
import '../../../../app/router.dart';
import '../../../dashboard/domain/entities/dashboard_models.dart';
import '../../../dashboard/presentation/providers/dashboard_providers.dart';
import '../../../reports/domain/entities/financial_reports.dart';
import '../../../reports/domain/entities/profit_reports.dart';
import '../../../reports/domain/entities/report_period.dart';
import '../../../reports/domain/entities/inventory_reports.dart';
import '../../../reports/presentation/providers/reports_providers.dart';
import '../../../sales/domain/entities/sale_entities.dart';
import '../../../sales/presentation/providers/sales_providers.dart';
import '../../../../core/utils/formatters.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../../shared/permissions/route_access.dart';

// ============================================================================
// KPI grid
// ============================================================================

class HomeKpiGrid extends ConsumerWidget {
  const HomeKpiGrid();

  static NumberFormat get _money => NumberFormat.currency(
        locale: 'en_US',
        symbol: AppFormatters.amountPrefix,
        decimalDigits: 0,
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<Sale> sales =
        ref.watch(salesProvider).valueOrNull ?? const <Sale>[];
    final DateTime now = DateTime.now();
    double todaySales = 0;
    int todayInvoices = 0;
    for (final Sale s in sales) {
      if (!s.isConfirmed) continue;
      final DateTime d = s.saleDate.toLocal();
      if (d.year == now.year && d.month == now.month && d.day == now.day) {
        todaySales += s.total;
        todayInvoices++;
      }
    }

    // Today's money comes from the server aggregate, the same one the desktop
    // dashboard uses. The rows below are capped by PostgREST's row limit, so a
    // busy day would otherwise show a smaller total on the phone than on the
    // desktop for the same company.
    final CompanyContextState companyContext =
        ref.watch(companyContextProvider);
    final SalesDayMonthTotals? serverDayMonth = ref
        .watch(
          salesDayMonthTotalsProvider(
            SalesDayMonthArgs(
              companyId: companyContext.currentCompany?.id ?? '',
              branchId: companyContext.currentBranch?.id,
            ),
          ),
        )
        .valueOrNull;

    final AsyncValue<List<LowStockItem>> lowStockAsync =
        ref.watch(lowStockProvider);
    final int lowStockCount =
        (lowStockAsync.valueOrNull ?? const <LowStockItem>[]).length;

    // `?? 0` would print a confident zero when the report failed to load or is
    // still loading. Money owed is either known or unknown, never zero.
    final bool receivablesKnown = ref.watch(receivablesProvider).hasValue;
    final double receivables =
        ref.watch(receivablesProvider).valueOrNull?.totalBalance ?? 0;

    final double todaySalesValue = serverDayMonth?.todayTotal ?? todaySales;
    final int todayInvoicesValue = serverDayMonth?.todayCount ?? todayInvoices;

    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: HomeKpiCard(
                icon: Icons.trending_up_outlined,
                color: AppColors.tealAction,
                label: 'مبيعات اليوم',
                value: _money.format(todaySalesValue),
                onTap: () => context.pushNamed(AppRouter.salesName),
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: HomeKpiCard(
                icon: Icons.receipt_long_outlined,
                color: AppColors.info,
                label: 'فواتير اليوم',
                value: '$todayInvoicesValue',
                onTap: () => context.pushNamed(AppRouter.salesName),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s8),
        Row(
          children: <Widget>[
            // كارت «مخزون منخفض» بيفتح تقرير، فاللي ممنوع من التقارير مايشوفهوش.
            if (ref.watch(canOpenPathProvider(AppRouter.reportsPath)))
              Expanded(
                child: HomeKpiCard(
                  icon: Icons.warning_amber_outlined,
                  color: AppColors.warningFgStrong,
                  label: 'مخزون منخفض',
                  value: lowStockAsync.hasValue ? '$lowStockCount' : '—',
                  emphasize: lowStockAsync.hasValue && lowStockCount > 0,
                  onTap: () => context.pushNamed(AppRouter.reportLowStockName),
                ),
              ),
            const SizedBox(width: AppSpacing.s8),
            if (ref.watch(canSeeReceivablesProvider))
              Expanded(
                child: HomeKpiCard(
                  icon: Icons.account_balance_wallet_outlined,
                  color: AppColors.dangerRich,
                  label: 'رصيد العملاء',
                  value: receivablesKnown ? _money.format(receivables) : '—',
                  emphasize: receivablesKnown && receivables > 0,
                  onTap: () =>
                      context.pushNamed(AppRouter.reportReceivablesName),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class HomeKpiCard extends StatelessWidget {
  const HomeKpiCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.onTap,
    this.emphasize = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: emphasize
                  ? color.withValues(alpha: 0.5)
                  : scheme.outlineVariant,
              width: emphasize ? 1.5 : 1,
            ),
          ),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, size: 16, color: color),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s10),
              Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: emphasize ? color : scheme.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Quick actions
// ============================================================================

class HomeQuickActionsGrid extends ConsumerWidget {
  const HomeQuickActionsGrid();

  /// البلاطات وأبوابها. البلاطة بتختفي لو مسارها محجوب بنفس الصلاحية اللي
  /// بتحجبه في الراوتر، بدل ما تدوس عليها وترجع للرئيسية.
  static const List<(IconData, Color, String, String, String)> _tiles =
      <(IconData, Color, String, String, String)>[
    (
      Icons.point_of_sale_outlined,
      AppColors.tealAction,
      'بيع جديد',
      AppRouter.posName,
      AppRouter.posPath,
    ),
    (
      Icons.shopping_bag_outlined,
      AppColors.info,
      'شراء جديد',
      AppRouter.purchaseNewName,
      AppRouter.purchasesPath,
    ),
    (
      Icons.people_outline,
      AppColors.pending,
      'العملاء',
      AppRouter.customersName,
      AppRouter.customersPath,
    ),
    (
      Icons.analytics_outlined,
      AppColors.invoiceDeep,
      'التقارير',
      AppRouter.reportsName,
      AppRouter.reportsPath,
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<(IconData, Color, String, String, String)> visible = _tiles
        .where(((IconData, Color, String, String, String) t) =>
            ref.watch(canOpenPathProvider(t.$5)))
        .toList(growable: false);
    if (visible.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        const double spacing = 8;
        final double available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width - 32;
        final double width =
            (available - spacing * (visible.length - 1)) / visible.length;

        return Row(
          children: <Widget>[
            for (int i = 0; i < visible.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: spacing),
              SizedBox(
                width: width,
                child: HomeQuickTile(
                  icon: visible[i].$1,
                  color: visible[i].$2,
                  title: visible[i].$3,
                  routeName: visible[i].$4,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class HomeQuickTile extends StatelessWidget {
  const HomeQuickTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.routeName,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String routeName;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => context.pushNamed(routeName),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 6,
              vertical: 12,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(height: AppSpacing.s8),
                Text(
                  title,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Low stock section
// ============================================================================

class HomeLowStockSection extends ConsumerWidget {
  const HomeLowStockSection();

  static NumberFormat get _qty => NumberFormat.decimalPattern('en_US');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // الكارت ده تقرير مخزون: اللي ممنوع من المخزون مايشوفهوش خالص.
    if (!ref.watch(canOpenPathProvider(AppRouter.inventoryPath))) {
      return const SizedBox.shrink();
    }
    final AsyncValue<List<LowStockItem>> async = ref.watch(lowStockProvider);

    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (List<LowStockItem> items) {
        if (items.isEmpty) {
          return const SizedBox.shrink();
        }

        final List<LowStockItem> top = items.take(5).toList(growable: false);
        final bool hasMore = items.length > top.length;

        return HomeSectionCard(
          title: 'مخزون منخفض',
          icon: Icons.warning_amber_outlined,
          accent: AppColors.warningFgStrong,
          trailing: hasMore
              ? HomeSeeAllLink(
                  label: 'عرض الكل',
                  onTap: () => context.pushNamed(AppRouter.reportLowStockName),
                )
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < top.length; i++) ...<Widget>[
                HomeLowStockRow(item: top[i], qty: _qty),
                if (i < top.length - 1) const SizedBox(height: AppSpacing.s6),
              ],
            ],
          ),
        );
      },
    );
  }
}

class HomeLowStockRow extends StatelessWidget {
  const HomeLowStockRow({required this.item, required this.qty});

  final LowStockItem item;
  final NumberFormat qty;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Row(
      children: <Widget>[
        Container(
          width: 6,
          height: 6,
          decoration: const BoxDecoration(
            color: AppColors.warningFgStrong,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: AppSpacing.s10),
        Expanded(
          child: Text(
            item.productName,
            style: theme.textTheme.bodyMedium,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Text(
          '${qty.format(item.quantityOnHand)} / ${qty.format(item.minStock)}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// Receivables section
// ============================================================================

class HomeReceivablesSection extends ConsumerWidget {
  const HomeReceivablesSection();

  static NumberFormat get _money => NumberFormat.currency(
        locale: 'en_US',
        symbol: AppFormatters.amountPrefix,
        decimalDigits: 0,
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The list of who owes what is restricted to owner/admin/manager.
    if (!ref.watch(canSeeReceivablesProvider)) {
      return const SizedBox.shrink();
    }
    final AsyncValue<ReceivablesReport> async = ref.watch(receivablesProvider);

    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (ReceivablesReport report) {
        if (report.items.isEmpty) {
          return const SizedBox.shrink();
        }

        final List<ReceivableItem> top =
            report.items.take(5).toList(growable: false);
        final bool hasMore = report.items.length > top.length;

        return HomeSectionCard(
          title: 'أعلى العملاء مدينين',
          icon: Icons.account_balance_wallet_outlined,
          accent: AppColors.dangerRich,
          trailing: hasMore
              ? HomeSeeAllLink(
                  label: 'عرض الكل',
                  onTap: () =>
                      context.pushNamed(AppRouter.reportReceivablesName),
                )
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < top.length; i++) ...<Widget>[
                HomeReceivableRow(item: top[i], money: _money),
                if (i < top.length - 1) const SizedBox(height: AppSpacing.s6),
              ],
            ],
          ),
        );
      },
    );
  }
}

class HomeReceivableRow extends StatelessWidget {
  const HomeReceivableRow({required this.item, required this.money});

  final ReceivableItem item;
  final NumberFormat money;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Row(
      children: <Widget>[
        Container(
          width: 6,
          height: 6,
          decoration: const BoxDecoration(
            color: AppColors.dangerRich,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: AppSpacing.s10),
        Expanded(
          child: Text(
            item.customerName,
            style: theme.textTheme.bodyMedium,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Text(
          money.format(item.balance),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.error,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// شبكة المؤشرات ٢×٢ بالاتجاه المعتمد (٢٤ ديسمبر): كسبت / في الدرج /
/// على العملاء / مخزون منخفض.
///
/// كل رقم من مصدره الموجود — مفيش حساب جديد ومفيش رقم تقديري:
///   • كسبت        → `totalProfit` من تقرير الربح (نفس رقم شاشة التقرير).
///   • في الدرج     → `drawer.expected` من لوحة التحكم.
///   • على العملاء  → `receivablesProvider`.
///   • مخزون منخفض → عدد أصناف `lowStockProvider`.
/// اللي ماوصلش بيظهر «—».
class HomeKpiGridV2 extends ConsumerWidget {
  const HomeKpiGridV2({super.key});

  static final NumberFormat _money = NumberFormat.currency(
    locale: 'en_US',
    symbol: AppFormatters.amountPrefix,
    decimalDigits: 0,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<ProductProfitReport> profitAsync = ref.watch(
      productProfitProvider(const ReportPeriod(type: ReportPeriodType.today)),
    );
    final DashboardSnapshot? snapshot =
        ref.watch(dashboardDataProvider).valueOrNull;
    final AsyncValue<ReceivablesReport> receivablesAsync =
        ref.watch(receivablesProvider);
    final AsyncValue<List<LowStockItem>> lowStockAsync =
        ref.watch(lowStockProvider);

    final String profitText =
        profitAsync.hasValue ? _money.format(profitAsync.value!.totalProfit) : '—';
    final String drawerText = snapshot?.drawer?.isOpen == true
        ? _money.format(snapshot!.drawer!.expected)
        : '—';
    final double? receivables =
        receivablesAsync.valueOrNull?.totalBalance;
    final String receivablesText =
        receivables == null ? '—' : _money.format(receivables);
    final int lowStockCount =
        (lowStockAsync.valueOrNull ?? const <LowStockItem>[]).length;

    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: HomeKpiCard(
                icon: Icons.trending_up_outlined,
                color: AppColors.tealAction,
                label: 'كسبت',
                value: profitText,
                emphasize: profitAsync.hasValue,
                onTap: () => context.pushNamed(AppRouter.reportProfitByProductName),
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: HomeKpiCard(
                icon: Icons.account_balance_wallet_outlined,
                color: AppColors.ink,
                label: 'في الدرج',
                value: drawerText,
                onTap: () => context.pushNamed(AppRouter.cashRegisterName),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s8),
        Row(
          children: <Widget>[
            Expanded(
              child: HomeKpiCard(
                icon: Icons.people_outline,
                color: AppColors.warningFgStrong,
                label: 'على العملاء',
                value: receivablesText,
                onTap: () => context.pushNamed(AppRouter.reportReceivablesName),
                emphasize: receivables != null && receivables > 0,
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: HomeKpiCard(
                icon: Icons.inventory_2_outlined,
                color: AppColors.dangerRich,
                label: 'مخزون منخفض',
                value: lowStockAsync.hasValue ? '$lowStockCount' : '—',
                emphasize: lowStockAsync.hasValue && lowStockCount > 0,
                onTap: () => context.pushNamed(AppRouter.reportLowStockName),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
