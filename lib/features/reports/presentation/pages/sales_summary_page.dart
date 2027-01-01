// lib/features/reports/presentation/pages/sales_summary_page.dart

import 'package:flutter/material.dart';
import '../../../../app/theme/app_colors.dart';

import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/data_as_of_banner.dart';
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

class SalesSummaryPage extends ConsumerStatefulWidget {
  const SalesSummaryPage({super.key});

  @override
  ConsumerState<SalesSummaryPage> createState() => _SalesSummaryPageState();
}

class _SalesSummaryPageState extends ConsumerState<SalesSummaryPage> {
  Future<void> _changePeriod(ReportPeriod newPeriod) async {
    ref.read(reportPagePeriodProvider.notifier).setPeriod(newPeriod);
    final ReportPeriod p = ref.read(reportPagePeriodProvider);
    await ref
        .read(salesSummaryProvider(p).future)
        .catchError((_) => SalesSummary.empty(p));
  }

  /// Returns the localized percent string for a ratio (0..1).
  ///
  /// `AppFormatters.percent` expects a value in 0..100, so we multiply.
  static String _ratio(double ratio) {
    if (!ratio.isFinite) return '—';
    return AppFormatters.percent(ratio * 100);
  }

  ReportDocument? _buildDocument(
    ReportPeriod period,
    SalesSummary summary,
  ) {
    if (summary.confirmedCount == 0 && summary.draftCount == 0) {
      return null;
    }

    return ReportDocument(
      title: 'ملخص المبيعات',
      periodLabel: period.label,
      companyName: '—',
      generatedAt: DateTime.now(),
      sections: <ReportSection>[
        ReportSection(
          kpis: <ReportKpi>[
            ReportKpi(
              label: 'صافي المبيعات',
              value: AppFormatters.money(summary.netSales),
              emphasized: true,
            ),
            ReportKpi(
              label: 'إجمالي المبيعات',
              value: AppFormatters.money(summary.totalSales),
            ),
            ReportKpi(
              label: 'المحصَّل',
              value: AppFormatters.money(summary.totalPaid),
            ),
            ReportKpi(
              label: 'غير محصَّل',
              value: AppFormatters.money(summary.totalDue),
            ),
            if (summary.creditNotesTotal > 0.005)
              ReportKpi(
                label: 'منها إشعارات دائنة',
                value: AppFormatters.money(summary.creditNotesTotal),
              ),
            ReportKpi(
              label: 'متوسط الفاتورة',
              value: AppFormatters.money(summary.averageInvoice),
            ),
            ReportKpi(
              label: 'عدد الفواتير',
              value: AppFormatters.integer(summary.confirmedCount),
            ),
          ],
        ),
        ReportSection(
          title: 'تفاصيل الفواتير',
          lines: <ReportLine>[
            ReportLine(
              label: 'مؤكدة',
              value: AppFormatters.integer(summary.confirmedCount),
            ),
            ReportLine(
              label: 'مسودة',
              value: AppFormatters.integer(summary.draftCount),
            ),
            ReportLine(
              label: 'ملغاة',
              value: AppFormatters.integer(summary.cancelledCount),
            ),
          ],
        ),
        ReportSection(
          title: 'الإيرادات والخصومات',
          lines: <ReportLine>[
            ReportLine(
              label: 'إجمالي المبيعات',
              value: AppFormatters.money(summary.totalSales),
            ),
            ReportLine(
              label: 'إجمالي الخصومات',
              value: AppFormatters.money(summary.totalDiscount),
            ),
            // Returns are taken off the total, so the line shows them with a
            // minus: without it the numbers looked like they did not add up
            // (960 in, 855 net, 5 discounts, and nothing explaining the 105).
            ReportLine(
              label: 'المرتجعات',
              value: summary.returnTotal == 0
                  ? AppFormatters.money(0)
                  : AppFormatters.money(-summary.returnTotal),
            ),
            ReportLine(
              label: 'إجمالي الضريبة',
              value: AppFormatters.money(summary.totalTax),
            ),
          ],
        ),
        ReportSection(
          title: 'المرتجعات',
          lines: <ReportLine>[
            ReportLine(
              label: 'عدد المرتجعات',
              value: AppFormatters.integer(summary.returnCount),
            ),
            ReportLine(
              label: 'قيمة المرتجعات',
              value: AppFormatters.money(summary.returnTotal),
            ),
            if (summary.creditNotesTotal > 0.005)
              ReportLine(
                label: 'منها إشعارات دائنة (خصمت من فواتيرها)',
                value: AppFormatters.money(summary.creditNotesTotal),
              ),
            ReportLine(
              label: 'نسبة المرتجعات',
              value: summary.totalSales > 0
                  ? _ratio(summary.returnTotal / summary.totalSales)
                  : (summary.returnCount > 0
                      ? 'مرتجعات بدون مبيعات'
                      : '—'),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ReportPeriod period = ref.watch(reportPagePeriodProvider);
    final AsyncValue<SalesSummary> summaryAsync =
        ref.watch(salesSummaryProvider(period));

    return ReportPageScaffold(
        layout: ReportLayout.rows,
      // صفحة تقرير = راوت حقيقي (بتتفتح بـgo)، فمحتاجة زرار رجوع صريح
      // بيرجع لمركز التقارير.
      onBack: () => context.go(AppRouter.reportsPath),
      title: 'ملخص المبيعات',
      // أوفلاين: الأرقام من آخر نسخة محفوظة، والسطر بيقول من إمتى.
      banner: DataAsOfBanner(asOf: salesSummaryAsOf(ref, period)),
      period: period,
      onPeriodChanged: _changePeriod,
      isLoading: summaryAsync.isLoading,
      errorMessage: summaryAsync.hasError
          ? _errorMessage(summaryAsync.error!)
          : null,
      onRetry: () => ref.invalidate(salesSummaryProvider(period)),
      desktopDocument: summaryAsync.maybeWhen(
        data: (SalesSummary summary) => _buildDocument(period, summary),
        orElse: () => null,
      ),
      printAction: ReportPrintAction(
        documentBuilder: () {
          final SalesSummary? summary = summaryAsync.valueOrNull;
          if (summary == null) return null;
          return _buildDocument(period, summary);
        },
      ),
      body: summaryAsync.when(
        loading: () => const SizedBox.shrink(),
        error: (_, __) => const SizedBox.shrink(),
        data: (SalesSummary summary) => _SummaryBody(summary: summary),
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

class _SummaryBody extends StatelessWidget {
  const _SummaryBody({required this.summary});

  final SalesSummary summary;

  /// Localised percent string for a ratio (0..1).
  static String _ratio(double ratio) {
    if (!ratio.isFinite) return '—';
    return AppFormatters.percent(ratio * 100);
  }

  @override
  Widget build(BuildContext context) {
    // مفيش فواتير ولا مرتجعات في الفترة: الحالة الفاضية أوضح من كروت أصفار.
    if (summary.confirmedCount == 0 &&
        summary.draftCount == 0 &&
        summary.cancelledCount == 0 &&
        summary.returnCount == 0) {
      return const AppEmptyView(
        icon: Icons.receipt_long_outlined,
        message: 'لا توجد فواتير في الفترة المختارة.',
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        const SizedBox(height: 12),
        _HeroCard(
          title: 'صافي المبيعات',
          value: AppFormatters.money(summary.netSales),
          subtitle: 'من '
              '${AppFormatters.integer(summary.confirmedCount)} فاتورة مؤكدة',
        ),
        if (summary.returnsExceedSales) ...<Widget>[
          const SizedBox(height: 8),
          _WarningNote(
            'المرتجعات أكبر من المبيعات في هذه الفترة '
            '(${AppFormatters.money(summary.returnTotal)} مرتجعات مقابل '
            '${AppFormatters.money(summary.totalSales)} مبيعات)، '
            'فصافي المبيعات سالب.',
          ),
        ],
        const SizedBox(height: 12),
        _StatsGrid(summary: summary),
        const SizedBox(height: 16),
        _SectionCard(
          title: 'تفاصيل الفواتير',
          rows: <_RowData>[
            _RowData(
              'مؤكدة',
              AppFormatters.integer(summary.confirmedCount),
            ),
            _RowData(
              'مسودة',
              AppFormatters.integer(summary.draftCount),
            ),
            _RowData(
              'ملغاة',
              AppFormatters.integer(summary.cancelledCount),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: 'الإيرادات والخصومات',
          rows: <_RowData>[
            _RowData(
              'إجمالي المبيعات',
              AppFormatters.money(summary.totalSales),
            ),
            _RowData(
              'إجمالي الخصومات',
              AppFormatters.money(summary.totalDiscount),
            ),
            _RowData(
              'إجمالي الضريبة',
              AppFormatters.money(summary.totalTax),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: 'المرتجعات',
          rows: <_RowData>[
            _RowData(
              'عدد المرتجعات',
              AppFormatters.integer(summary.returnCount),
            ),
            _RowData(
              'قيمة المرتجعات',
              AppFormatters.money(summary.returnTotal),
            ),
            _RowData(
              'نسبة المرتجعات',
              summary.totalSales > 0
                  ? _ratio(summary.returnTotal / summary.totalSales)
                  : (summary.returnCount > 0
                      ? 'مرتجعات بدون مبيعات'
                      : '—'),
            ),
          ],
        ),
      ],
    );
  }
}

/// A plain warning strip: the numbers above are real, and they are bad.
class _WarningNote extends StatelessWidget {
  const _WarningNote(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: scheme.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}


class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.title,
    required this.value,
    required this.subtitle,
  });

  final String title;
  final String value;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: <Color>[scheme.primary, scheme.primaryContainer],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: scheme.primary.withValues(alpha: 0.25),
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
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onPrimary.withValues(alpha: 0.85),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: theme.textTheme.displaySmall?.copyWith(
                color: scheme.onPrimary,
                fontWeight: FontWeight.w900,
                height: 1.1,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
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

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.summary});

  final SalesSummary summary;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _StatCard(
                icon: Icons.receipt_long_outlined,
                color: AppColors.accent,
                label: 'إجمالي المبيعات',
                value: AppFormatters.money(summary.totalSales),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatCard(
                icon: Icons.account_balance_wallet_outlined,
                color: AppColors.moneyPositive,
                label: 'المحصَّل',
                value: AppFormatters.money(summary.totalPaid),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: _StatCard(
                icon: Icons.error_outline,
                color: AppColors.dangerRich,
                label: 'غير محصَّل',
                value: AppFormatters.money(summary.totalDue),
                emphasize: summary.totalDue > 0,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StatCard(
                icon: Icons.calculate_outlined,
                color: AppColors.info,
                label: 'متوسط الفاتورة',
                value: AppFormatters.money(summary.averageInvoice),
              ),
            ),
          ],
        ),
        // المستخدم لازم يعرف ليه «غير محصَّل» أقل من مجموع مستحق الفواتير.
        if (summary.creditNotesTotal > 0.005)
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 4),
            child: Row(
              children: <Widget>[
                const Icon(Icons.info_outline,
                    size: 14, color: AppColors.metaMuted),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'غير المحصَّل بعد خصم إشعارات دائنة على فواتيرها '
                    '${AppFormatters.money(summary.creditNotesTotal)}',
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.metaMuted),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: emphasize
              ? color.withValues(alpha: 0.5)
              : scheme.outlineVariant,
          width: emphasize ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 16, color: color),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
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
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.rows});

  final String title;
  final List<_RowData> rows;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            for (int i = 0; i < rows.length; i++) ...<Widget>[
              _row(theme, scheme, rows[i]),
              if (i < rows.length - 1) const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(ThemeData theme, ColorScheme scheme, _RowData data) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            data.label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Text(
          data.value,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _RowData {
  const _RowData(this.label, this.value);
  final String label;
  final String value;
}
