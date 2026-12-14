// lib/features/accounting/presentation/pages/trial_balance_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../reports/domain/entities/report_document.dart';
import '../../../reports/domain/entities/report_period.dart';
import '../../../reports/presentation/widgets/report_page_scaffold.dart';
import '../../domain/entities/accounting_reports.dart';
import '../providers/accounting_providers.dart';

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
              label: 'إجمالي مدين',
              value: AppFormatters.money(balance.totalClosingDebit.toDouble()),
              emphasized: true,
            ),
            ReportKpi(
              label: 'إجمالي دائن',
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
    final ThemeData theme = Theme.of(context);
    final List<TrialBalanceRow> rows = balance.visibleRows;

    if (rows.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('مفيش حركة في الفترة دي.', textAlign: TextAlign.center),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        if (!balance.isBalanced)
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'الميزان مش متوازن: مدين ${AppFormatters.money(balance.totalClosingDebit.toDouble())} '
              'مقابل دائن ${AppFormatters.money(balance.totalClosingCredit.toDouble())}',
              style: TextStyle(color: theme.colorScheme.onErrorContainer),
            ),
          ),
        _Row(
          code: 'كود',
          name: 'الحساب',
          debit: 'مدين',
          credit: 'دائن',
          header: true,
        ),
        for (final TrialBalanceRow row in rows)
          _Row(
            code: row.code,
            name: row.name,
            debit: row.closingDebit.isZero
                ? ''
                : AppFormatters.money(row.closingDebit.toDouble()),
            credit: row.closingCredit.isZero
                ? ''
                : AppFormatters.money(row.closingCredit.toDouble()),
          ),
        const Divider(),
        _Row(
          code: '',
          name: 'الإجمالي',
          debit: AppFormatters.money(balance.totalClosingDebit.toDouble()),
          credit: AppFormatters.money(balance.totalClosingCredit.toDouble()),
          header: true,
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.code,
    required this.name,
    required this.debit,
    required this.credit,
    this.header = false,
  });

  final String code;
  final String name;
  final String debit;
  final String credit;
  final bool header;

  @override
  Widget build(BuildContext context) {
    final TextStyle? style = header
        ? const TextStyle(fontWeight: FontWeight.bold)
        : Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: <Widget>[
          SizedBox(width: 48, child: Text(code, style: style)),
          Expanded(child: Text(name, style: style)),
          SizedBox(
            width: 84,
            child: Text(debit, textAlign: TextAlign.end, style: style),
          ),
          SizedBox(
            width: 84,
            child: Text(credit, textAlign: TextAlign.end, style: style),
          ),
        ],
      ),
    );
  }
}
