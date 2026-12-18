// lib/features/reports/presentation/pages/customer_aging_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';

import '../../domain/entities/aging_reports.dart';
import '../../domain/entities/report_document.dart';
import '../../domain/entities/report_period.dart';
import '../../domain/repositories/reports_repository.dart';
import '../providers/reports_providers.dart';
import '../widgets/report_page_scaffold.dart';
import '../widgets/report_layout.dart';
import '../widgets/report_print_action.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/report_rows_view.dart';

/// Customer aging report — distribution of each customer's outstanding
/// balance across four time buckets (0–30 / 31–60 / 61–90 / 90+ days).
///
/// This is a *state* report (no period): it shows the aging of the current
/// `customers.balance`, computed with a simplified FIFO rule on the
/// confirmed invoices.
class CustomerAgingPage extends ConsumerWidget {
  const CustomerAgingPage({super.key});

  static NumberFormat get _money => NumberFormat.currency(
    locale: 'ar_EG',
    symbol: '${AppFormatters.currencySymbol} ',
    decimalDigits: 2,
  );

  ReportDocument? _buildDocument(AgingReport report) {
    if (report.isEmpty) return null;

    return ReportDocument(
      title: 'أعمار ديون العملاء',
      periodLabel: 'حتى اللحظة',
      companyName: '—',
      generatedAt: DateTime.now(),
      sections: <ReportSection>[
        ReportSection(
          kpis: <ReportKpi>[
            ReportKpi(
              label: 'إجمالي الديون',
              value: _money.format(report.totals.total),
              emphasized: true,
            ),
            ReportKpi(
              label: 'عدد العملاء',
              value: '${report.customerCount}',
            ),
            ReportKpi(
              label: '0-30 يوم',
              value: _money.format(report.totals.days0to30),
            ),
            ReportKpi(
              label: '31-60 يوم',
              value: _money.format(report.totals.days31to60),
            ),
            ReportKpi(
              label: '61-90 يوم',
              value: _money.format(report.totals.days61to90),
            ),
            ReportKpi(
              label: '+90 يوم',
              value: _money.format(report.totals.days90plus),
              emphasized: report.totals.days90plus > 0,
            ),
          ],
        ),
        ReportSection(
          title: 'التفاصيل حسب العميل',
          table: ReportTable(
            headers: const <String>[
              'العميل',
              '0-30',
              '31-60',
              '61-90',
              '+90',
              'الإجمالي',
            ],
            rows: <List<String>>[
              for (final CustomerAgingRow r in report.rows)
                <String>[
                  r.customerName,
                  r.buckets.days0to30 > 0
                      ? _money.format(r.buckets.days0to30)
                      : '—',
                  r.buckets.days31to60 > 0
                      ? _money.format(r.buckets.days31to60)
                      : '—',
                  r.buckets.days61to90 > 0
                      ? _money.format(r.buckets.days61to90)
                      : '—',
                  r.buckets.days90plus > 0
                      ? _money.format(r.buckets.days90plus)
                      : '—',
                  _money.format(r.balance),
                ],
            ],
            flex: const <double>[3, 2, 2, 2, 2, 2],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<AgingReport> reportAsync =
        ref.watch(customerAgingProvider);

    return ReportPageScaffold(
        layout: ReportLayout.rows,
      // صفحة تقرير = راوت حقيقي (بتتفتح بـgo)، فمحتاجة زرار رجوع صريح
      // بيرجع لمركز التقارير.
      onBack: () => context.go(AppRouter.reportsPath),
      title: 'أعمار ديون العملاء',
      period: const ReportPeriod(type: ReportPeriodType.all),
      onPeriodChanged: (_) {},
      showPeriod: false,
      isLoading: reportAsync.isLoading,
      errorMessage:
          reportAsync.hasError ? _errorMessage(reportAsync.error!) : null,
      onRetry: () => ref.invalidate(customerAgingProvider),
      printAction: ReportPrintAction(
        documentBuilder: () {
          final AgingReport? report = reportAsync.valueOrNull;
          if (report == null) return null;
          return _buildDocument(report);
        },
      ),
      desktopDocument: reportAsync.maybeWhen(
        data: (AgingReport report) => _buildDocument(report),
        orElse: () => null,
      ),
      body: reportAsync.when(
        loading: () => const SizedBox.shrink(),
        error: (_, __) => const SizedBox.shrink(),
        data: (AgingReport report) => _AgingBody(
          report: report,
          money: _money,
        ),
      ),
    );
  }

  static String _errorMessage(Object error) {
    if (error is ReportException) {
      switch (error.type) {
        case ReportFailureType.network:
          return 'تعذّر الاتصال بالخادم.';
        case ReportFailureType.unauthorized:
          return 'انتهت صلاحية الجلسة.';
        case ReportFailureType.notFound:
          return 'البيانات المطلوبة غير متوفرة.';
        case ReportFailureType.invalidResponse:
          return 'تعذّر قراءة البيانات.';
        case ReportFailureType.unknown:
          return 'تعذّر تحميل التقرير.';
      }
    }
    return 'تعذّر تحميل التقرير.';
  }
}

// ============================================================================
// Body
// ============================================================================

class _AgingBody extends StatelessWidget {
  const _AgingBody({required this.report, required this.money});

  final AgingReport report;
  final NumberFormat money;

  @override
  Widget build(BuildContext context) {
    if (report.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.check_circle_outline,
                size: 48,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(
                'لا توجد ديون مستحقة على أي عميل.',
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        _TotalsCard(report: report, money: money),
        const SizedBox(height: 12),
        _BucketsGrid(buckets: report.totals, money: money),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'التفاصيل حسب العميل',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
        const SizedBox(height: 8),
        ReportRowsView(
          headers: const <String>[
            'العميل', '0-30', '31-60', '61-90', '+90', 'الإجمالي',
          ],
          flex: const <double>[2.0, 1.0, 1.0, 1.0, 1.0, 1.2],
          priorities: const <int>[6, 5, 4, 3, 2, 9],
          rows: <List<String>>[
            for (final CustomerAgingRow r in report.rows)
              <String>[
                r.customerName,
                r.buckets.days0to30 > 0
                    ? money.format(r.buckets.days0to30)
                    : '—',
                r.buckets.days31to60 > 0
                    ? money.format(r.buckets.days31to60)
                    : '—',
                r.buckets.days61to90 > 0
                    ? money.format(r.buckets.days61to90)
                    : '—',
                r.buckets.days90plus > 0
                    ? money.format(r.buckets.days90plus)
                    : '—',
                money.format(r.balance),
              ],
          ],
        ),
      ],
    );
  }
}

// ============================================================================
// Totals hero card
// ============================================================================

class _TotalsCard extends StatelessWidget {
  const _TotalsCard({required this.report, required this.money});

  final AgingReport report;
  final NumberFormat money;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: <Color>[scheme.error, scheme.errorContainer],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: scheme.error.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.account_balance_wallet_outlined,
                  color: scheme.onError,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  'إجمالي الديون المستحقة',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onError.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              money.format(report.totals.total),
              style: theme.textTheme.displaySmall?.copyWith(
                color: scheme.onError,
                fontWeight: FontWeight.w900,
                height: 1.1,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            Text(
              '${report.customerCount} عميل',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onError.withValues(alpha: 0.9),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Buckets grid
// ============================================================================

class _BucketsGrid extends StatelessWidget {
  const _BucketsGrid({required this.buckets, required this.money});

  final AgingBuckets buckets;
  final NumberFormat money;

  @override
  Widget build(BuildContext context) {
    final double total = buckets.total;
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _BucketCard(
                label: '0-30 يوم',
                value: buckets.days0to30,
                total: total,
                color: const Color(0xFF0F7B6C),
                money: money,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _BucketCard(
                label: '31-60 يوم',
                value: buckets.days31to60,
                total: total,
                color: const Color(0xFFF9A825),
                money: money,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: _BucketCard(
                label: '61-90 يوم',
                value: buckets.days61to90,
                total: total,
                color: const Color(0xFFEF6C00),
                money: money,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _BucketCard(
                label: '+90 يوم',
                value: buckets.days90plus,
                total: total,
                color: const Color(0xFFC62828),
                money: money,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _BucketCard extends StatelessWidget {
  const _BucketCard({
    required this.label,
    required this.value,
    required this.total,
    required this.color,
    required this.money,
  });

  final String label;
  final double value;
  final double total;
  final Color color;
  final NumberFormat money;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double share = total > 0 ? (value / total).clamp(0.0, 1.0) : 0;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: value > 0
              ? color.withValues(alpha: 0.5)
              : scheme.outlineVariant,
          width: value > 0 ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              money.format(value),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: value > 0 ? color : scheme.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: share,
                minHeight: 4,
                backgroundColor: scheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Customer row card
// ============================================================================


