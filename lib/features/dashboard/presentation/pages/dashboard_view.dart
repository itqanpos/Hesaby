// lib/features/dashboard/presentation/pages/dashboard_view.dart

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../../companies/presentation/providers/members_providers.dart';
import '../../../reports/presentation/providers/reports_providers.dart';
import '../../data/services/dashboard_pdf_builder.dart';
import '../../domain/entities/dashboard_models.dart';
import '../providers/dashboard_providers.dart';
import '../widgets/dashboard_charts.dart';
import '../widgets/dashboard_tables.dart';
import '../widgets/dashboard_widgets.dart';
import '../../../../core/printing/pdf_handoff.dart';
import '../../../../core/utils/file_names.dart';

/// لوحة التحكم (ويندوز): شبكة خمس صفوف — topbar، شريط الفترة، خمسة مؤشرات،
/// صف المخططات، صف الفواتير/الوردية/المخزون. الشاشة مصممة عشان تدخل على
/// 1366×768 من غير سكرول.
class DashboardView extends ConsumerStatefulWidget {
  const DashboardView({super.key});

  @override
  ConsumerState<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends ConsumerState<DashboardView> {
  bool _exporting = false;

  Future<void> _refresh() async {
    // المزوّد اللي فيه الشبكة لازم يتبطل هو كمان: إبطال `dashboardDataProvider`
    // لوحده بيعيد تجميع **نفس** الداتا المحفوظة، فالزرار ماكانش بيعمل طلب شبكة
    // أصلاً — أرقام الدرج والمرتجعات تفضل زي ما هي بعد أي حركة.
    ref.invalidate(dashboardSalesProvider);
    ref.invalidate(dashboardDataProvider);
    ref.invalidate(lowStockProvider);
    ref.invalidate(receivablesProvider);
    await ref.read(dashboardDataProvider.future);
  }

  Future<void> _export() async {
    final DashboardSnapshot snapshot =
        await ref.read(dashboardDataProvider.future);
    if (!mounted) return;
    setState(() => _exporting = true);
    try {
      final CompanyContextState ctx = ref.read(companyContextProvider);
      final Uint8List bytes = await DashboardPdfBuilder.build(
        snapshot: snapshot,
        companyName: ctx.currentCompany?.name ?? '—',
        branchLabel: ctx.currentBranch?.name ?? 'كل الفروع',
        cashierLabel: ref.read(dashboardFilterProvider).cashierUserId == null
            ? 'كل الكاشيرين'
            : 'كاشير محدد',
      );
      await handOffPdf(
        context: context,
        bytes: bytes,
        filename:
            'hesaby-dashboard-${FileNames.date(DateTime.now())}.pdf',
        kind: PdfHandoffKind.dashboard,
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<DashboardSnapshot> async =
        ref.watch(dashboardDataProvider);

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object error, StackTrace stack) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.cloud_off_outlined,
                  size: 32, color: DashColors.muted),
              const SizedBox(height: AppSpacing.s10),
              const Text(
                'تعذّر تحميل أرقام اللوحة',
                style: TextStyle(fontSize: AppFontSize.f14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.s6),
              Text(
                '$error',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: AppFontSize.f11, color: DashColors.muted),
              ),
              const SizedBox(height: AppSpacing.s12),
              OutlinedButton(
                  onPressed: _refresh, child: const Text('إعادة المحاولة')),
            ],
          ),
        ),
      ),
      data: (DashboardSnapshot snapshot) {
        // نفس قاعدة التصميم: بلاطات إحصاء الوردية بتتشال لو الارتفاع أقل من 900.
        final bool compact = MediaQuery.sizeOf(context).height < 900;
        // الكروت مبتتمددش لتملأ الشاشة: بنحسب مساحة الصفوف من الارتفاع
        // المتاح ونسقّفها، والصفوف بتقف من فوق فأي زيادة بتبقى فراغ تحت.
        return LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double boxHeight =
                constraints.maxHeight.isFinite ? constraints.maxHeight : 711;
            // الصف العلوي (شارت/دونات/أصناف) على قد محتواه وله سقف، والصف
            // السفلي بياخد باقي الشاشة كلها — الزيادة بتروح في صفوف فواتير
            // أكتر، مش في فراغ.
            final double rowA = (boxHeight * 0.38).clamp(240.0, 300.0);
            return Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.start,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  DashboardTopBar(
                    snapshot: snapshot,
                    onExport: _export,
                    onRefresh: _refresh,
                    exporting: _exporting,
                  ),
                  const SizedBox(height: 9),
                  DashboardPeriodBar(snapshot: snapshot),
                  const SizedBox(height: 9),
                  _KpiStrip(snapshot: snapshot),
                  const SizedBox(height: 9),
                  SizedBox(
                    height: rowA,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Expanded(
                            flex: 155,
                            child: DashSalesChart(snapshot: snapshot)),
                        const SizedBox(width: 9),
                        Expanded(
                            flex: 100,
                            child: DashPaymentDonut(snapshot: snapshot)),
                        const SizedBox(width: 9),
                        Expanded(
                          flex: 100,
                          child: DashTopProducts(
                            products: snapshot.topProducts,
                            totalRevenue: snapshot.salesTotal,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 9),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Expanded(
                          flex: 155,
                          child: DashRecentInvoices(
                            invoices: snapshot.recent,
                            totalCount: snapshot.invoiceCount,
                          ),
                        ),
                        const SizedBox(width: 9),
                        // الوردية والمخزون على قد محتواهم ومحاذيين من فوق.
                        Expanded(
                          flex: 100,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.start,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              DashShiftCard(
                                  drawer: snapshot.drawer, compact: compact),
                            ],
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          flex: 100,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.start,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              DashLowStockList(
                                items: snapshot.lowStock,
                                total: snapshot.lowStockCount,
                                known: snapshot.lowStockKnown,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// كارت مؤشر فشل تحميله: الضغط عليه بيعيد المحاولة.
///
/// «تعذّر التحميل» من غير طريق لإعادة المحاولة بيخلّي المستخدم يستنى أو
/// يعمل refresh للصفحة كلها، والرقم بيفضل «—» على إنه صفر.
class _RetryableTile extends StatelessWidget {
  const _RetryableTile({
    required this.failed,
    required this.onRetry,
    required this.child,
  });

  final bool failed;
  final VoidCallback onRetry;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!failed) {
      return child;
    }
    return Tooltip(
      message: 'تعذّر التحميل — اضغط لإعادة المحاولة',
      child: InkWell(onTap: onRetry, child: child),
    );
  }
}

/// شريط المؤشرات الخمسة في صندوق واحد بفواصل رفيعة.
class _KpiStrip extends ConsumerWidget {
  const _KpiStrip({required this.snapshot});

  final DashboardSnapshot snapshot;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool showReceivables = ref.watch(canSeeReceivablesProvider);
    // التقرير المعلّق أو الفاشل بيظهر «غير معروف»، مش صفر — وبنفرّق بين
    // «لسه بيحمّل» و«فشل»: الأول بيقول «بيتم التحميل…» والتاني «تعذّر
    // التحميل» مع إعادة محاولة بالضغط. قبل كده الاتنين كانوا «—» مع
    // «تعذّر تحميل المستحقات» حتى وهو لسه بيحمّل (طارق، ٢٥ ديسمبر).
    final AsyncValue<Object?> receivablesAsync = ref.watch(receivablesProvider);
    final bool receivablesLoading =
        !receivablesAsync.hasValue || receivablesAsync.isLoading || receivablesAsync.isRefreshing;
    final bool receivablesFailed = receivablesAsync.hasError;
    final bool receivablesKnown = receivablesAsync.hasValue && !receivablesLoading;
    final AsyncValue<Object?> lowStockAsync = ref.watch(lowStockProvider);
    final bool lowStockLoading =
        !lowStockAsync.hasValue || lowStockAsync.isLoading || lowStockAsync.isRefreshing;
    final bool lowStockFailed = lowStockAsync.hasError;
    final bool lowStockKnown = lowStockAsync.hasValue && !lowStockLoading;
    final double? change = snapshot.salesChangeRatio;
    final int invoiceChange = snapshot.invoiceChange;
    final DrawerSummary? drawer = snapshot.drawer;

    final List<Widget> tiles = <Widget>[
      DashKpiTile(
        label: snapshot.period.salesLabel,
        value: AppFormatters.moneyPlain(snapshot.salesTotal),
        unit: AppFormatters.amountSymbol,
        delta: change == null
            ? '—'
            : '${change >= 0 ? '+' : '-'}${AppFormatters.percent(change.abs() * 100)}',
        deltaTone: change == null ? 'flat' : (change >= 0 ? 'up' : 'down'),
        vs: 'مقابل ${snapshot.period.comparisonLabel}',
        spark: snapshot.daily
            .map((DailySalesPoint p) => p.total)
            .toList(growable: false),
      ),
      DashKpiTile(
        label: snapshot.period.invoicesLabel,
        value: '${snapshot.invoiceCount}',
        unit: 'فاتورة',
        delta: '${invoiceChange >= 0 ? '+' : ''}$invoiceChange',
        deltaTone:
            invoiceChange == 0 ? 'flat' : (invoiceChange > 0 ? 'up' : 'down'),
        vs: 'مقابل ${snapshot.previousInvoiceCount}',
        spark: snapshot.dailyInvoiceCounts
            .map((int v) => v.toDouble())
            .toList(growable: false),
      ),
      DashKpiTile(
        // «المتوقع في الدرج» مش «نقدية الدرج»: ده المتوقع في الوردية المفتوحة،
        // ومش رصيد الدرج النقدي اللي في الخزنة (رقمين مختلفين بنفس الاسم كانا
        // بيلبّسوا).
        label: 'المتوقع في الدرج',
        value: drawer == null ? '—' : AppFormatters.moneyPlain(drawer.expected),
        unit: drawer == null ? '' : AppFormatters.amountSymbol,
        delta: drawer == null ? '—' : (drawer.isOpen ? 'مفتوحة' : 'مقفولة'),
        deltaTone: drawer == null ? 'flat' : (drawer.isOpen ? 'up' : 'flat'),
        vs: drawer == null ? 'مفيش وردية' : 'المتوقع في الدرج',
      ),
      _RetryableTile(
        failed: lowStockFailed,
        onRetry: () => ref.invalidate(lowStockProvider),
        child: DashKpiTile(
          label: 'مخزون منخفض',
          value: lowStockKnown ? '${snapshot.lowStockCount}' : '—',
          unit: lowStockKnown ? 'صنف' : '',
          delta: lowStockKnown ? '${snapshot.outOfStockCount} نفد' : '—',
          deltaTone: lowStockKnown && snapshot.outOfStockCount > 0
              ? 'down'
              : 'flat',
          vs: lowStockLoading
              ? 'بيتم تحميل المخزون…'
              : (lowStockFailed ? 'تعذّر التحميل · اضغط للمحاولة' : 'أقل من الحد الأدنى'),
        ),
      ),
      // Money owed by customers is not a cashier's business: only owner,
      // admin and manager see it.
      // «رصيد العملاء» هو حساب العميل الجاري، وده مش نفس «غير محصل على
      // الفواتير» في شاشة الفواتير: الإشعار الدائن بينزّل الرصيد بس.
      if (showReceivables)
        Tooltip(
          message:
              'إجمالي اللي على العملاء = أرصدة العملاء بعد الإشعارات الدائنة وتسويات الرصيد.\n'
              'شريحة «آجل مبيعات الفترة» في رسم طرق الدفع بتحكي حاجة تانية: مبيعات الفترة دي اللي لسه ما اتحصّلتش.',
          child: _RetryableTile(
            failed: receivablesFailed,
            onRetry: () => ref.invalidate(receivablesProvider),
            child: DashKpiTile(
              label: 'المستحق على العملاء',
              value: receivablesKnown
                  ? AppFormatters.moneyPlain(snapshot.receivables)
                  : '—',
              unit: receivablesKnown ? AppFormatters.amountSymbol : '',
              delta: receivablesKnown ? '${snapshot.receivablesCustomers}' : '—',
              deltaTone: 'flat',
              vs: receivablesLoading
                  ? 'بيتم تحميل المستحقات…'
                  : (receivablesFailed
                      ? 'تعذّر التحميل · اضغط للمحاولة'
                      : 'عميل عليهم مستحقات'),
            ),
          ),
        ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.onBrand,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DashColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (int i = 0; i < tiles.length; i++) ...<Widget>[
              Expanded(child: tiles[i]),
              if (i != tiles.length - 1)
                const VerticalDivider(
                    width: 1, thickness: 1, color: DashColors.lineSoft),
            ],
          ],
        ),
      ),
    );
  }
}
