// lib/features/reports/presentation/pages/stock_valuation_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/mobile_split_table.dart';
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
import '../widgets/stock_valuation_row_cells.dart';

/// كمية بالمخزن أو بالعهدة — بنفس دقة الكمية الكلية (4 خانات) عشان
/// «في المخزن + مع المناديب = الإجمالي» يطابق بالنظر.
String _qty(double value) => AppFormatters.quantity(value);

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
            showHeaders: true,
            headers: <String>[
              '#',
              'المنتج',
              'في المخزن',
              'مع المناديب',
              'الإجمالي',
              'متوسط التكلفة',
              'القيمة',
            ],
            flex: <double>[0.4, 2.2, 1.0, 1.1, 1.0, 1.3, 1.4],
            rows: <List<String>>[
              for (int i = 0; i < report.items.length; i++)
                <String>[
                  '${i + 1}',
                  report.items[i].productName,
                  _qty(report.items[i].warehouseQty),
                  _qty(report.items[i].custodyQty),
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
        // على الديسكتوب الشاشة دي جدول زي الموبايل بالظبط، مش قائمة صفوف.
        layout: ReportLayout.tables,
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
      return const AppEmptyView(
        icon: Icons.warehouse_outlined,
        message: 'لا يوجد مخزون حاليًا',
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        _SummaryStrip(report: report),
        const SizedBox(height: 16),
        _StockTable(report: report),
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
              'إجمالي قيمة المخزون (مخزن + عهدة)',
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
            const SizedBox(height: AppSpacing.s10),
            Wrap(
              spacing: 18,
              runSpacing: 6,
              children: <Widget>[
                _SplitChip(
                  label: 'في المخزن',
                  value: AppFormatters.quantity(
                    report.items.fold<double>(
                        0, (double s, StockValuationItem i) => s + i.warehouseQty),
                  ),
                ),
                _SplitChip(
                  label: 'مع المناديب',
                  value: AppFormatters.quantity(
                    report.items.fold<double>(
                        0, (double s, StockValuationItem i) => s + i.custodyQty),
                  ),
                ),
                _SplitChip(
                  label: 'الإجمالي',
                  value: AppFormatters.quantity(report.totalQuantity),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}




/// رقم صغير جوه شريط الملخص: «في المخزن 361» · «مع المناديب 39».
class _SplitChip extends StatelessWidget {
  const _SplitChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color onPrimary = theme.colorScheme.onPrimary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: onPrimary.withValues(alpha: 0.75),
          ),
        ),
        const SizedBox(width: AppSpacing.s4),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: onPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}


/// جدول المخزون على الموبايل: خمسة أعمدة ظاهرة، من غير سكرول أفقي.
///
/// «متوسط التكلفة» مش هنا — بياكل عرض ومش أساسي في نظرة سريعة، وموجود في
/// ورقة A4. اسم المنتج هو العمود الواسع وبيلفّ على سطرين لو طال.
class _StockTable extends StatelessWidget {
  const _StockTable({required this.report});

  final StockValuationReport report;

  static const List<String> _headers = <String>[
    'المنتج',
    'في المخزن',
    'مع المناديب',
    'الإجمالي',
    'القيمة',
  ];

  @override
  Widget build(BuildContext context) {
    return MobileSplitTable(
      headers: _headers,
      flex: const <double>[3.4, 1.05, 1.3, 1.3, 2.0],
      moneyColumn: 4,
      rows: <List<String>>[
        for (final StockValuationItem item in report.items)
          <String>[
            item.productName,
            _qty(item.warehouseQty),
            _qty(item.custodyQty),
            _qty(item.quantityOnHand),
            AppFormatters.moneyPlain(item.totalValue),
          ],
      ],
    );
  }
}
