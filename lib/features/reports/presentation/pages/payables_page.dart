// lib/features/reports/presentation/pages/payables_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';

import '../../../../core/utils/formatters.dart';
import '../../domain/entities/financial_reports.dart';
import '../../domain/entities/report_document.dart';
import '../../domain/entities/report_period.dart';
import '../../domain/repositories/reports_repository.dart';
import '../providers/reports_providers.dart';
import '../widgets/report_page_scaffold.dart';
import '../widgets/report_print_action.dart';
import '../../../../shared/widgets/report_table_view.dart';

/// «المتبقي» بيتعرض بإشارة سالبة صريحة قبل الأرقام.
///
/// `money()` بتحط الإشارة قبل رمز العملة (`-ج.م 601.00`)، وفي سطر عربي الرمز
/// بياخد أول المكان فالإشارة بتزحلق لآخر السطر وبتتقري كأنها مش موجودة —
/// الكارت بيقول 601.00 والجدول بيقول −21.00 و−580.00. سالب المتبقي معناه إن
/// مرتجعات المورد أكبر من مستحقه (إحنا اللي علينا فلوس)، فلازم يبان.
String _dueText(double value) {
  if (value < -0.005) {
    return '\u2212 ${AppFormatters.moneyPlain(-value)} '
        '${AppFormatters.currencySymbol}';
  }
  return AppFormatters.money(value);
}

class PayablesPage extends ConsumerStatefulWidget {
  const PayablesPage({super.key});

  @override
  ConsumerState<PayablesPage> createState() => _PayablesPageState();
}

class _PayablesPageState extends ConsumerState<PayablesPage> {
  Future<void> _changePeriod(ReportPeriod newPeriod) async {
    ref.read(reportPagePeriodProvider.notifier).setPeriod(newPeriod);
    final ReportPeriod p = ref.read(reportPagePeriodProvider);
    await ref
        .read(payablesProvider(p).future)
        .catchError((_) => PayablesReport.empty(p));
  }

  ReportDocument? _buildDocument(
    ReportPeriod period,
    PayablesReport report,
  ) {
    if (report.isEmpty) return null;

    return ReportDocument(
      title: 'الموردون',
      periodLabel: period.label,
      companyName: '—',
      generatedAt: DateTime.now(),
      sections: <ReportSection>[
        ReportSection(
          kpis: <ReportKpi>[
            ReportKpi(
              label: 'إجمالي المشتريات',
              value: AppFormatters.money(report.totalPurchases),
              emphasized: true,
            ),
            ReportKpi(
              label: 'المدفوع',
              value: AppFormatters.money(report.totalPaid),
            ),
            ReportKpi(
              label: 'المتبقي',
              value: _dueText(report.totalDue),
            ),
            ReportKpi(
              label: 'عدد الموردين',
              value: AppFormatters.integer(report.supplierCount),
            ),
          ],
        ),
        ReportSection(
          title: 'التفاصيل',
          table: ReportTable(
            headers: <String>[
              '#',
              'المورد',
              'الفواتير',
              'إجمالي',
              'المدفوع',
              'المستحق',
            ],
            flex: <double>[0.4, 2.2, 0.8, 1.2, 1.2, 1.2],
            rows: <List<String>>[
              for (int i = 0; i < report.items.length; i++)
                <String>[
                  '${i + 1}',
                  report.items[i].supplierName,
                  AppFormatters.integer(report.items[i].invoiceCount),
                  AppFormatters.money(report.items[i].totalPurchases),
                  AppFormatters.money(report.items[i].totalPaid),
                  _dueText(report.items[i].totalDue),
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
    final AsyncValue<PayablesReport> reportAsync =
        ref.watch(payablesProvider(period));

    return ReportPageScaffold(
      // صفحة تقرير = راوت حقيقي (بتتفتح بـgo)، فمحتاجة زرار رجوع صريح
      // بيرجع لمركز التقارير.
      onBack: () => context.go(AppRouter.reportsPath),
      title: 'الموردون',
      period: period,
      onPeriodChanged: _changePeriod,
      isLoading: reportAsync.isLoading,
      errorMessage:
          reportAsync.hasError ? _errorMessage(reportAsync.error!) : null,
      onRetry: () => ref.invalidate(payablesProvider(period)),
      desktopDocument: reportAsync.maybeWhen(
        data: (PayablesReport report) => _buildDocument(period, report),
        orElse: () => null,
      ),
      printAction: ReportPrintAction(
        documentBuilder: () {
          final PayablesReport? report = reportAsync.valueOrNull;
          if (report == null) return null;
          return _buildDocument(period, report);
        },
      ),
      body: reportAsync.when(
        loading: () => const SizedBox.shrink(),
        error: (_, __) => const SizedBox.shrink(),
        data: (PayablesReport report) => _Body(report: report),
      ),
    );
  }

  /// TEMPORARY diagnostic: surfaces the underlying cause of any failure
  /// so we can identify the real problem instead of the generic
  /// "could not load" message. Revert this to a friendly message once the
  /// bug is fixed.
  static String _errorMessage(Object error) {
    if (error is ReportException) {
      final Object? cause = error.cause;
      final String causeText = cause?.toString() ?? '(no cause)';
      return 'تعذّر تحميل تقرير الموردين.\n\n'
          'النوع: ${error.type.name}\n\n'
          'السبب:\n$causeText';
    }
    return 'تعذّر تحميل التقرير.\n\n${error.toString()}';
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.report});

  final PayablesReport report;

  @override
  Widget build(BuildContext context) {
    if (report.isEmpty) {
      return const _EmptyState();
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        _SummaryCard(report: report),
        const SizedBox(height: 16),
        ReportTableView(
          headers: const <String>[
            '#', 'المورد', 'الفواتير', 'إجمالي', 'المدفوع', 'المستحق',
          ],
          flex: const <double>[0.4, 2.2, 0.8, 1.2, 1.2, 1.2],
          priorities: const <int>[1, 4, 2, 9, 9, 9],
          rows: <List<String>>[
            for (int i = 0; i < report.items.length; i++)
              <String>[
                '${i + 1}',
                report.items[i].supplierName,
                AppFormatters.integer(report.items[i].invoiceCount),
                AppFormatters.money(report.items[i].totalPurchases),
                AppFormatters.money(report.items[i].totalPaid),
                _dueText(report.items[i].totalDue),
              ],
          ],
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.report});

  final PayablesReport report;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: <Color>[
            const Color(0xFF00838F),
            const Color(0xFF4DD0E1),
          ],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF00838F).withValues(alpha: 0.25),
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
            Text(
              'إجمالي المشتريات',
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onPrimary.withValues(alpha: 0.9),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppFormatters.money(report.totalPurchases),
              style: theme.textTheme.displaySmall?.copyWith(
                color: scheme.onPrimary,
                fontWeight: FontWeight.w900,
                height: 1.1,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: _cell(
                    theme,
                    scheme,
                    'المدفوع',
                    AppFormatters.money(report.totalPaid),
                  ),
                ),
                Expanded(
                  child: _cell(
                    theme,
                    scheme,
                    'المتبقي',
                    _dueText(report.totalDue),
                    isNegative: report.totalDue < -0.005,
                  ),
                ),
                Expanded(
                  child: _cell(
                    theme,
                    scheme,
                    'الموردون',
                    AppFormatters.integer(report.supplierCount),
                  ),
                ),
              ],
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
    String value, {
    bool isNegative = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onPrimary.withValues(alpha: 0.85),
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          // الأرقام والإشارة بتترتيب LTR جوه سطر عربي، عشان السالب يفضل
          // جنب الرقم مش في آخر السطر.
          textDirection: TextDirection.ltr,
          style: theme.textTheme.titleSmall?.copyWith(
            color: isNegative ? const Color(0xFFFFCDD2) : scheme.onPrimary,
            fontWeight: FontWeight.w800,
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
            Icon(
              Icons.local_shipping_outlined,
              size: 48,
              color: scheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              'لا توجد مشتريات مؤكدة',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
