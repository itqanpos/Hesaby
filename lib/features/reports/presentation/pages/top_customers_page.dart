// lib/features/reports/presentation/pages/top_customers_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';

import '../../../../core/utils/formatters.dart';
import '../../domain/entities/report_document.dart';
import '../../domain/entities/report_period.dart';
import '../../domain/entities/sales_reports.dart';
import '../../domain/repositories/reports_repository.dart';
import '../providers/reports_providers.dart';
import '../widgets/report_page_scaffold.dart';
import '../widgets/report_layout.dart';
import '../widgets/report_print_action.dart';
import '../../../../shared/widgets/report_rows_view.dart';

class TopCustomersPage extends ConsumerStatefulWidget {
  const TopCustomersPage({super.key});

  @override
  ConsumerState<TopCustomersPage> createState() => _TopCustomersPageState();
}

class _TopCustomersPageState extends ConsumerState<TopCustomersPage> {
  Future<void> _changePeriod(ReportPeriod newPeriod) async {
    ref.read(reportPagePeriodProvider.notifier).setPeriod(newPeriod);
    final ReportPeriod p = ref.read(reportPagePeriodProvider);
    await ref
        .read(topCustomersProvider(p).future)
        .catchError((_) => const <TopCustomer>[]);
  }

  ReportDocument? _buildDocument(
    ReportPeriod period,
    List<TopCustomer> customers,
  ) {
    if (customers.isEmpty) return null;

    double totalSpent = 0;
    double totalDue = 0;
    for (final TopCustomer c in customers) {
      totalSpent += c.totalSpent;
      totalDue += c.totalDue;
    }

    return ReportDocument(
      title: 'العملاء الأكثر شراءً',
      periodLabel: period.label,
      companyName: '—',
      generatedAt: DateTime.now(),
      sections: <ReportSection>[
        ReportSection(
          kpis: <ReportKpi>[
            ReportKpi(
              label: 'عدد العملاء',
              value: AppFormatters.integer(customers.length),
            ),
            ReportKpi(
              label: 'إجمالي الشراء',
              value: AppFormatters.money(totalSpent),
              emphasized: true,
            ),
            ReportKpi(
              label: 'إجمالي المستحق',
              value: AppFormatters.money(totalDue),
            ),
          ],
        ),
        ReportSection(
          title: 'التفاصيل',
          table: ReportTable(
            headers: <String>[
              '#',
              'العميل',
              'الفواتير',
              'إجمالي الشراء',
              'المستحق',
            ],
            flex: <double>[0.4, 2.2, 0.9, 1.5, 1.4],
            rows: <List<String>>[
              for (int i = 0; i < customers.length; i++)
                <String>[
                  '${i + 1}',
                  customers[i].customerName,
                  AppFormatters.integer(customers[i].invoiceCount),
                  AppFormatters.money(customers[i].totalSpent),
                  AppFormatters.money(customers[i].totalDue),
                ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ReportPeriod period = ref.watch(reportPagePeriodProvider);
    final AsyncValue<List<TopCustomer>> customersAsync =
        ref.watch(topCustomersProvider(period));

    return ReportPageScaffold(
        layout: ReportLayout.rows,
      // صفحة تقرير = راوت حقيقي (بتتفتح بـgo)، فمحتاجة زرار رجوع صريح
      // بيرجع لمركز التقارير.
      onBack: () => context.go(AppRouter.reportsPath),
      title: 'العملاء الأكثر شراءً',
      period: period,
      onPeriodChanged: _changePeriod,
      isLoading: customersAsync.isLoading,
      errorMessage: customersAsync.hasError
          ? _errorMessage(customersAsync.error!)
          : null,
      onRetry: () => ref.invalidate(topCustomersProvider(period)),
      desktopDocument: customersAsync.maybeWhen(
        data: (List<TopCustomer> customers) => _buildDocument(period, customers),
        orElse: () => null,
      ),
      printAction: ReportPrintAction(
        documentBuilder: () {
          final List<TopCustomer>? list = customersAsync.valueOrNull;
          if (list == null) return null;
          return _buildDocument(period, list);
        },
      ),
      body: customersAsync.when(
        loading: () => const SizedBox.shrink(),
        error: (_, __) => const SizedBox.shrink(),
        data: (List<TopCustomer> customers) => _Body(
          period: period,
          customers: customers,
        ),
      ),
    );
  }

  static String _errorMessage(Object error) {
    if (error is ReportException) {
      return 'تعذّر تحميل التقرير.';
    }
    return 'تعذّر تحميل التقرير.';
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.period,
    required this.customers,
  });

  final ReportPeriod period;
  final List<TopCustomer> customers;

  @override
  Widget build(BuildContext context) {
    if (customers.isEmpty) {
      return const _EmptyState();
    }

    double totalSpent = 0;
    double totalDue = 0;
    for (final TopCustomer c in customers) {
      totalSpent += c.totalSpent;
      totalDue += c.totalDue;
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        const SizedBox(height: 12),
        _SummaryStrip(
          count: customers.length,
          totalSpent: totalSpent,
          totalDue: totalDue,
        ),
        const SizedBox(height: 16),
        ReportRowsView(
          headers: const <String>['#', 'العميل', 'الفواتير', 'إجمالي الشراء', 'المستحق'],
          flex: const <double>[0.4, 2.2, 0.9, 1.5, 1.4],
          priorities: const <int>[1, 4, 2, 9, 9],
          rows: <List<String>>[
            for (int i = 0; i < customers.length; i++)
              <String>[
                '${i + 1}',
                customers[i].customerName,
                AppFormatters.integer(customers[i].invoiceCount),
                AppFormatters.money(customers[i].totalSpent),
                AppFormatters.money(customers[i].totalDue),
              ],
          ],
        ),
      ],
    );
  }
}


class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({
    required this.count,
    required this.totalSpent,
    required this.totalDue,
  });

  final int count;
  final double totalSpent;
  final double totalDue;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: _cell(
                theme,
                scheme,
                'عدد العملاء',
                AppFormatters.integer(count),
                null,
              ),
            ),
            Container(width: 1, height: 32, color: scheme.outlineVariant),
            const SizedBox(width: 14),
            Expanded(
              child: _cell(
                theme,
                scheme,
                'إجمالي الشراء',
                AppFormatters.money(totalSpent),
                scheme.primary,
              ),
            ),
            Container(width: 1, height: 32, color: scheme.outlineVariant),
            const SizedBox(width: 14),
            Expanded(
              child: _cell(
                theme,
                scheme,
                'المستحق',
                AppFormatters.money(totalDue),
                totalDue > 0 ? scheme.error : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(
    ThemeData theme,
    ColorScheme scheme,
    String label,
    String value,
    Color? valueColor,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: valueColor ?? scheme.onSurface,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}


class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.people_outline, size: 48, color: scheme.outline),
            const SizedBox(height: 12),
            Text(
              'لا توجد مبيعات لعميل مسجل',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
