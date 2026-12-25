// lib/features/accounting/presentation/pages/vat_report_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/theme/report_palette.dart';
import '../../../reports/domain/entities/report_document.dart';
import '../../../reports/domain/entities/report_period.dart';
import '../../../reports/presentation/widgets/report_page_scaffold.dart';
import '../../../reports/presentation/widgets/report_print_action.dart';
import '../../domain/entities/accounting_reports.dart';
import '../providers/accounting_providers.dart';

/// عرض عمود المبالغ في صفوف المطابقة — الأرقام بتتصف على اليمين جواه،
/// فالفاصلة العشرية تفضل في نفس المكان.
const double _amountColumnWidth = AppSpacing.s32 * 3;

/// تقرير ضريبة القيمة المضافة — **قراءة بس**.
///
/// المخرجات من حساب 2101، والمدخلات من 1401، والاتنين بيتقارنوا بضريبة
/// الفواتير المؤكدة في نفس الفترة. أي فرق معناه مستند مش مرحّل أو مرحّل غلط.
class VatReportPage extends ConsumerStatefulWidget {
  const VatReportPage({super.key});

  @override
  ConsumerState<VatReportPage> createState() => _VatReportPageState();
}

class _VatReportPageState extends ConsumerState<VatReportPage> {
  ReportPeriod _period = ReportPeriod.thisMonth();

  /// نفس أرقام الشاشة للجدول الكثيف على الويندوز وللطباعة.
  ReportDocument? _buildDocument(VatReport report) {
    if (report.isEmpty) return null;
    String money(Money value) =>
        value.isZero ? '' : AppFormatters.money(value.toDouble());
    return ReportDocument(
      title: 'ضريبة القيمة المضافة',
      companyName: '—',
      generatedAt: DateTime.now(),
      sections: <ReportSection>[
        ReportSection(
          kpis: <ReportKpi>[
            ReportKpi(
              label: 'ضريبة المخرجات',
              value: AppFormatters.money(report.outputGl.toDouble()),
              emphasized: true,
            ),
            ReportKpi(
              label: 'ضريبة المدخلات',
              value: AppFormatters.money(report.inputGl.toDouble()),
              emphasized: true,
            ),
            ReportKpi(
              label: 'الصافي المستحق',
              value: AppFormatters.money(report.netDue.toDouble()),
              emphasized: true,
            ),
          ],
        ),
        ReportSection(
          title: 'مطابقة الفواتير بالدفاتر',
          table: ReportTable(
            headers: <String>['البند', 'الفواتير', 'الدفاتر', 'الفرق'],
            flex: <double>[2.2, 1.3, 1.3, 1.2],
            rows: <List<String>>[
              <String>[
                'ضريبة المبيعات',
                money(report.outputDocs),
                money(report.outputGl),
                money(report.outputGap),
              ],
              <String>[
                'ضريبة المشتريات',
                money(report.inputDocs),
                money(report.inputGl),
                money(report.inputGap),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<VatReport> reportAsync = ref.watch(vatReportProvider(_period));
    final VatReport? report = reportAsync.valueOrNull;

    return ReportPageScaffold(
      onBack: () => context.go('/accounting'),
      title: 'ضريبة القيمة المضافة',
      period: _period,
      onPeriodChanged: (ReportPeriod value) => setState(() => _period = value),
      isLoading: reportAsync.isLoading,
      errorMessage: reportAsync.hasError ? '${reportAsync.error}' : null,
      onRetry: () => ref.invalidate(vatReportProvider(_period)),
      desktopDocument: reportAsync.maybeWhen(
        data: _buildDocument,
        orElse: () => null,
      ),
      // تقرير الضريبة كان بيتعرض على الشاشة بس. الطباعة بتستخدم نفس المستند
      // اللي الديسكتوب بيرسمه، فمفيش رقم تاني بيطلع على الورق.
      printAction: ReportPrintAction(
        documentBuilder: () {
          final VatReport? current = reportAsync.valueOrNull;
          return current == null ? null : _buildDocument(current);
        },
      ),
      emptyMessage: 'مفيش ضريبة على الفواتير في الفترة دي.',
      body: _VatView(report: report ?? VatReport.empty),
    );
  }
}

class _VatView extends StatelessWidget {
  const _VatView({required this.report});

  final VatReport report;

  @override
  Widget build(BuildContext context) {
    if (report.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.s24),
          child: Text(
            'مفيش ضريبة على الفواتير في الفترة دي.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: ReportPalette.labelSize,
              color: ReportPalette.gray,
            ),
          ),
        ),
      );
    }

    final bool payable = !report.netDue.isZero;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s12,
        AppSpacing.s2,
        AppSpacing.s12,
        AppSpacing.s16,
      ),
      children: <Widget>[
        _Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.s12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'الصافي المستحق للضريبة',
                  style: TextStyle(
                    fontSize: ReportPalette.labelSize,
                    color: ReportPalette.gray,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.s4),
                Text(
                  AppFormatters.money(report.netDue.toDouble()),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: ReportPalette.headerSize,
                    fontWeight: FontWeight.w800,
                    color: payable ? ReportPalette.red : ReportPalette.teal,
                  ),
                ),
                const SizedBox(height: AppSpacing.s8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _MiniStat(
                        label: 'ضريبة المخرجات',
                        amount: report.outputGl,
                        color: ReportPalette.teal,
                      ),
                    ),
                    Expanded(
                      child: _MiniStat(
                        label: 'ضريبة المدخلات',
                        amount: report.inputGl,
                        color: ReportPalette.orange,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.s12,
                  AppSpacing.s10,
                  AppSpacing.s12,
                  AppSpacing.s8,
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: AppSpacing.s4,
                      height: AppSpacing.s16,
                      decoration: BoxDecoration(
                        color: ReportPalette.gray,
                        borderRadius: BorderRadius.circular(AppSpacing.s2),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    const Expanded(
                      child: Text(
                        'مطابقة الفواتير بالدفاتر',
                        style: TextStyle(
                          fontSize: ReportPalette.valueSize,
                          fontWeight: FontWeight.w800,
                          color: ReportPalette.ink,
                        ),
                      ),
                    ),
                    Text(
                      '${report.salesCount} بيع · ${report.purchaseCount} شراء',
                      style: const TextStyle(
                        fontSize: ReportPalette.codeSize,
                        color: ReportPalette.gray,
                      ),
                    ),
                  ],
                ),
              ),
              _MatchRow(
                label: 'ضريبة المبيعات',
                docs: report.outputDocs,
                ledger: report.outputGl,
                gap: report.outputGap,
              ),
              _MatchRow(
                label: 'ضريبة المشتريات',
                docs: report.inputDocs,
                ledger: report.inputGl,
                gap: report.inputGap,
                showDivider: false,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MatchRow extends StatelessWidget {
  const _MatchRow({
    required this.label,
    required this.docs,
    required this.ledger,
    required this.gap,
    this.showDivider = true,
  });

  final String label;
  final Money docs;
  final Money ledger;
  final Money gap;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final bool matched = gap.isZero;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s8,
      ),
      decoration: BoxDecoration(
        border: showDivider
            ? const Border(top: BorderSide(color: ReportPalette.divider))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: ReportPalette.valueSize,
                    fontWeight: FontWeight.w700,
                    color: ReportPalette.ink,
                  ),
                ),
              ),
              if (!matched)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Text(
                      'فرق ',
                      style: TextStyle(
                        fontSize: ReportPalette.codeSize,
                        fontWeight: FontWeight.w700,
                        color: ReportPalette.red,
                      ),
                    ),
                    Text(
                      AppFormatters.moneyPlain(gap.toDouble()),
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontSize: ReportPalette.codeSize,
                        fontWeight: FontWeight.w700,
                        color: ReportPalette.red,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s4),
          Row(
            children: <Widget>[
              Expanded(
                child: _MiniStat(
                  label: 'الفواتير',
                  amount: docs,
                  color: ReportPalette.gray,
                ),
              ),
              Expanded(
                child: _MiniStat(
                  label: 'الدفاتر',
                  amount: ledger,
                  color: matched ? ReportPalette.teal : ReportPalette.red,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ReportPalette.surface,
      borderRadius: BorderRadius.circular(ReportPalette.radius),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ReportPalette.radius),
          border: Border.all(color: ReportPalette.divider),
        ),
        child: child,
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.amount,
    required this.color,
  });

  final String label;
  final Money amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(
            fontSize: ReportPalette.codeSize,
            color: ReportPalette.gray,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.s2),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: _amountColumnWidth),
          child: Text(
            AppFormatters.moneyPlain(amount.toDouble()),
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: ReportPalette.valueSize,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
