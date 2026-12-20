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

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../desktop/desktop_kit.dart';
import '../../layouts/page_action.dart';
import '../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../features/suppliers/domain/supplier_balance_text.dart'
    show supplierBalanceTextOf;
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
import '../app_feedback.dart';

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
    this.extraActions = const <StatementExtraAction>[],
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

  /// الإجراءات الإضافية للشاشة (تحصيل، تعديل الرصيد، تسجيل دفعة…). كلها
  /// بتظهر في قائمة «⋮» في الهيدر بترتيبها هنا.
  final List<StatementExtraAction> extraActions;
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

      await handOffPdf(
        context: context,
        bytes: bytes,
        filename: filename,
        kind: PdfHandoffKind.statement,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('تم تجهيز ملف CSV.')),
        );
    } on Object {
      if (!mounted) return;
      showAppError(context, 'تعذّر تصدير ملف CSV. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _runExtraAction(
    StatementExtraAction action,
    StatementView? view,
  ) async {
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
    final T? rawLoaded = raw;
    final StatementView? view = raw == null ? null : config.adapt(raw);

    final bool desktop = isDeskLayout(context);

    return AppShell(
      hideAppBar: desktop,
      constrainContentWidth: !desktop,
      backgroundColor:
          desktop ? Theme.of(context).scaffoldBackgroundColor : null,
      appBar: desktop ? null : AppBar(
        title: Text(config.title),
        actions: <Widget>[
          // كل إجراءات الشاشة في قائمة «⋮» واحدة — نفس زرار الهيدر ومقاسات
          // القائمة المستخدمة في المخزون ونقطة البيع (PageActionsMenu).
          PageActionsMenu(
            onDark: false,
            actions: <PageAction>[
              for (final StatementExtraAction extra in config.extraActions)
                PageAction(
                  icon: extra.icon,
                  label: extra.tooltip,
                  isEnabled: view != null,
                  onSelected: () => _runExtraAction(extra, view),
                ),
              if (config.print != null)
                PageAction(
                  icon: Icons.print_outlined,
                  label: 'طباعة كشف الحساب',
                  isEnabled: !_isPrinting && rawLoaded != null,
                  onSelected: () {
                    if (rawLoaded != null) _print(rawLoaded);
                  },
                ),
              if (config.enableCsvExport)
                PageAction(
                  icon: Icons.file_download_outlined,
                  label: 'تنزيل CSV',
                  isEnabled:
                      view != null && !_isExporting && !_isPrinting,
                  onSelected: () {
                    if (view != null) _exportCsv(view);
                  },
                ),
            ],
          ),
          const SizedBox(width: AppSpacing.s8),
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

  // ---------------------------------------------------------------------------
  // Body
  // ---------------------------------------------------------------------------

  Widget _buildBody(StatementView view, T rawStatement) {
    // الديسكتوب: جدول كشف حساب كثيف بنفس أدوات الموبايل.
    if (isDeskLayout(context)) {
      return _buildDesktopBody(view: view, rawStatement: rawStatement);
    }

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
          partyKind: widget.config.partyKind,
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

  // ---------------------------------------------------------------------------
  // Desktop (Windows)
  // ---------------------------------------------------------------------------

  Widget _buildDesktopBody({
    required StatementView view,
    required T rawStatement,
  }) {
    final ComputedStatement computed = ComputedStatement.from(view);
    final List<StatementEntryFilter> filters = availableEntryFilters(view.partyKind);
    final StatementEntryFilter activeFilter =
        filters.contains(_entryFilter) ? _entryFilter : StatementEntryFilter.all;
    final List<AugmentedEntry> display = computed.displayFiltered(activeFilter);
    final double? storedBalance = view.storedBalance;
    final bool mismatch = storedBalance != null && view.hasReconciliationMismatch;

    final String periodLabel = (_from == null && _to == null)
        ? 'كل الفترات'
        : '${_from == null ? 'البداية' : AppFormatters.date(_from!)}'
            ' - ${_to == null ? 'النهاردة' : AppFormatters.date(_to!)}';

    final Color closingColor = computed.closingBalance > 0.005
        ? DeskColors.warning
        : computed.closingBalance < -0.005
            ? DeskColors.success
            : Theme.of(context).colorScheme.onSurface;

    // كشف المورد بلغة الرصيد الموحّدة («علينا» / «لينا عنده» / «مسدَّد»).
    // الرقم السالب عند المورد معناه العكس تمامًا عند العميل، فخانة «الرصيد»
    // اللي بتطلع «−580.00» أحمر بتتقري كأن المورد مدين لنا بمبلغ سالب.
    // العميل بيفضل زي ما هو بالحرف.
    final bool isSupplier = view.partyKind == StatementPartyKind.supplier;
    String balanceText(double value, String Function(double) format) =>
        isSupplier ? supplierBalanceTextOf(value, format) : format(value);

    // العملة بعد الكلمة زي باقي الشاشات: «لينا عنده 580.00 ج.م»، مش
    // «لينا عنده ج.م 580.00».
    String balanceWithCurrency(double value) => isSupplier
        ? '${supplierBalanceTextOf(value, DeskFormat.amount)}'
            '${AppFormatters.amountSuffix}'
        : DeskFormat.money(value);

    return DeskShortcuts(
      onSearch: () {},
      onFilter: () {
        final int index = filters.indexOf(activeFilter);
        setState(() => _entryFilter = filters[(index + 1) % filters.length]);
      },
      onRefresh: _refresh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Desk.pagePadding,
          Desk.gap,
          Desk.pagePadding,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DeskPageBar(
              title: widget.config.title,
              subtitle: view.partyKind == StatementPartyKind.customer
                  ? 'عميل'
                  : 'مورد',
              chips: <Widget>[
                DeskTopChip(
                  icon: widget.config.avatarIcon,
                  label: view.partyName,
                  value: view.partyCode ?? '—',
                ),
              ],
              actions: <Widget>[
                // نفس إجراءات الموبايل بنفس الترتيب: إجراءات الكشف الأول
                // (تحصيل · تعديل رصيد) وبعدها الطباعة والتصدير. الأول
                // بياخد شكل الزرار الأساسي لأنه الإجراء اليومي.
                for (final StatementExtraAction extra
                    in widget.config.extraActions)
                  DeskActionButton(
                    label: extra.tooltip,
                    icon: extra.icon,
                    primary: extra == widget.config.extraActions.first,
                    onPressed: () => _runExtraAction(extra, view),
                  ),
                if (widget.config.print != null)
                  DeskActionButton(
                    label: 'طباعة',
                    icon: Icons.print_outlined,
                    onPressed: () => _print(rawStatement),
                  ),
                if (widget.config.enableCsvExport)
                  DeskIconAction(
                    icon: Icons.file_download_outlined,
                    tooltip: 'تصدير CSV',
                    onPressed: () => _exportCsv(view),
                  ),
              ],
            ),
            const SizedBox(height: Desk.gap),
            DeskFilterBar(
              children: <Widget>[
                DeskSegmented<StatementEntryFilter>(
                  value: activeFilter,
                  onSelected: (StatementEntryFilter value) =>
                      setState(() => _entryFilter = value),
                  options: <(StatementEntryFilter, String)>[
                    for (final StatementEntryFilter filter in filters)
                      (filter, filter.arabicLabel),
                  ],
                ),
                DeskChip(
                  label: periodLabel,
                  icon: Icons.date_range_outlined,
                  selected: _from != null || _to != null,
                  onTap: _pickRange,
                ),
                if (_from != null || _to != null)
                  DeskChip(
                    label: 'مسح الفترة',
                    icon: Icons.close,
                    onTap: _clearRange,
                  ),
                const Spacer(),
                // الذيل مرن: على 1366 كان بيطفح 167 بكسل، فبقى يقصّ بنقط
                // بدل ما يخرج بره الشريط.
                if (mismatch)
                  Flexible(
                    child: DeskBadge(
                      label: 'الرصيد المخزّن ${DeskFormat.amount(storedBalance)} '
                          'مختلف عن الكشف',
                      foreground: DeskColors.warning,
                      background: DeskColors.warningBg,
                    ),
                  ),
                Flexible(
                  child: Text(
                    '${DeskFormat.count(display.length)} من '
                    '${DeskFormat.count(view.entryCount)} حركة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: deskText(
                      size: Desk.smallFontSize,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                DeskIconAction(
                  icon: Icons.refresh,
                  tooltip: 'تحديث (F5)',
                  onPressed: _refresh,
                ),
              ],
            ),
            const SizedBox(height: Desk.gap),
            DesktopKpiStrip(
              items: <DeskKpi>[
                DeskKpi('رصيد افتتاحي', DeskFormat.amount(view.openingBalance)),
                // عند المورد «مدين/دائن» مقلوبة عن العميل: المشتريات اللي
                // إحنا علينا بيها دائن في محاسبته، والمدفوعات مدين. عشان ما
                // تتقراش بالعكس، كشف المورد بيقول الناحية على طول.
                DeskKpi(
                  isSupplier ? 'علينا' : 'مدين (عليه)',
                  DeskFormat.amount(view.totalDebit),
                  color: DeskColors.warning,
                ),
                DeskKpi(
                  isSupplier ? 'لينا' : 'دائن (له)',
                  DeskFormat.amount(view.totalCredit),
                  color: DeskColors.success,
                ),
                DeskKpi(
                  'الرصيد الحالي',
                  balanceText(computed.closingBalance, DeskFormat.amount),
                  color: closingColor,
                ),
                DeskKpi('عدد الحركات', DeskFormat.count(view.entryCount)),
              ],
            ),
            const SizedBox(height: Desk.gap),
            Expanded(
              child: Container(
                decoration: deskPanelDecoration(context),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: DeskColors.headerBg,
                        border: Border(
                          bottom: BorderSide(
                            color: Theme.of(context)
                                .colorScheme
                                .outlineVariant
                                .withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          Text(
                            'الحركات',
                            style: deskText(
                              size: Desk.titleFontSize,
                              weight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.s8),
                          Text(
                            periodLabel,
                            style: deskText(
                              size: Desk.smallFontSize,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // صف رؤوس الأعمدة: الأرقام كانت بتطلع لوحدها من غير
                    // لافتة (مدين/دائن/الرصيد) فمش باين مين مين. نفس شكل
                    // رؤوس جداول الديسكتوب: 11.5، w600، onSurfaceVariant.
                    if (display.isNotEmpty)
                    Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(
                        horizontal: Desk.cellPadding,
                      ),
                      decoration: const BoxDecoration(
                        color: DeskColors.headerBg,
                      ),
                      child: Row(
                        children: <Widget>[
                          for (final (String label, int flex, TextAlign align)
                              in <(String, int, TextAlign)>[
                            ('التاريخ', 10, TextAlign.start),
                            ('البيان', 30, TextAlign.start),
                            ('المرجع', 14, TextAlign.start),
                            ('مدين', 11, TextAlign.end),
                            ('دائن', 11, TextAlign.end),
                            ('الرصيد', 12, TextAlign.end),
                          ])
                            Expanded(
                              flex: flex,
                              child: Text(
                                label,
                                textAlign: align,
                                overflow: TextOverflow.ellipsis,
                                style: deskText(
                                  size: Desk.smallFontSize,
                                  weight: FontWeight.w600,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: display.isEmpty
                          ? DeskErrorState(
                              icon: Icons.receipt_long_outlined,
                              title: view.hasEntries
                                  ? 'لا توجد حركات من النوع المختار'
                                  : 'لا توجد حركات',
                              message: view.hasEntries
                                  ? 'جرّب «الكل» أو غيّر الفترة.'
                                  : 'لسه مفيش حركات مسجّلة على الحساب ده.',
                            )
                          : ListView.builder(
                              padding: EdgeInsets.zero,
                              itemExtent: Desk.rowHeight,
                              itemCount: display.length,
                              itemBuilder: (BuildContext context, int index) {
                                final AugmentedEntry aug = display[index];
                                final StatementEntryView entry = aug.entry;
                                final ColorScheme scheme =
                                    Theme.of(context).colorScheme;
                                return DesktopTableRow(
                                  cells: <Widget>[
                                    DeskCell(
                                      Text(
                                        AppFormatters.date(entry.date),
                                        style: deskText(
                                          size: Desk.fontSize,
                                          tabular: true,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                      flex: 10,
                                    ),
                                    DeskCell(
                                      Text(
                                        entry.hasDescription
                                            ? entry.description!
                                            : entry.kind.arabicLabel,
                                        overflow: TextOverflow.ellipsis,
                                        style: deskText(size: Desk.fontSize),
                                      ),
                                      flex: 30,
                                    ),
                                    DeskCell(
                                      Text(
                                        entry.hasReference ? entry.reference! : '—',
                                        style: deskText(
                                          size: Desk.fontSize,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                      flex: 14,
                                    ),
                                    DeskCell(
                                      Text(
                                        entry.isDebit
                                            ? DeskFormat.amount(entry.debit)
                                            : '—',
                                        style: deskText(
                                          size: Desk.fontSize,
                                          tabular: true,
                                          color: entry.isDebit
                                              ? DeskColors.warning
                                              : scheme.onSurfaceVariant,
                                        ),
                                      ),
                                      flex: 11,
                                      align: TextAlign.end,
                                    ),
                                    DeskCell(
                                      Text(
                                        entry.isCredit
                                            ? DeskFormat.amount(entry.credit)
                                            : '—',
                                        style: deskText(
                                          size: Desk.fontSize,
                                          tabular: true,
                                          color: entry.isCredit
                                              ? DeskColors.success
                                              : scheme.onSurfaceVariant,
                                        ),
                                      ),
                                      flex: 11,
                                      align: TextAlign.end,
                                    ),
                                    DeskCell(
                                      Text(
                                        balanceText(
                                          aug.currentBalance,
                                          DeskFormat.amount,
                                        ),
                                        style: deskText(
                                          size: Desk.fontSize,
                                          weight: FontWeight.w700,
                                          tabular: true,
                                          color: aug.currentBalance > 0.005
                                              ? DeskColors.warning
                                              : aug.currentBalance < -0.005
                                                  ? DeskColors.success
                                                  : scheme.onSurface,
                                        ),
                                      ),
                                      flex: 12,
                                      align: TextAlign.end,
                                    ),
                                  ],
                                );
                              },
                            ),
                    ),
                    Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(
                        horizontal: Desk.cellPadding,
                      ),
                      decoration: BoxDecoration(
                        color: DeskColors.headerBg,
                        border: Border(
                          top: BorderSide(
                            color: Theme.of(context)
                                .colorScheme
                                .outlineVariant
                                .withValues(alpha: 0.8),
                          ),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          Text(
                            'الرصيد الختامي',
                            style: deskText(
                              size: Desk.smallFontSize,
                              weight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            balanceWithCurrency(computed.closingBalance),
                            style: deskText(
                              size: 13,
                              weight: FontWeight.w800,
                              tabular: true,
                              color: closingColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Desk.gap),
            DeskKeyBar(
              hints: <(String, String)>[
                ('F3', 'نوع الحركة'),
                ('F5', 'تحديث'),
              ],
            ),
          ],
        ),
      ),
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
            const SizedBox(height: AppSpacing.s24),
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
            partyKind: widget.config.partyKind,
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
              const SizedBox(width: AppSpacing.s10),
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
