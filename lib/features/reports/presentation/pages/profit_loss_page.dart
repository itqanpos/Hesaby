// lib/features/reports/presentation/pages/profit_loss_page.dart

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import '../../../../app/theme/app_colors.dart';

import '../../../../shared/widgets/app_empty.dart';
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
import '../widgets/report_layout.dart';
import '../widgets/report_print_action.dart';
import '../../../../shared/theme/report_palette.dart';

class ProfitLossPage extends ConsumerStatefulWidget {
  const ProfitLossPage({super.key});

  @override
  ConsumerState<ProfitLossPage> createState() => _ProfitLossPageState();
}

class _ProfitLossPageState extends ConsumerState<ProfitLossPage> {
  Future<void> _changePeriod(ReportPeriod newPeriod) async {
    ref.read(reportPagePeriodProvider.notifier).setPeriod(newPeriod);
    final ReportPeriod p = ref.read(reportPagePeriodProvider);
    await ref
        .read(profitLossProvider(p).future)
        .catchError((_) => ProfitLossSummary.empty(p));
  }

  ReportDocument? _buildDocument(
    ReportPeriod period,
    ProfitLossSummary report,
  ) {
    if (report.grossRevenue == 0 &&
        report.returnTotal == 0 &&
        report.costOfGoodsSold == 0) {
      return null;
    }

    return ReportDocument(
      title: 'الأرباح والخسائر',
      periodLabel: period.label,
      companyName: '—',
      generatedAt: DateTime.now(),
      sections: <ReportSection>[
        ReportSection(
          kpis: <ReportKpi>[
            ReportKpi(
              label: report.isProfitable ? 'صافي الربح' : 'صافي الخسارة',
              value: AppFormatters.money(report.netProfit.abs()),
              emphasized: true,
            ),
            ReportKpi(
              label: 'صافي الإيرادات',
              value: AppFormatters.money(report.netRevenue),
            ),
            ReportKpi(
              label: 'تكلفة المبيعات',
              value: AppFormatters.money(report.costOfGoodsSold),
            ),
            ReportKpi(
              // «صافي» مش «هامش الربح» بالمجمل: تحت في الجدول فيه
              // «هامش الربح الإجمالي» = الربح الإجمالي ÷ الإيرادات. الاتنين
              // صح، بس كانوا بيتقروا كتناقض على نفس الشاشة (14.29% فوق
              // و33.33% تحت — طارق، ٢٥ ديسمبر).
              label: 'هامش الربح الصافي',
              value: report.netRevenue > 0
                  ? AppFormatters.percent(report.netMargin * 100)
                  : '—',
            ),
          ],
        ),
        ReportSection(
          title: 'الإيرادات',
          lines: <ReportLine>[
            ReportLine(
              label: 'إجمالي المبيعات',
              value: AppFormatters.money(report.grossRevenue),
            ),
            if (report.returnTotal > 0)
              ReportLine(
                // المرتجع بيتحسب بتاريخه هو، مش بتاريخ الفاتورة الأصلية:
                // مرتجع على فاتورة قديمة بيظهر في الشهر اللي اتعمل فيه.
                label: 'المرتجعات (بتاريخ المرتجع)',
                value: '−${AppFormatters.money(report.returnTotal)}',
              ),
            ReportLine(
              label: 'صافي الإيرادات',
              value: AppFormatters.money(report.netRevenue),
              emphasized: true,
            ),
          ],
        ),
        ReportSection(
          title: 'التكاليف',
          lines: <ReportLine>[
            ReportLine(
              label: 'تكلفة المبيعات (COGS)',
              value: AppFormatters.money(report.costOfGoodsSold),
            ),
            ReportLine(
              label: 'المصروفات التشغيلية',
              value: AppFormatters.money(report.operatingExpenses),
            ),
            ReportLine(
              label: 'الرواتب (استحقاق)',
              value: AppFormatters.money(report.salariesExpense),
            ),
            ReportLine(
              label: 'إجمالي التكاليف',
              value: AppFormatters.money(
                report.costOfGoodsSold + report.totalExpenses,
              ),
              emphasized: true,
            ),
          ],
        ),
        ReportSection(
          title: 'النتيجة',
          lines: <ReportLine>[
            ReportLine(
              label: 'الربح الإجمالي',
              value: AppFormatters.money(report.grossProfit),
            ),
            ReportLine(
              label: 'صافي الربح',
              value: AppFormatters.money(report.netProfit),
              emphasized: true,
            ),
            ReportLine(
              label: 'هامش الربح الإجمالي',
              value: report.netRevenue > 0
                  ? AppFormatters.percent(report.grossMargin * 100)
                  : '—',
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ReportPeriod period = ref.watch(reportPagePeriodProvider);
    final AsyncValue<ProfitLossSummary> reportAsync =
        ref.watch(profitLossProvider(period));

    return ReportPageScaffold(
        layout: ReportLayout.rows,
      // الشاشة ليها مدخلين: المحاسبة (go) والتقارير (push). الرجوع بيرجع
      // لصاحب المدخل: pop لو فيه صفحة تحتها، وإلا جذر المحاسبة.
      onBack: () => context.canPop()
          ? context.pop()
          : context.go(AppRouter.accountingPath),
      title: 'الأرباح والخسائر',
      period: period,
      onPeriodChanged: _changePeriod,
      isLoading: reportAsync.isLoading,
      errorMessage:
          reportAsync.hasError ? _errorMessage(reportAsync.error!) : null,
      onRetry: () => ref.invalidate(profitLossProvider(period)),
      desktopDocument: reportAsync.maybeWhen(
        data: (ProfitLossSummary report) => _buildDocument(period, report),
        orElse: () => null,
      ),
      printAction: ReportPrintAction(
        documentBuilder: () {
          final ProfitLossSummary? report = reportAsync.valueOrNull;
          if (report == null) return null;
          return _buildDocument(period, report);
        },
      ),
      body: reportAsync.when(
        loading: () => const SizedBox.shrink(),
        error: (_, __) => const SizedBox.shrink(),
        data: (ProfitLossSummary report) => _Body(report: report),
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

class _Body extends StatelessWidget {
  const _Body({required this.report});

  final ProfitLossSummary report;

  @override
  Widget build(BuildContext context) {
    // فترة مفيهاش أي حركة: كروت أصفار مش تقرير. الحالة الفاضية بتقول
    // للمستخدم إن مفيش داتا، مش إن الربح صفر.
    if (report.grossRevenue == 0 &&
        report.returnTotal == 0 &&
        report.costOfGoodsSold == 0 &&
        report.operatingExpenses == 0 &&
        report.salariesExpense == 0) {
      return const AppEmptyView(
        icon: Icons.insights_outlined,
        message: 'لا توجد حركة في الفترة المختارة.',
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        const SizedBox(height: 12),
        _HeroCard(report: report),
        const SizedBox(height: 16),
        _BreakdownCard(
          title: 'الإيرادات',
          tone: AppColors.accent,
          rows: <_RowData>[
            _RowData(
              'إجمالي المبيعات',
              AppFormatters.moneyPlain(report.grossRevenue),
            ),
            if (report.returnTotal > 0)
              _RowData(
                'المرتجعات (بتاريخ المرتجع)',
                '−${AppFormatters.moneyPlain(report.returnTotal)}',
              ),
            _RowData(
              'صافي الإيرادات',
              AppFormatters.moneyPlain(report.netRevenue),
              emphasized: true,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _BreakdownCard(
          title: 'التكاليف',
          tone: AppColors.dangerRich,
          rows: <_RowData>[
            _RowData(
              'تكلفة المبيعات (COGS)',
              AppFormatters.moneyPlain(report.costOfGoodsSold),
            ),
            _RowData(
              'المصروفات التشغيلية',
              AppFormatters.moneyPlain(report.operatingExpenses),
            ),
            _RowData(
              'الرواتب (استحقاق)',
              AppFormatters.moneyPlain(report.salariesExpense),
            ),
            _RowData(
              'إجمالي التكاليف',
              AppFormatters.moneyPlain(
                report.costOfGoodsSold + report.totalExpenses,
              ),
              emphasized: true,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _BreakdownCard(
          title: 'النتيجة',
          tone: report.isProfitable
              ? AppColors.moneyPositive
              : AppColors.dangerRich,
          rows: <_RowData>[
            _RowData(
              'الربح الإجمالي',
              AppFormatters.moneyPlain(report.grossProfit),
            ),
            _RowData(
              'صافي الربح',
              AppFormatters.moneyPlain(report.netProfit),
              emphasized: true,
            ),
            _RowData(
              'هامش الربح الإجمالي',
              report.netRevenue > 0
                  ? AppFormatters.percent(report.grossMargin * 100)
                  : '—',
            ),
          ],
        ),
      ],
    );
  }
}


class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.report});

  final ProfitLossSummary report;

  @override
  Widget build(BuildContext context) {
    final bool positive = report.isProfitable;
    final Color tone = positive ? ReportPalette.green : ReportPalette.red;

    return _Card(
      tint: positive ? const Color(0xFFEAF4EF) : const Color(0xFFFDF3F1),
      tintBorder: positive ? const Color(0xFFCDE6DA) : const Color(0xFFF3D9D4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              positive ? 'صافي الربح' : 'صافي الخسارة',
              style: TextStyle(
                fontSize: ReportPalette.labelSize,
                fontWeight: FontWeight.w700,
                color: tone,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              AppFormatters.moneyPlain(report.netProfit.abs()),
              textDirection: ui.TextDirection.ltr,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: tone,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: _MiniStat(
                    label: 'صافي الإيرادات',
                    value: AppFormatters.moneyPlain(report.netRevenue),
                  ),
                ),
                Container(width: 0.5, height: 30, color: ReportPalette.divider),
                Expanded(
                  child: _MiniStat(
                    label: 'تكلفة المبيعات',
                    value: AppFormatters.moneyPlain(report.costOfGoodsSold),
                  ),
                ),
                Container(width: 0.5, height: 30, color: ReportPalette.divider),
                Expanded(
                  child: _MiniStat(
                    label: 'هامش الربح الصافي',
                    value: report.netRevenue > 0
                        ? AppFormatters.percent(report.netMargin * 100)
                        : '—',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: ReportPalette.labelSize,
            color: ReportPalette.gray,
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            textDirection: ui.TextDirection.ltr,
            style: const TextStyle(
              fontSize: ReportPalette.valueSize,
              fontWeight: FontWeight.w800,
              color: ReportPalette.ink,
            ),
          ),
        ),
      ],
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({
    required this.title,
    required this.tone,
    required this.rows,
  });

  final String title;
  final Color tone;
  final List<_RowData> rows;

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              children: <Widget>[
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: tone,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: ReportPalette.headerSize,
                    fontWeight: FontWeight.w800,
                    color: tone,
                  ),
                ),
              ],
            ),
          ),
          for (int i = 0; i < rows.length; i++)
            _Row(
              data: rows[i],
              showDivider: i != rows.length - 1,
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.data, required this.showDivider});

  final _RowData data;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final bool negative = data.value.startsWith('−') || data.value.startsWith('-');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  data.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.start,
                  style: TextStyle(
                    fontSize: ReportPalette.valueSize,
                    fontWeight:
                        data.emphasized ? FontWeight.w800 : FontWeight.w400,
                    color: ReportPalette.ink,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                data.value,
                textDirection: ui.TextDirection.ltr,
                style: TextStyle(
                  fontSize: ReportPalette.valueSize,
                  fontWeight:
                      data.emphasized ? FontWeight.w800 : FontWeight.w600,
                  color: negative ? ReportPalette.red : ReportPalette.ink,
                ),
              ),
            ],
          ),
          if (showDivider)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Divider(
                height: 0.5,
                thickness: 0.5,
                color: ReportPalette.divider,
              ),
            ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.tint, this.tintBorder});

  final Widget child;
  final Color? tint;
  final Color? tintBorder;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tint ?? Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(ReportPalette.radius),
        border: Border.all(
          color: tintBorder ?? ReportPalette.divider,
          width: 0.5,
        ),
      ),
      child: child,
    );
  }
}

class _RowData {
  const _RowData(this.label, this.value, {this.emphasized = false});
  final String label;
  final String value;
  final bool emphasized;
}
