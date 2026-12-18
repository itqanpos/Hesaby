// lib/features/accounting/presentation/pages/balance_sheet_page.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../domain/entities/accounting_reports.dart';
import '../providers/accounting_providers.dart';
import 'balance_sheet_desktop_layout.dart';
import '../../../../shared/widgets/report_table_view.dart';

/// الميزانية في تاريخ: الأصول في مواجهة الخصوم وحقوق الملكية.
class BalanceSheetPage extends ConsumerStatefulWidget {
  const BalanceSheetPage({super.key});

  @override
  ConsumerState<BalanceSheetPage> createState() => _BalanceSheetPageState();
}

class _BalanceSheetPageState extends ConsumerState<BalanceSheetPage> {
  late DateTime _asOf = DateTime.now();

  Future<void> _pickDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _asOf,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) {
      setState(() => _asOf = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<BalanceSheet> sheetAsync =
        ref.watch(balanceSheetProvider(_asOf));

    // الويندوز: الأصول والخصوم في عمودين، والإجماليات فوق.
    if (isDeskLayout(context)) {
      return AppShell(
        hideAppBar: true,
        constrainContentWidth: false,
        applyHorizontalPadding: false,
        body: sheetAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (Object error, StackTrace _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('$error', textAlign: TextAlign.center),
            ),
          ),
          data: (BalanceSheet sheet) => BalanceSheetDesktopLayout(
            sheet: sheet,
            asOfLabel: DateFormat('yyyy-MM-dd').format(_asOf),
            onPickDate: _pickDate,
            onRefresh: () async => ref.invalidate(balanceSheetProvider(_asOf)),
          ),
        ),
      );
    }

    return AppShell(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.go('/accounting')),
        title: const Text('الميزانية'),
      ),
      // اختيار التاريخ بقى فلتر فوق المحتوى، مش زرار في الهيدر.
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event, size: 18),
                label: Text('كما في ${DateFormat('yyyy-MM-dd').format(_asOf)}'),
              ),
            ),
          ),
          Expanded(child: _sheetBody(sheetAsync)),
        ],
      ),
    );
  }

  Widget _sheetBody(AsyncValue<BalanceSheet> sheetAsync) {
    return sheetAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('$error', textAlign: TextAlign.center),
          ),
        ),
      data: (BalanceSheet sheet) => _SheetView(sheet: sheet),
    );
  }
}

class _SheetView extends StatelessWidget {
  const _SheetView({required this.sheet});

  final BalanceSheet sheet;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        if (!sheet.isBalanced)
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'الأصول لا تساوي الخصوم وحقوق الملكية بفرق '
              '${AppFormatters.money(sheet.imbalance.toDouble())}',
              style: TextStyle(color: theme.colorScheme.onErrorContainer),
            ),
          ),
        _Section(
          title: balanceSectionLabel(BalanceSection.asset),
          rows: sheet.of(BalanceSection.asset),
          total: sheet.totalAssets,
        ),
        _Section(
          title: balanceSectionLabel(BalanceSection.liability),
          rows: sheet.of(BalanceSection.liability),
          total: sheet.totalLiabilities,
        ),
        _Section(
          title: balanceSectionLabel(BalanceSection.equity),
          rows: sheet.of(BalanceSection.equity),
          total: sheet.totalEquity,
        ),
        _TotalRow(
          label: 'الخصوم + حقوق الملكية',
          amount: sheet.totalLiabilities + sheet.totalEquity,
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.rows,
    required this.total,
  });

  final String title;
  final List<BalanceSheetRow> rows;
  final Money total;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            title,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: rows.isEmpty
              ? const Text('—')
              : ReportTableView(
                  headers: const <String>['كود', 'الحساب', 'المبلغ'],
                  flex: const <double>[0.8, 3.2, 1.6],
                  priorities: const <int>[1, 3, 9],
                  rows: <List<String>>[
                    for (final BalanceSheetRow row in rows)
                      <String>[
                        row.code,
                        row.name,
                        AppFormatters.money(row.amount.toDouble()),
                      ],
                    <String>[
                      '',
                      'إجمالي $title',
                      AppFormatters.money(total.toDouble()),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({required this.label, required this.amount});

  final String label;
  final Money amount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          Text(
            AppFormatters.money(amount.toDouble()),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
