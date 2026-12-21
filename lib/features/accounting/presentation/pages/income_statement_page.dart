// lib/features/accounting/presentation/pages/income_statement_page.dart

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
import '../../domain/entities/accounting_reports.dart';
import '../providers/accounting_providers.dart';

/// عرض عمود المبالغ في صفوف الحسابات. الأرقام بتتصف على اليمين جواه،
/// فالفاصلة العشرية تفضل في نفس المكان في كل الصفوف.
const double _amountColumnWidth = AppSpacing.s32 * 3;

/// قائمة الدخل من **الدفاتر** (`gl_income_statement`) — مش من المستندات.
///
/// «الأرباح والخسائر» في التقارير بتقرا من المبيعات والمشتريات
/// (`report_profit_loss`)، فممكن تختلف عن الدفاتر لما فيه قيد يدوي أو تسوية
/// مخزون أو استحقاق رواتب. الشاشة دي بتعرض رقم الدفاتر نفسه، وبتفرّق
/// الإيرادات عن المصروفات حساب بحساب.
class IncomeStatementPage extends ConsumerStatefulWidget {
  const IncomeStatementPage({super.key});

  @override
  ConsumerState<IncomeStatementPage> createState() =>
      _IncomeStatementPageState();
}

class _IncomeStatementPageState extends ConsumerState<IncomeStatementPage> {
  ReportPeriod _period = ReportPeriod.thisMonth();

  List<IncomeStatementRow> _revenue(IncomeStatement s) => s.rows
      .where((IncomeStatementRow r) => r.isRevenue)
      .toList(growable: false);

  List<IncomeStatementRow> _expense(IncomeStatement s) => s.rows
      .where((IncomeStatementRow r) => !r.isRevenue)
      .toList(growable: false);

  /// نفس أرقام الشاشة للجدول الكثيف على الويندوز وللطباعة.
  ReportDocument? _buildDocument(IncomeStatement statement) {
    final List<IncomeStatementRow> revenue = _revenue(statement);
    final List<IncomeStatementRow> expense = _expense(statement);
    if (revenue.isEmpty && expense.isEmpty) return null;
    String money(Money value) =>
        value.isZero ? '' : AppFormatters.money(value.toDouble());
    return ReportDocument(
      title: 'قائمة الدخل',
      companyName: '—',
      generatedAt: DateTime.now(),
      sections: <ReportSection>[
        ReportSection(
          kpis: <ReportKpi>[
            ReportKpi(
              label: 'الإيرادات',
              value: AppFormatters.money(statement.totalRevenue.toDouble()),
              emphasized: true,
            ),
            ReportKpi(
              label: 'المصروفات',
              value: AppFormatters.money(statement.totalExpense.toDouble()),
              emphasized: true,
            ),
            ReportKpi(
              label: 'صافي الربح',
              value: AppFormatters.money(statement.profit.toDouble()),
              emphasized: true,
            ),
          ],
        ),
        ReportSection(
          title: 'الإيرادات',
          table: ReportTable(
            headers: <String>['كود', 'الحساب', 'المبلغ'],
            flex: <double>[0.7, 3.5, 1.4],
            rows: <List<String>>[
              for (final IncomeStatementRow row in revenue)
                <String>[row.code, row.name, money(row.amount)],
            ],
          ),
        ),
        ReportSection(
          title: 'المصروفات',
          table: ReportTable(
            headers: <String>['كود', 'الحساب', 'المبلغ'],
            flex: <double>[0.7, 3.5, 1.4],
            rows: <List<String>>[
              for (final IncomeStatementRow row in expense)
                <String>[row.code, row.name, money(row.amount)],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<IncomeStatement> statementAsync =
        ref.watch(incomeStatementProvider(_period));
    final IncomeStatement? statement = statementAsync.valueOrNull;

    return ReportPageScaffold(
      onBack: () => context.go('/accounting'),
      title: 'قائمة الدخل',
      period: _period,
      onPeriodChanged: (ReportPeriod value) => setState(() => _period = value),
      isLoading: statementAsync.isLoading,
      errorMessage: statementAsync.hasError ? '${statementAsync.error}' : null,
      onRetry: () => ref.invalidate(incomeStatementProvider(_period)),
      desktopDocument: statementAsync.maybeWhen(
        data: _buildDocument,
        orElse: () => null,
      ),
      emptyMessage: 'مفيش إيرادات ولا مصروفات في الفترة دي.',
      body: _IncomeStatementView(
        statement: statement ?? const IncomeStatement(rows: <IncomeStatementRow>[]),
        revenue: statement == null ? const <IncomeStatementRow>[] : _revenue(statement),
        expense: statement == null ? const <IncomeStatementRow>[] : _expense(statement),
      ),
    );
  }
}

class _IncomeStatementView extends StatelessWidget {
  const _IncomeStatementView({
    required this.statement,
    required this.revenue,
    required this.expense,
  });

  final IncomeStatement statement;
  final List<IncomeStatementRow> revenue;
  final List<IncomeStatementRow> expense;

  @override
  Widget build(BuildContext context) {
    if (revenue.isEmpty && expense.isEmpty) {
      return const _EmptyBody();
    }
    final double profit = statement.profit.toDouble();
    final bool negative = profit < 0;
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
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s12,
              vertical: AppSpacing.s12,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'صافي الربح من الدفاتر',
                  style: TextStyle(
                    fontSize: ReportPalette.labelSize,
                    color: ReportPalette.gray,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.s4),
                Text(
                  AppFormatters.money(profit),
                  // في شهر خسارة الرقم سالب، وساعتها لازم الاتجاه LTR عشان
                  // الناقص يفضل قبل الرقم مش بعده.
                  textDirection: negative ? TextDirection.ltr : null,
                  style: TextStyle(
                    fontSize: ReportPalette.headerSize,
                    fontWeight: FontWeight.w800,
                    color: negative ? ReportPalette.red : ReportPalette.teal,
                  ),
                ),
                const SizedBox(height: AppSpacing.s8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _MiniStat(
                        label: 'الإيرادات',
                        amount: statement.totalRevenue.toDouble(),
                        color: ReportPalette.teal,
                      ),
                    ),
                    Expanded(
                      child: _MiniStat(
                        label: 'المصروفات',
                        amount: statement.totalExpense.toDouble(),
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
        _SectionCard(
          title: 'الإيرادات',
          color: ReportPalette.teal,
          rows: revenue,
          total: statement.totalRevenue,
        ),
        const SizedBox(height: AppSpacing.s8),
        _SectionCard(
          title: 'المصروفات',
          color: ReportPalette.orange,
          rows: expense,
          total: statement.totalExpense,
        ),
      ],
    );
  }
}

class _EmptyBody extends StatelessWidget {
  const _EmptyBody();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(AppSpacing.s24),
        child: Text(
          'مفيش إيرادات ولا مصروفات في الفترة دي.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: ReportPalette.labelSize,
            color: ReportPalette.gray,
          ),
        ),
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
  final double amount;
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
        Text(
          AppFormatters.money(amount),
          style: TextStyle(
            fontSize: ReportPalette.valueSize,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.color,
    required this.rows,
    required this.total,
  });

  final String title;
  final Color color;
  final List<IncomeStatementRow> rows;
  final Money total;

  @override
  Widget build(BuildContext context) {
    return _Card(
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
                    color: color,
                    borderRadius: BorderRadius.circular(AppSpacing.s2),
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: ReportPalette.valueSize,
                      fontWeight: FontWeight.w800,
                      color: ReportPalette.ink,
                    ),
                  ),
                ),
                Text(
                  AppFormatters.money(total.toDouble()),
                  style: TextStyle(
                    fontSize: ReportPalette.valueSize,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.s12,
                AppSpacing.s0,
                AppSpacing.s12,
                AppSpacing.s12,
              ),
              child: Text(
                'مفيش حركة على الحسابات دي في الفترة.',
                style: TextStyle(
                  fontSize: ReportPalette.labelSize,
                  color: ReportPalette.gray,
                ),
              ),
            )
          else
            for (final IncomeStatementRow row in rows)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.s12,
                  vertical: AppSpacing.s8,
                ),
                decoration: const BoxDecoration(
                  border: Border(
                    top: BorderSide(color: ReportPalette.divider),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: AppSpacing.s8,
                      ),
                      child: Text(
                        row.code,
                        style: const TextStyle(
                          fontSize: ReportPalette.codeSize,
                          color: ReportPalette.gray,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        row.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: ReportPalette.valueSize,
                          color: ReportPalette.ink,
                        ),
                      ),
                    ),
                    // الحافة اليمنى واحدة لكل المبالغ، فالعلامة العشرية تفضل
                    // فوق بعضها. المبلغ الأطول من العرض ده بيوسّع الصندوق
                    // بدل ما يتقص، فمفيش رقم بيضيع.
                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: _amountColumnWidth,
                      ),
                      child: Text(
                        AppFormatters.moneyPlain(row.amount.toDouble()),
                        // الاتجاه LTR على الرقم نفسه بس: من غير كده السالب
                        // بيتقري «20.00-» لأن الـbidi بيحط الناقص على اليمين.
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          fontSize: ReportPalette.valueSize,
                          fontWeight: FontWeight.w700,
                          color: ReportPalette.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
