// lib/features/reports/presentation/pages/stock_valuation_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';

import '../../../../core/utils/formatters.dart';
import '../../domain/entities/inventory_reports.dart';
import '../../domain/entities/report_document.dart';
import '../../domain/entities/report_period.dart';
import '../../domain/repositories/reports_repository.dart';
import '../providers/reports_providers.dart';
import '../widgets/report_page_scaffold.dart';
import '../widgets/report_layout.dart';
import '../widgets/report_print_action.dart';
import '../../../../shared/widgets/report_rows_view.dart';
import '../widgets/stock_valuation_row_cells.dart';

StockValuationRowCells _cells(StockValuationItem item) =>
    StockValuationRowCells.build(
      quantityOnHand: item.quantityOnHand,
      averageCost: item.averageCost,
      totalValue: item.totalValue,
    );

class StockValuationPage extends ConsumerStatefulWidget {
  const StockValuationPage({super.key});

  @override
  ConsumerState<StockValuationPage> createState() =>
      _StockValuationPageState();
}

class _StockValuationPageState extends ConsumerState<StockValuationPage> {
  ReportDocument? _buildDocument(StockValuationReport report) {
    if (report.isEmpty) return null;

    return ReportDocument(
      title: 'تقييم المخزون',
      companyName: '—',
      generatedAt: DateTime.now(),
      sections: <ReportSection>[
        ReportSection(
          kpis: <ReportKpi>[
            ReportKpi(
              label: 'إجمالي القيمة',
              value: AppFormatters.money(report.totalValue),
              emphasized: true,
            ),
            ReportKpi(
              label: 'عدد المنتجات',
              value: AppFormatters.integer(report.itemCount),
            ),
            ReportKpi(
              label: 'إجمالي الكميات',
              value: AppFormatters.quantity(report.totalQuantity),
            ),
          ],
        ),
        ReportSection(
          title: 'تفاصيل المخزون',
          table: ReportTable(
            headers: <String>[
              '#',
              'المنتج',
              'الكمية',
              'متوسط التكلفة',
              'القيمة',
            ],
            flex: <double>[0.4, 2.4, 1.0, 1.3, 1.4],
            rows: <List<String>>[
              for (int i = 0; i < report.items.length; i++)
                <String>[
                  '${i + 1}',
                  report.items[i].productName,
                  _cells(report.items[i]).quantityText,
                  _cells(report.items[i]).unitCostText,
                  AppFormatters.money(report.items[i].totalValue),
                ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<StockValuationReport> reportAsync =
        ref.watch(stockValuationProvider);

    return ReportPageScaffold(
        layout: ReportLayout.rows,
      // صفحة تقرير = راوت حقيقي (بتتفتح بـgo)، فمحتاجة زرار رجوع صريح
      // بيرجع لمركز التقارير.
      onBack: () => context.go(AppRouter.reportsPath),
      title: 'تقييم المخزون',
      period: const ReportPeriod(type: ReportPeriodType.all),
      onPeriodChanged: (_) {},
      isLoading: reportAsync.isLoading,
      errorMessage:
          reportAsync.hasError ? _errorMessage(reportAsync.error!) : null,
      onRetry: () => ref.invalidate(stockValuationProvider),
      showPeriod: false,
      desktopDocument: reportAsync.maybeWhen(
        data: (StockValuationReport report) => _buildDocument(report),
        orElse: () => null,
      ),
      printAction: ReportPrintAction(
        documentBuilder: () {
          final StockValuationReport? report = reportAsync.valueOrNull;
          if (report == null) return null;
          return _buildDocument(report);
        },
      ),
      body: reportAsync.when(
        loading: () => const SizedBox.shrink(),
        error: (_, __) => const SizedBox.shrink(),
        data: (StockValuationReport report) => _Body(report: report),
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
  const _Body({required this.report});

  final StockValuationReport report;

  @override
  Widget build(BuildContext context) {
    if (report.isEmpty) {
      return const _EmptyState();
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        _SummaryStrip(report: report),
        const SizedBox(height: 16),
        ReportRowsView(
          headers: const <String>['#', 'المنتج', 'الكمية', 'متوسط التكلفة', 'القيمة'],
          flex: const <double>[0.4, 2.4, 1.0, 1.3, 1.4],
          priorities: const <int>[1, 4, 2, 3, 9],
          rows: <List<String>>[
            for (int i = 0; i < report.items.length; i++)
              <String>[
                '${i + 1}',
                report.items[i].productName,
                _cells(report.items[i]).quantityText,
                _cells(report.items[i]).unitCostText,
                AppFormatters.money(report.items[i].totalValue),
              ],
          ],
        ),
      ],
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({required this.report});

  final StockValuationReport report;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: <Color>[scheme.primary, scheme.primaryContainer],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'إجمالي قيمة المخزون',
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onPrimary.withValues(alpha: 0.85),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppFormatters.money(report.totalValue),
              style: theme.textTheme.headlineMedium?.copyWith(
                color: scheme.onPrimary,
                fontWeight: FontWeight.w900,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              '${AppFormatters.integer(report.itemCount)} منتج',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onPrimary.withValues(alpha: 0.9),
              ),
            ),
          ],
        ),
      ),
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
            Icon(Icons.warehouse_outlined, size: 48, color: scheme.outline),
            const SizedBox(height: 12),
            Text(
              'لا يوجد مخزون حاليًا',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
