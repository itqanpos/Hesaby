// lib/features/reports/presentation/widgets/desktop_report_view.dart

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/desktop/desktop_bars.dart';
import '../../../../shared/widgets/desktop/desktop_table.dart';
import '../../../../shared/widgets/report_row_list.dart';
import '../../domain/entities/report_document.dart';
import '../../domain/entities/report_period.dart';
import '../../../../shared/layouts/page_action.dart';
import 'report_layout.dart';
import 'report_print_action.dart';

/// The Windows/desktop face of a report.
///
/// One bar carries the title, the period, the page's own filters, the search
/// box and the actions; under it a single row of numbers; under that the
/// document's sections as dense tables. Everything a report prints is already
/// described by its [ReportDocument] — the same numbers, in the same order —
/// so the desktop view renders that document instead of inventing a second
/// layout that could disagree with the printed page.
class DesktopReportView extends ConsumerStatefulWidget {
  const DesktopReportView({
    super.key,
    required this.title,
    this.onBack,
    required this.period,
    required this.onPeriodChanged,
    required this.document,
    this.onRefresh,
    this.extraFilters = const <Widget>[],
    this.extraActions = const <Widget>[],
    this.onTableRowTap,
    this.emptyMessage = 'لا توجد بيانات في هذه الفترة.',
    this.hints = const <(String, String)>[],
    this.isLoading = false,
    this.errorMessage,
    this.showPeriod = true,
    this.layout = ReportLayout.tables,
    this.banner,
  });

  /// سطر فوق الجدول — «بيانات آخر تحديث» لما الأرقام جاية من الجهاز.
  final Widget? banner;

  final String title;

  /// زرار الرجوع على الديسكتوب: الشاشة هنا مالهاش AppBar، فالسهم بيلزمه
  /// مكان في شريط الصفحة — نفس اللي في تفاصيل المندوب.
  final VoidCallback? onBack;
  final ReportPeriod period;
  final ValueChanged<ReportPeriod> onPeriodChanged;

  /// `null` when the report has nothing to show for the period.
  final ReportDocument? document;

  final VoidCallback? onRefresh;

  /// Page-specific controls (a 30/60/90 day choice, a warehouse selector…)
  /// shown in the same bar as the period.
  final List<Widget> extraFilters;
  final List<Widget> extraActions;

  /// Indexes refer to the original document, not the sorted/filtered display.
  final void Function(int sectionIndex, int rowIndex)? onTableRowTap;

  final String emptyMessage;

  /// Extra keyboard hints for the bottom bar, on top of the built-in ones.
  final List<(String, String)> hints;

  final bool isLoading;

  /// When non-null the body is replaced by the failure and a retry.
  final String? errorMessage;

  /// Reports that read the current state (stock, balances) have no window to
  /// pick, so the bar shows no period at all.
  final bool showPeriod;

  /// شكل الجسم: جدول (المحاسبة) أو صفوف (التقارير).
  final ReportLayout layout;

  @override
  ConsumerState<DesktopReportView> createState() => _DesktopReportViewState();
}

class _DesktopReportViewState extends ConsumerState<DesktopReportView> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';

  /// ترتيب الصفوف في وضع الصفوف. رأس الجدول اللي كان بيترتب منه اتشال مع
  /// شكل الصفوف، فالترتيب اتنقل لزر في شريط الصفحة.
  String _sort = 'document';

  String get _sortLabel {
    switch (_sort) {
      case 'amount':
        return 'الأعلى قيمة';
      case 'name':
        return 'الاسم';
      default:
        return 'ترتيب التقرير';
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _setQuery(String value) {
    setState(() => _query = value);
  }

  void _focusSearch() {
    _searchFocus.requestFocus();
    _search.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _search.text.length,
    );
  }

  Future<void> _pickRange() async {
    final DateTime now = DateTime.now();
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
      initialDateRange: widget.period.customRange,
      helpText: 'اختر الفترة',
      saveText: 'تطبيق',
    );
    if (picked == null || !mounted) return;
    widget.onPeriodChanged(
      widget.period.copyWith(
        type: ReportPeriodType.custom,
        customRange: picked,
      ),
    );
  }

  static const List<(ReportPeriodType, String)> _presets =
      <(ReportPeriodType, String)>[
    (ReportPeriodType.today, 'اليوم'),
    (ReportPeriodType.thisWeek, 'الأسبوع'),
    (ReportPeriodType.thisMonth, 'الشهر'),
    (ReportPeriodType.last30Days, '30 يوم'),
    (ReportPeriodType.thisYear, 'العام'),
    (ReportPeriodType.all, 'الكل'),
  ];

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final ReportDocument? doc = widget.document;

    final List<DesktopKpi> kpis = <DesktopKpi>[];
    if (doc != null) {
      for (final ReportSection section in doc.sections) {
        for (final ReportKpi kpi in section.kpis ?? const <ReportKpi>[]) {
          kpis.add(
            DesktopKpi(
              kpi.label,
              kpi.value,
              emphasized: kpi.emphasized,
              tone: kpi.emphasized
                  ? DesktopKpiTone.primary
                  : DesktopKpiTone.neutral,
            ),
          );
        }
      }
    }

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.f2): _focusSearch,
        const SingleActivator(LogicalKeyboardKey.f3): _focusSearch,
        if (widget.onRefresh != null)
          const SingleActivator(LogicalKeyboardKey.f5): widget.onRefresh!,
        // F7 كان مكتوب كتلميح على زرار «طباعة» من غير أي ربط فعلي على
        // صفحات التقارير (كان مربوط في تقارير الخزنة بس). بقى مربوط هنا
        // بمعناه المكتوب: طباعة / مشاركة. F8 = طباعة على الإيصال.
        const SingleActivator(LogicalKeyboardKey.f7): () {
          if (doc != null) {
            printReportDocument(context, ref, doc);
          }
        },
        const SingleActivator(LogicalKeyboardKey.f8): () {
          if (doc != null) {
            printReportToReceipt(context, ref, doc);
          }
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          _search.clear();
          _setQuery('');
        },
      },
      child: Focus(
        autofocus: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DesktopPageBar(
              title: widget.title,
              leading: <Widget>[
                if (widget.onBack != null) ...<Widget>[
                  IconButton(
                    onPressed: widget.onBack,
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    tooltip: 'رجوع',
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: AppSpacing.s6),
                ],
                if (widget.showPeriod) ...<Widget>[
                  DesktopSegmented<ReportPeriodType>(
                    options: _presets,
                    selected: widget.period.type,
                    onSelected: (ReportPeriodType type) => widget
                        .onPeriodChanged(ReportPeriod(type: type)),
                  ),
                  const SizedBox(width: 6),
                  DesktopTag(
                    label: widget.period.label,
                    icon: Icons.event_outlined,
                    onTap: _pickRange,
                  ),
                ],
                for (final Widget filter in widget.extraFilters) ...<Widget>[
                  const SizedBox(width: 6),
                  filter,
                ],
              ],
              search: DesktopSearchField(
                controller: _search,
                focusNode: _searchFocus,
                hint: 'بحث في الجدول…',
                onChanged: _setQuery,
              ),
              // كل إجراءات التقرير جوه ⋮ — على الديسكتوب كمان. الاختصارات
              // مكتوبة جوه بند القائمة نفسه، ومربوطة فوق في CallbackShortcuts.
              actions: <Widget>[
                if (widget.layout == ReportLayout.rows) ...<Widget>[
                  PopupMenuButton<String>(
                    tooltip: 'ترتيب',
                    initialValue: _sort,
                    onSelected: (String value) =>
                        setState(() => _sort = value),
                    itemBuilder: (BuildContext context) =>
                        const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'document',
                        child: Text('ترتيب التقرير'),
                      ),
                      PopupMenuItem<String>(
                        value: 'amount',
                        child: Text('الأعلى قيمة'),
                      ),
                      PopupMenuItem<String>(
                        value: 'name',
                        child: Text('الاسم'),
                      ),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(Icons.swap_vert, size: 15),
                          const SizedBox(width: 4),
                          Text(
                            _sortLabel,
                            style: theme.textTheme.labelMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                for (final Widget action in widget.extraActions) ...<Widget>[
                  action,
                  const SizedBox(width: 6),
                ],
                PageActionsMenu(
                  onDark: false,
                  actions: <PageAction>[
                    if (widget.onRefresh != null)
                      PageAction(
                        icon: Icons.refresh,
                        label: 'تحديث · F5',
                        onSelected: widget.onRefresh!,
                      ),
                    PageAction(
                      icon: Icons.ios_share,
                      label: 'طباعة / مشاركة · F7',
                      isEnabled: doc != null,
                      onSelected: () => printReportDocument(context, ref, doc),
                    ),
                    PageAction(
                      icon: Icons.receipt_long_outlined,
                      label: 'طباعة على الإيصال · F8',
                      isEnabled: doc != null,
                      onSelected: () => printReportToReceipt(context, ref, doc),
                    ),
                  ],
                ),
              ],
            ),
            if (widget.banner != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.s16,
                  AppSpacing.s8,
                  AppSpacing.s16,
                  0,
                ),
                child: widget.banner,
              ),
            if (kpis.isNotEmpty) DesktopKpiStrip(items: kpis),
            Expanded(
              child: widget.errorMessage != null
                  ? _ReportFailure(
                      message: widget.errorMessage!,
                      onRetry: widget.onRefresh,
                    )
                  : widget.isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : doc == null
                          ? _EmptyReport(
                              message: widget.emptyMessage,
                              onRefresh: widget.onRefresh,
                            )
                          : _DocumentBody(
                              document: doc,
                              query: _query,
                              layout: widget.layout,
                              sort: _sort,
                              onTableRowTap: widget.onTableRowTap,
                            ),
            ),
            DesktopShortcutBar(
              hints: <(String, String)>[
                ('F2', 'بحث'),
                if (widget.onRefresh != null) ('F5', 'تحديث'),
                ('F7', 'طباعة'),
                ('F8', 'إيصال'),
                ('Esc', 'مسح البحث'),
                ...widget.hints,
              ],
              trailing: Text(
                'من الكيبورد — الماوس اختياري',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DocumentBody extends StatelessWidget {
  const _DocumentBody({
    required this.document,
    required this.query,
    required this.layout,
    this.sort = 'document',
    this.onTableRowTap,
  });

  final ReportDocument document;
  final String query;
  final ReportLayout layout;
  final String sort;
  final void Function(int sectionIndex, int rowIndex)? onTableRowTap;

  /// عمود الفلوس: آخر عمود اسمه بيقول إنه مبلغ. لو مفيش، آخر عمود.
  static int _moneyColumn(List<String> headers) {
    const List<String> moneyHints = <String>[
      'قيمة',
      'الرصيد',
      'المستحق',
      'إيراد',
      'الإيراد',
      'الربح',
      'الصافي',
      'النقص',
      'المدفوع',
      'إجمالي',
    ];
    for (int i = headers.length - 1; i > 0; i--) {
      for (final String hint in moneyHints) {
        if (headers[i].contains(hint)) return i;
      }
    }
    return headers.isEmpty ? 0 : headers.length - 1;
  }

  List<List<String>> _rows(List<List<String>> rows, List<String> headers) {
    final String q = query.trim().toLowerCase();
    final List<List<String>> filtered = q.isEmpty
        ? List<List<String>>.of(rows)
        : rows
            .where((List<String> row) =>
                row.any((String cell) => cell.toLowerCase().contains(q)))
            .toList();

    if (sort == 'name') {
      filtered.sort((List<String> a, List<String> b) =>
          a.isEmpty || b.isEmpty ? 0 : a.first.compareTo(b.first));
    } else if (sort == 'amount') {
      final int money = _moneyColumn(headers);
      filtered.sort((List<String> a, List<String> b) => _number(
            money < b.length ? b[money] : '',
          ).compareTo(_number(money < a.length ? a[money] : '')));
    }
    return filtered;
  }

  static double _number(String text) {
    final String digits = text.replaceAll(RegExp(r'[^0-9.\-]'), '');
    return double.tryParse(digits) ?? 0;
  }

  Widget _rowList(
    List<String> headers,
    List<List<String>> rows,
    int sectionIndex, {
    bool tappable = false,
    bool showHeaders = false,
  }) {
    return ReportRowList(
      headers: headers,
      rows: _rows(rows, headers),
      primaryColumn: _moneyColumn(headers),
      inlineMeta: true,
      showHeaders: showHeaders,
      onRowTap: !tappable || onTableRowTap == null
          ? null
          : (int index) => onTableRowTap!(sectionIndex, index),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final List<Widget> children = <Widget>[];

    for (int i = 0; i < document.sections.length; i++) {
      final int sectionIndex = i;
      final ReportSection section = document.sections[sectionIndex];
      // The KPIs are already in the strip above the table.
      final ReportTable? table = section.table;
      final List<ReportLine> lines = section.lines ?? const <ReportLine>[];
      if (table == null && lines.isEmpty) continue;

      if (section.title != null && section.title!.trim().isNotEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 6),
            child: Row(
              children: <Widget>[
                Container(
                  width: 3,
                  height: 13,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  section.title!,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${table?.rows.length ?? lines.length} صف',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      }

      if (table != null && layout == ReportLayout.rows) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: _rowList(
              table.headers,
              table.rows,
              sectionIndex,
              tappable: true,
              // رؤوس الأعمدة كانت بتضيع هنا: الجدول بيقول `showHeaders: true`
              // ووضع الصفوف على الديسكتوب ماكانش بينقلها، فالرؤوس كانت تظهر
              // في الـgolden (اللي بيرسم الودجت مباشرة) وتغيب في الشاشة.
              showHeaders: table.showHeaders,
            ),
          ),
        );
      } else if (table != null) {
        final List<double> flex = table.flex ??
            List<double>.filled(table.headers.length, 1);
        children.add(
          DesktopTable(
            columns: <DesktopTableColumn>[
              for (int i = 0; i < table.headers.length; i++)
                DesktopTableColumn(
                  label: table.headers[i],
                  flex: flex[i].round().clamp(1, 12),
                  align: i == 0 ? TextAlign.start : TextAlign.end,
                ),
            ],
            rows: table.rows,
            // عمود المبالغ أخضر — نفس جدول الموبايل.
            moneyColumn: _moneyColumn(table.headers),
            searchQuery: query,
            onRowTap: onTableRowTap == null
                ? null
                : (int index) => onTableRowTap!(sectionIndex, index),
          ),
        );
      } else if (layout == ReportLayout.rows) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: _rowList(
              const <String>['البند', 'القيمة'],
              <List<String>>[
                for (final ReportLine line in lines)
                  <String>[line.label, line.value],
              ],
              sectionIndex,
            ),
          ),
        );
      } else {
        children.add(
          DesktopTable(
            columns: const <DesktopTableColumn>[
              DesktopTableColumn(label: 'البند', flex: 3),
              DesktopTableColumn(label: 'القيمة', flex: 2, align: TextAlign.end),
            ],
            rows: <List<String>>[
              for (final ReportLine line in lines)
                <String>[line.label, line.value],
            ],
            searchQuery: query,
          ),
        );
      }
    }

    // وضع الصفوف: القائمة نفسها بتتحصر في عرض مريح للقراءة وبتتوسّط، عشان
    // الاسم والرقم يفضلوا قريبين من بعض على شاشة عريضة. الجدول (دفتر اليومية)
    // بيفضل بعرض الشاشة زي ما هو.
    final Widget body = layout == ReportLayout.rows
        ? Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
      children: <Widget>[body],
    );
  }
}

class _EmptyReport extends StatelessWidget {
  const _EmptyReport({required this.message, this.onRefresh});

  final String message;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.table_chart_outlined,
            size: 40,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(message, style: theme.textTheme.bodyMedium),
          if (onRefresh != null) ...<Widget>[
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('تحديث'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReportFailure extends StatelessWidget {
  const _ReportFailure({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.error_outline, size: 40, color: scheme.error),
          const SizedBox(height: 10),
          Text(message, style: theme.textTheme.bodyMedium),
          if (onRetry != null) ...<Widget>[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ],
      ),
    );
  }
}
