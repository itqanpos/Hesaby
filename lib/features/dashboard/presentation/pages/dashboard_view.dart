// lib/features/dashboard/presentation/pages/dashboard_view.dart

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../data/services/dashboard_pdf_builder.dart';
import '../../domain/entities/dashboard_models.dart';
import '../providers/dashboard_providers.dart';
import '../widgets/dashboard_charts.dart';
import '../widgets/dashboard_tables.dart';
import '../widgets/dashboard_widgets.dart';

/// لوحة التحكم: شريط فلترة، خمسة مؤشرات، مخطط الأسبوع، طرق الدفع، أفضل
/// الأصناف، أحدث الفواتير، وملخص الوردية.
class DashboardView extends ConsumerStatefulWidget {
  const DashboardView({super.key});

  @override
  ConsumerState<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends ConsumerState<DashboardView> {
  bool _exporting = false;

  Future<void> _export() async {
    final DashboardSnapshot snapshot = await ref.read(dashboardDataProvider.future);
    if (!mounted) return;
    setState(() => _exporting = true);
    try {
      final CompanyContextState ctx = ref.read(companyContextProvider);
      final Uint8List bytes = await DashboardPdfBuilder.build(
        snapshot: snapshot,
        companyName: ctx.currentCompany?.name ?? '—',
        branchLabel: ctx.currentBranch?.name ?? 'كل الفروع',
        cashierLabel:
            ref.read(dashboardFilterProvider).cashierUserId == null ? 'كل الكاشيرين' : 'كاشير محدد',
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'hesaby-dashboard-${AppFormatters.date(DateTime.now())}.pdf',
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<DashboardSnapshot> async = ref.watch(dashboardDataProvider);

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object error, StackTrace stack) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.cloud_off_outlined, size: 32, color: DashColors.muted),
              const SizedBox(height: 10),
              const Text(
                'تعذّر تحميل أرقام اللوحة',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                '$error',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: DashColors.muted),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => ref.invalidate(dashboardDataProvider),
                child: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      ),
      data: (DashboardSnapshot snapshot) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool wide = constraints.maxWidth >= 1000;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _DashboardHeader(snapshot: snapshot),
                const SizedBox(height: 10),
                DashboardFilterBar(onExport: _export, exporting: _exporting),
                const SizedBox(height: 14),
                _KpiRow(snapshot: snapshot, wide: wide),
                const SizedBox(height: 12),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(flex: 7, child: _SalesChartCard(snapshot: snapshot)),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 4,
                        child: Column(
                          children: <Widget>[
                            _PaymentsCard(snapshot: snapshot),
                            const SizedBox(height: 12),
                            _TopProductsCard(snapshot: snapshot),
                          ],
                        ),
                      ),
                    ],
                  )
                else ...<Widget>[
                  _SalesChartCard(snapshot: snapshot),
                  const SizedBox(height: 12),
                  _PaymentsCard(snapshot: snapshot),
                  const SizedBox(height: 12),
                  _TopProductsCard(snapshot: snapshot),
                ],
                const SizedBox(height: 12),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(flex: 7, child: _RecentInvoicesCard(snapshot: snapshot)),
                      const SizedBox(width: 12),
                      Expanded(flex: 4, child: _ShiftCard(snapshot: snapshot)),
                    ],
                  )
                else ...<Widget>[
                  _RecentInvoicesCard(snapshot: snapshot),
                  const SizedBox(height: 12),
                  _ShiftCard(snapshot: snapshot),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({required this.snapshot});

  final DashboardSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // شريط رفيع: العنوان وزر الفرع الصغير جنبه.
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text(
              'لوحة التحكم',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Color(0xFF12201E),
              ),
            ),
            const SizedBox(width: 10),
            const DashboardBranchButton(),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          'نظرة عامة على ${snapshot.period.label}',
          style: const TextStyle(fontSize: 12, color: DashColors.muted),
        ),
      ],
    );
  }
}

class _KpiRow extends StatelessWidget {
  const _KpiRow({required this.snapshot, required this.wide});

  final DashboardSnapshot snapshot;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final List<Widget> cards = <Widget>[
      DashKpiCard(
        label: snapshot.period.salesLabel,
        value: AppFormatters.money(snapshot.salesTotal),
        icon: Icons.trending_up,
        color: AppColors.brandPrimary,
        trend: _salesTrend(snapshot),
      ),
      DashKpiCard(
        label: snapshot.period.invoicesLabel,
        value: '${snapshot.invoiceCount}',
        icon: Icons.receipt_long_outlined,
        color: AppColors.info,
        trend: DashTrend(
          text: snapshot.invoiceChange == 0
              ? 'زي الفترة اللي فاتت'
              : '${snapshot.invoiceChange > 0 ? '+' : ''}${snapshot.invoiceChange} فاتورة ${snapshot.period.comparisonLabel}',
          color: snapshot.invoiceChange == 0
              ? DashColors.muted
              : (snapshot.invoiceChange > 0 ? AppColors.success : AppColors.danger),
          icon: snapshot.invoiceChange == 0
              ? Icons.remove
              : (snapshot.invoiceChange > 0 ? Icons.arrow_upward : Icons.arrow_downward),
        ),
      ),
      DashKpiCard(
        label: 'نقدية الدرج',
        value: snapshot.drawer == null ? '—' : AppFormatters.money(snapshot.drawer!.expected),
        icon: Icons.account_balance_wallet_outlined,
        color: DashColors.purple,
        trend: _drawerTrend(snapshot.drawer),
      ),
      DashKpiCard(
        label: 'مخزون منخفض',
        value: '${snapshot.lowStockCount}',
        icon: Icons.inventory_2_outlined,
        color: AppColors.warning,
        trend: DashTrend(
          text: 'منها ${snapshot.outOfStockCount} نفد',
          color: snapshot.outOfStockCount > 0 ? AppColors.warning : DashColors.muted,
          icon: snapshot.outOfStockCount > 0
              ? Icons.warning_amber_outlined
              : Icons.check_circle_outline,
        ),
      ),
      DashKpiCard(
        label: 'مستحق العملاء',
        value: AppFormatters.money(snapshot.receivables),
        icon: Icons.request_quote_outlined,
        color: AppColors.danger,
        trend: DashTrend(
          text: 'على ${snapshot.receivablesCustomers} عميل',
          icon: Icons.people_outline,
        ),
      ),
    ];

    if (wide) {
      return Row(
        children: <Widget>[
          for (int i = 0; i < cards.length; i++) ...<Widget>[
            Expanded(child: cards[i]),
            if (i != cards.length - 1) const SizedBox(width: 10),
          ],
        ],
      );
    }
    // على الموبايل الكروت تاخد عرض الشاشة كامل، وعلى التابلت اتنين في الصف.
    // العرض بيتحسب من المساحة المتاحة بدل عرض ثابت عشان ميسيبش فراغ على الجنب.
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints inner) {
        const double gap = 10;
        final int columns = inner.maxWidth >= 560 ? 2 : 1;
        final double cardWidth = (inner.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: <Widget>[
            for (final Widget card in cards) SizedBox(width: cardWidth, child: card),
          ],
        );
      },
    );
  }

  Widget _salesTrend(DashboardSnapshot snapshot) {
    final double? ratio = snapshot.salesChangeRatio;
    if (ratio == null) {
      return DashTrend(
        text: snapshot.previousSalesTotal > 0
            ? 'زي ${snapshot.period.comparisonLabel}'
            : 'أول فترة بمبيعات',
      );
    }
    final bool up = ratio >= 0;
    return DashTrend(
      text: '${AppFormatters.percent(ratio.abs() * 100)} ${snapshot.period.comparisonLabel}',
      color: up ? AppColors.success : AppColors.danger,
      icon: up ? Icons.arrow_upward : Icons.arrow_downward,
    );
  }

  Widget _drawerTrend(DrawerSummary? drawer) {
    if (drawer == null) {
      return const DashTrend(text: 'مفيش وردية مفتوحة');
    }
    final double? difference = drawer.difference;
    if (difference == null) {
      return const DashTrend(text: 'الوردية مفتوحة', color: AppColors.success);
    }
    if (difference.abs() < 0.01) {
      return const DashTrend(
        text: 'مطابق للمتوقع',
        color: AppColors.success,
        icon: Icons.check_circle_outline,
      );
    }
    return DashTrend(
      text: 'فرق ${AppFormatters.money(difference.abs())}',
      color: AppColors.danger,
      icon: Icons.error_outline,
    );
  }
}

class _SalesChartCard extends StatelessWidget {
  const _SalesChartCard({required this.snapshot});

  final DashboardSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final double average = snapshot.daily.isEmpty
        ? 0
        : snapshot.daily.fold<double>(0, (double sum, DailySalesPoint p) => sum + p.total) /
            snapshot.daily.length;
    final double last = snapshot.daily.isEmpty ? 0 : snapshot.daily.last.total;
    final double weekTotal =
        snapshot.daily.fold<double>(0, (double sum, DailySalesPoint p) => sum + p.total);

    return DashCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DashCardTitle(
            title: 'المبيعات — آخر ٧ أيام',
            icon: Icons.show_chart,
            trailing: Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  'إجمالي ${AppFormatters.money(weekTotal)}',
                  style: const TextStyle(fontSize: 10.5, color: DashColors.muted),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE7F2F0),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'متوسط ${AppFormatters.integer(average.round())}',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.brandPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.brandPrimary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'آخر يوم ${AppFormatters.integer(last.round())}',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          DashSalesChart(points: snapshot.daily),
        ],
      ),
    );
  }
}

class _PaymentsCard extends StatelessWidget {
  const _PaymentsCard({required this.snapshot});

  final DashboardSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return DashCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DashCardTitle(
            title: 'طرق الدفع',
            icon: Icons.pie_chart_outline,
            trailing: Text(
              '${snapshot.invoiceCount} فاتورة',
              style: const TextStyle(fontSize: 10.5, color: DashColors.muted),
            ),
          ),
          const SizedBox(height: 8),
          DashPaymentDonut(slices: snapshot.payments, total: snapshot.paymentsTotal),
        ],
      ),
    );
  }
}

class _TopProductsCard extends StatelessWidget {
  const _TopProductsCard({required this.snapshot});

  final DashboardSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return DashCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const DashCardTitle(
            title: 'أفضل الأصناف',
            icon: Icons.local_offer_outlined,
          ),
          const SizedBox(height: 8),
          DashTopProducts(products: snapshot.topProducts),
        ],
      ),
    );
  }
}

class _RecentInvoicesCard extends StatelessWidget {
  const _RecentInvoicesCard({required this.snapshot});

  final DashboardSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return DashCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DashCardTitle(
            title: 'أحدث الفواتير',
            icon: Icons.receipt_outlined,
            trailing: Text(
              '${snapshot.invoiceCount} فاتورة',
              style: const TextStyle(fontSize: 10.5, color: DashColors.muted),
            ),
          ),
          const SizedBox(height: 8),
          DashRecentInvoices(
            invoices: snapshot.recent,
            totalCount: snapshot.invoiceCount,
          ),
        ],
      ),
    );
  }
}

class _ShiftCard extends StatelessWidget {
  const _ShiftCard({required this.snapshot});

  final DashboardSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return DashCard(child: DashShiftCard(drawer: snapshot.drawer));
  }
}
