// lib/shared/widgets/statements/account_statement_page.dart
//
// Generic account statement page — customer, supplier, and any future
// party (employee, cashbox, …).
//
// **Filter row:** the entry-type chips (الكل / فواتير / مرتجعات / دفعات), the
// from/to dates and the print button live inline in `StatementFilterBar`,
// directly above the table, so the accountant changes the view without losing
// sight of the numbers.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import 'models/statement_models.dart';
import 'statement_csv_export.dart';
import 'widgets/statement_closing_balance_card.dart';
import 'widgets/statement_empty_view.dart';
import 'widgets/statement_entry_row.dart';
import 'widgets/statement_filter_bar.dart';
import 'widgets/statement_info_card.dart';
import 'widgets/statement_reconciliation_banner.dart';
import 'widgets/statement_summary_bar.dart';
import 'widgets/statement_table_header.dart';
import '../../../core/printing/pdf_handoff.dart';
import '../../../core/utils/file_names.dart';

// ============================================================================
// Configuration
// ============================================================================

@immutable
class StatementExtraAction {
  const StatementExtraAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;

  final Future<bool> Function(
    BuildContext context,
    WidgetRef ref,
    StatementView? view,
  ) onPressed;
}

@immutable
class StatementPageConfig<T> {
  const StatementPageConfig({
    required this.title,
    required this.avatarIcon,
    required this.partyKind,
    required this.watch,
    required this.adapt,
    required this.refresh,
    required this.errorMessage,
    this.print,
    this.extraAction,
    this.enableCsvExport = true,
  });

  final String title;
  final IconData avatarIcon;
  final StatementPartyKind partyKind;

  final AsyncValue<T> Function(
    WidgetRef ref,
    DateTime? from,
    DateTime? to,
  ) watch;

  final StatementView Function(T raw) adapt;

  final Future<void> Function(
    WidgetRef ref,
    DateTime? from,
    DateTime? to,
  ) refresh;

  final String Function(Object error) errorMessage;

  final Future<void> Function(
    BuildContext context,
    WidgetRef ref,
    T rawStatement,
  )? print;

  final StatementExtraAction? extraAction;
  final bool enableCsvExport;
}

// ============================================================================
// Page
// ============================================================================

class AccountStatementPage<T> extends ConsumerStatefulWidget {
  const AccountStatementPage({
    required this.config,
    super.key,
  });

  final StatementPageConfig<T> config;

  @override
  ConsumerState<AccountStatementPage<T>> createState() =>
      _AccountStatementPageState<T>();
}

class _AccountStatementPageState<T>
    extends ConsumerState<AccountStatementPage<T>> {
  StatementEntryFilter _entryFilter = StatementEntryFilter.all;
  DateTime? _from;
  DateTime? _to;
  bool _isPrinting = false;
  bool _isExporting = false;

  // ---------------------------------------------------------------------------
  // Derived period bounds
  // ---------------------------------------------------------------------------

  DateTime? get _fromDate => _from;

  DateTime? get _toDate => _to;

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<void> _refresh() async {
    try {
      await widget.config.refresh(ref, _fromDate, _toDate);
    } on Object {
      // The provider already holds the failure and the page rebuilds from it,
      // so there is nothing to report here. Rethrowing would only escape as an
      // unhandled async error, and the retry button would look broken.
    }
  }

  Future<void> _pickRange() async {
    final DateTime now = DateTime.now();
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: (_from != null && _to != null)
          ? DateTimeRange(start: _from!, end: _to!)
          : null,
      helpText: 'الفترة',
      saveText: 'تم',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _from = picked.start;
      _to = DateTime(picked.end.year, picked.end.month, picked.end.day,
          23, 59, 59);
    });
  }

  void _clearRange() {
    setState(() {
      _from = null;
      _to = null;
    });
  }

  Future<void> _print(T rawStatement) async {
    final Future<void> Function(BuildContext, WidgetRef, T)? printFn =
        widget.config.print;
    if (printFn == null) return;

    setState(() => _isPrinting = true);
    try {
      await printFn(context, ref, rawStatement);
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _exportCsv(StatementView view) async {
    final List<StatementEntryFilter> filters =
        availableEntryFilters(view.partyKind);
    final StatementEntryFilter activeFilter = filters.contains(_entryFilter)
        ? _entryFilter
        : StatementEntryFilter.all;
    final ComputedStatement computed = ComputedStatement.from(view);

    setState(() => _isExporting = true);
    try {
      final String csv = StatementCsvExporter.build(
        view: view,
        computed: computed,
        filter: activeFilter,
      );
      final Uint8List bytes = Uint8List.fromList(utf8.encode(csv));

      // Latin, digits and dashes only: the party name stays in the file.
      final String filename =
          'statement-${FileNames.part(view.partyName, fallback: 'account')}'
          '-${FileNames.date(DateTime.now())}.csv';

      await handOffPdf(bytes: bytes, filename: filename, context: context);

      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('تم تجهيز ملف CSV.')),
        );
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('تعذّر تصدير ملف CSV. حاول مرة أخرى.'),
          ),
        );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _runExtraAction(StatementView? view) async {
    final StatementExtraAction? action = widget.config.extraAction;
    if (action == null) return;

    final bool shouldRefresh = await action.onPressed(context, ref, view);
    if (shouldRefresh && mounted) {
      await _refresh();
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final StatementPageConfig<T> config = widget.config;
    final DateTime? from = _fromDate;
    final DateTime? to = _toDate;
    final AsyncValue<T> async = config.watch(ref, from, to);
    final T? raw = async.valueOrNull;
    final StatementView? view = raw == null ? null : config.adapt(raw);

    return AppShell(
      appBar: AppBar(
        title: Text(config.title),
        actions: <Widget>[
          if (config.extraAction != null)
            IconButton(
              tooltip: config.extraAction!.tooltip,
              icon: Icon(config.extraAction!.icon),
              onPressed: view == null ? null : () => _runExtraAction(view),
            ),
          if (config.enableCsvExport) _buildCsvButton(view),
          if (config.print != null)
            IconButton(
              tooltip: 'طباعة',
              icon: const Icon(Icons.print_outlined),
              onPressed: (_isPrinting || raw == null)
                  ? null
                  : () => _print(raw),
            ),
        ],
      ),
      body: async.when(
        loading: () => const AppLoader(),
        error: (Object error, StackTrace _) => AppErrorView(
          title: 'تعذّر تحميل كشف الحساب',
          message: config.errorMessage(error),
          retryLabel: 'إعادة المحاولة',
          onRetry: _refresh,
        ),
        data: (T rawData) => _buildBody(config.adapt(rawData), rawData),
      ),
    );
  }

  Widget _buildCsvButton(StatementView? view) {
    if (view == null) {
      return const IconButton(
        tooltip: 'تصدير CSV',
        icon: Icon(Icons.file_download_outlined),
        onPressed: null,
      );
    }
    return IconButton(
      tooltip: 'تصدير CSV',
      icon: const Icon(Icons.file_download_outlined),
      onPressed:
          (_isExporting || _isPrinting) ? null : () => _exportCsv(view),
    );
  }

  // ---------------------------------------------------------------------------
  // Body
  // ---------------------------------------------------------------------------

  Widget _buildBody(StatementView view, T rawStatement) {
    final ComputedStatement computed = ComputedStatement.from(view);
    final List<StatementEntryFilter> filters =
        availableEntryFilters(view.partyKind);
    final StatementEntryFilter activeFilter = filters.contains(_entryFilter)
        ? _entryFilter
        : StatementEntryFilter.all;

    final double? storedBalance = view.storedBalance;
    final bool showReconciliationBanner =
        storedBalance != null && view.hasReconciliationMismatch;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: StatementInfoCard(
            view: view,
            avatarIcon: widget.config.avatarIcon,
            computedClosingBalance: computed.closingBalance,
          ),
        ),
        StatementSummaryBar(
          openingBalance: view.openingBalance,
          totalDebit: view.totalDebit,
          totalCredit: view.totalCredit,
          closingBalance: computed.closingBalance,
        ),
        if (showReconciliationBanner)
          StatementReconciliationBanner(
            storedBalance: storedBalance,
            computedBalance: computed.closingBalance,
          ),
        StatementFilterBar(
          filters: filters,
          activeFilter: activeFilter,
          onFilterChanged: (StatementEntryFilter filter) =>
              setState(() => _entryFilter = filter),
          fromDate: _from,
          toDate: _to,
          onPickRange: _pickRange,
          onClearRange: _clearRange,
          onPrint: widget.config.print == null
              ? null
              : () => _print(rawStatement),
          isPrinting: _isPrinting,
        ),
        if (view.hasEntries) const StatementTableHeader(),
        Expanded(
          child: !view.hasEntries
              ? StatementEmptyView(
                  onRefresh: _refresh,
                  partyKind: view.partyKind,
                )
              : _buildEntriesList(
                  computed: computed,
                  filter: activeFilter,
                  view: view,
                ),
        ),
      ],
    );
  }

  Widget _buildEntriesList({
    required ComputedStatement computed,
    required StatementEntryFilter filter,
    required StatementView view,
  }) {
    final List<AugmentedEntry> display = computed.displayFiltered(filter);

    if (display.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 16),
          children: <Widget>[
            const SizedBox(height: 24),
            _FilterEmptyHint(visibleCount: display.length),
            StatementClosingBalanceCard(
              view: view,
              closingBalance: computed.closingBalance,
              entryCount: view.entryCount,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 16),
        itemCount: display.length + 1,
        itemBuilder: (BuildContext context, int index) {
          if (index == display.length) {
            return StatementClosingBalanceCard(
              view: view,
              closingBalance: computed.closingBalance,
              entryCount: display.length,
            );
          }
          return StatementEntryRow(
            aug: display[index],
            isEven: index % 2 == 0,
          );
        },
      ),
    );
  }
}

// ============================================================================
// Filter-empty hint
// ============================================================================

class _FilterEmptyHint extends StatelessWidget {
  const _FilterEmptyHint({required this.visibleCount});

  final int visibleCount;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.filter_alt_off_outlined,
                color: scheme.onSurfaceVariant,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  visibleCount == 0
                      ? 'لا توجد حركات تطابق الفلتر المحدد.'
                      : 'تم عرض $visibleCount حركة فقط.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
