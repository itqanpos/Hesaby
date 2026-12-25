// lib/features/accounting/presentation/pages/trial_balance_page.dart

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_empty.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../reports/domain/entities/report_document.dart';
import '../../../reports/domain/entities/report_period.dart';
import '../../../reports/presentation/widgets/report_page_scaffold.dart';
import '../../../reports/presentation/widgets/report_print_action.dart';
import '../../domain/entities/accounting_reports.dart';
import '../providers/accounting_providers.dart';
import '../../../../shared/theme/report_palette.dart';

/// ميزان المراجعة: رصيد افتتاحي، حركة الفترة، ورصيد ختامي لكل حساب.
class TrialBalancePage extends ConsumerStatefulWidget {
  const TrialBalancePage({super.key});

  @override
  ConsumerState<TrialBalancePage> createState() => _TrialBalancePageState();
}

class _TrialBalancePageState extends ConsumerState<TrialBalancePage> {
  ReportPeriod _period = ReportPeriod.thisMonth();

  /// نفس أرقام الشاشة، بنفس الترتيب، للجدول الكثيف على الويندوز وللطباعة.
  ReportDocument? _buildDocument(TrialBalance balance) {
    final List<TrialBalanceRow> rows = balance.visibleRows;
    if (rows.isEmpty) return null;
    String money(Money value) =>
        value.isZero ? '' : AppFormatters.money(value.toDouble());
    return ReportDocument(
      title: 'ميزان المراجعة',
      companyName: '—',
      generatedAt: DateTime.now(),
      sections: <ReportSection>[
        ReportSection(
          kpis: <ReportKpi>[
            ReportKpi(
              label: 'إجمالي ختامي مدين',
              value: AppFormatters.money(balance.totalClosingDebit.toDouble()),
              emphasized: true,
            ),
            ReportKpi(
              label: 'إجمالي ختامي دائن',
              value: AppFormatters.money(balance.totalClosingCredit.toDouble()),
              emphasized: true,
            ),
            ReportKpi(
              label: 'الحسابات',
              value: AppFormatters.integer(rows.length),
            ),
            ReportKpi(
              label: 'الحالة',
              value: balance.isBalanced ? 'متوازن' : 'غير متوازن',
            ),
          ],
        ),
        ReportSection(
          title: 'الأرصدة',
          table: ReportTable(
            headers: <String>[
              'كود',
              'الحساب',
              'افتتاحي مدين',
              'افتتاحي دائن',
              'حركة مدين',
              'حركة دائن',
              'ختامي مدين',
              'ختامي دائن',
            ],
            flex: <double>[0.6, 2.6, 1, 1, 1, 1, 1, 1],
            rows: <List<String>>[
              for (final TrialBalanceRow row in rows)
                <String>[
                  row.code,
                  row.name,
                  money(row.openingDebit),
                  money(row.openingCredit),
                  money(row.periodDebit),
                  money(row.periodCredit),
                  money(row.closingDebit),
                  money(row.closingCredit),
                ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<TrialBalance> balanceAsync =
        ref.watch(trialBalanceProvider(_period));

    return ReportPageScaffold(
      onBack: () => context.go('/accounting'),
      title: 'ميزان المراجعة',
      period: _period,
      onPeriodChanged: (ReportPeriod value) => setState(() => _period = value),
      isLoading: balanceAsync.isLoading,
      errorMessage: balanceAsync.hasError ? '${balanceAsync.error}' : null,
      onRetry: () => ref.invalidate(trialBalanceProvider(_period)),
      desktopDocument: balanceAsync.maybeWhen(
        data: (TrialBalance balance) => _buildDocument(balance),
        orElse: () => null,
      ),
      // الطباعة بتستخدم نفس المستند اللي الديسكتوب بيرسمه: مفيش نسخة تانية
      // من الأرقام تطلع على الورق. أول تقرير محاسبي بيتطبع (قرار 23/12).
      printAction: ReportPrintAction(
        documentBuilder: () {
          final TrialBalance? balance = balanceAsync.valueOrNull;
          return balance == null ? null : _buildDocument(balance);
        },
      ),
      body: _TrialBalanceView(
        balance: balanceAsync.valueOrNull ??
            TrialBalance.fromRows(const <TrialBalanceRow>[]),
      ),
    );
  }
}

class _TrialBalanceView extends StatelessWidget {
  const _TrialBalanceView({required this.balance});

  final TrialBalance balance;

  @override
  Widget build(BuildContext context) {
    final List<TrialBalanceRow> rows = balance.visibleRows;

    if (rows.isEmpty) {
      return const AppEmptyView(
        icon: Icons.account_balance_outlined,
        message: 'مفيش حركة في الفترة دي.',
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
      children: <Widget>[
        if (!balance.isBalanced)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.dangerSurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: <Widget>[
                const Icon(Icons.error_outline, size: 18, color: ReportPalette.red),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: Text(
                    '${AppFormatters.moneyPlain(balance.totalClosingDebit.toDouble())}'
                    ' ≠ ${AppFormatters.moneyPlain(balance.totalClosingCredit.toDouble())}',
                    textDirection: ui.TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: ReportPalette.valueSize,
                      fontWeight: FontWeight.w800,
                      color: ReportPalette.red,
                    ),
                  ),
                ),
              ],
            ),
          ),
        // الأرقام تحت دي **أرصدة ختامية** (افتتاحي + حركة الفترة)، والفلتر فوق
        // بيقول «هذا الشهر» — فنفس الفترة كانت بتطلع أرقام مختلفة عن قائمة الدخل
        // والمستخدم ميعرفش ليه (جولة التحقق 23/12: 5201 = 7,010 هنا و2,510 في
        // قائمة الدخل). السطر ده بسمّي اللي بيتعرض، ومش بيلمس أي رقم.
        const Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.s4),
          child: Text(
            'أرصدة ختامية كما في نهاية الفترة',
            style: TextStyle(
              fontSize: ReportPalette.labelSize,
              color: ReportPalette.gray,
            ),
          ),
        ),
        // كارت الملخص: إجمالي المدين في مواجهة إجمالي الدائن.
        _Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            // العُرف المحاسبي: **مدين على اليمين ودائن على الشمال**.
            // الترتيب هنا مقصود مع اتجاه LTR صريح: أول عنصر على الشمال،
            // فبنحط دائن الأول عشان مدين يقع على اليمين مهما كان اتجاه
            // الحاوية اللي حوالينا.
            child: Directionality(
              textDirection: ui.TextDirection.ltr,
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: _SummaryCell(
                      label: 'دائن',
                      amount: balance.totalClosingCredit.toDouble(),
                    ),
                  ),
                  Container(width: 0.5, height: 34, color: ReportPalette.divider),
                  Expanded(
                    child: _SummaryCell(
                      label: 'مدين',
                      amount: balance.totalClosingDebit.toDouble(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < rows.length; i++)
                _BalanceRow(
                  row: rows[i],
                  showDivider: i != rows.length - 1,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryCell extends StatelessWidget {
  const _SummaryCell({required this.label, required this.amount});

  final String label;
  final double amount;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(
            fontSize: ReportPalette.labelSize,
            color: ReportPalette.gray,
          ),
        ),
        const SizedBox(height: AppSpacing.s4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            AppFormatters.moneyPlain(amount),
            textDirection: ui.TextDirection.ltr,
            style: const TextStyle(
              fontSize: AppFontSize.f15,
              fontWeight: FontWeight.w800,
              color: ReportPalette.ink,
            ),
          ),
        ),
      ],
    );
  }
}

class _BalanceRow extends StatelessWidget {
  const _BalanceRow({required this.row, required this.showDivider});

  final TrialBalanceRow row;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final bool debit = !row.closingDebit.isZero;
    final double amount =
        (debit ? row.closingDebit : row.closingCredit).toDouble();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    debit ? 'مدين' : 'دائن',
                    style: const TextStyle(
                      fontSize: AppFontSize.f10_5,
                      color: ReportPalette.gray,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    AppFormatters.moneyPlain(amount),
                    textDirection: ui.TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: ReportPalette.valueSize,
                      fontWeight: FontWeight.w800,
                      color: ReportPalette.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        row.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontSize: ReportPalette.valueSize,
                          color: ReportPalette.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s6),
                    Text(
                      row.code,
                      style: const TextStyle(
                        fontSize: ReportPalette.codeSize,
                        color: ReportPalette.gray,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (showDivider)
            const Padding(
              padding: EdgeInsets.only(top: 7),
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
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(ReportPalette.radius),
        border: Border.all(color: ReportPalette.divider, width: 0.5),
      ),
      child: child,
    );
  }
}

