// lib/features/cash/presentation/pages/cash_reports_page.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/responsive/responsive_helper.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/desktop/desktop_bars.dart';
import '../../../../shared/widgets/desktop/desktop_table.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/app_empty.dart';
import '../../../../shared/widgets/app_error.dart';
import '../../../../shared/widgets/app_loader.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../domain/entities/cash_report_entities.dart';
import '../providers/cash_report_providers.dart';
import '../../../reports/domain/entities/report_document.dart';
import '../../../reports/presentation/widgets/report_print_action.dart';
import '../services/cash_report_document.dart';

/// Cash reports page — three views over the cash ledger:
/// * **ملخص** — opening / in / out / closing for the period.
/// * **تصنيفات** — totals grouped by category.
/// * **حسابات** — totals grouped by account.
class CashReportsPage extends ConsumerStatefulWidget {
  const CashReportsPage({super.key});

  @override
  ConsumerState<CashReportsPage> createState() => _CashReportsPageState();
}

class _CashReportsPageState extends ConsumerState<CashReportsPage> {
  _ReportView _view = _ReportView.summary;

  @override
  void initState() {
    super.initState();
    // التقرير بيقرا من بروفايدر بيعيش طول الجلسة، وأي حركة نقدية مسارها
    // بيغيب عن الـinvalidate بتسيبه على أرقام قديمة. إعادة الجلب عند الفتح
    // بتضمن إن اللي على الشاشة من نفس اللحظة.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(cashReportsProvider.notifier).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final CashReportPeriod period = ref.watch(cashReportPeriodProvider);
    final AsyncValue<CashReportBundle> async =
        ref.watch(cashReportsProvider);

    if (context.isDesktopOrWider) {
      return _DesktopCashReports(
        period: period,
        view: _view,
        async: async,
        onPeriodChanged: (CashReportPeriodType type) =>
            ref.read(cashReportPeriodProvider.notifier).setType(type),
        onViewChanged: (_ReportView v) => setState(() => _view = v),
        onRefresh: () => ref.read(cashReportsProvider.notifier).refresh(),
      );
    }

    // إجراءات الطباعة جوه قائمة ⋮ — مفيش أيقونة إجراء ظاهرة في الهيدر.
    ReportDocument? document() => async.valueOrNull == null
        ? null
        : CashReportDocument.build(async.valueOrNull!);

    return AppShell(
      pageActions: <PageAction>[
        PageAction(
          icon: Icons.receipt_long_outlined,
          label: 'طباعة على الإيصال',
          isEnabled: async.valueOrNull != null,
          onSelected: () => printReportToReceipt(context, ref, document()),
        ),
        PageAction(
          icon: Icons.ios_share,
          label: 'طباعة / مشاركة',
          isEnabled: async.valueOrNull != null,
          onSelected: () => printReportDocument(context, ref, document()),
        ),
      ],
      appBar: AppBar(
        title: const Text('تقارير الخزنة'),
      ),
      body: PullToRefresh(
        onRefresh: () async {
          await ref.read(cashReportsProvider.notifier).refresh();
        },
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // ---- Period selector ----
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 12),
            child: _PeriodSelector(
              current: period.type,
              onSelect: (CashReportPeriodType type) {
                ref
                    .read(cashReportPeriodProvider.notifier)
                    .setType(type);
              },
            ),
          ),

          // ---- View selector ----
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _ViewSelector(
              current: _view,
              onSelect: (_ReportView v) => setState(() => _view = v),
            ),
          ),

          // ---- Content ----
          Expanded(
            child: async.when(
              loading: () => const AppLoader(),
              error: (Object error, StackTrace _) => AppErrorView(
                title: 'تعذّر تحميل التقرير',
                message: 'حدث خطأ أثناء تجميع البيانات. حاول مرة أخرى.',
                retryLabel: 'إعادة المحاولة',
                onRetry: () =>
                    ref.read(cashReportsProvider.notifier).refresh(),
              ),
              data: (CashReportBundle bundle) {
                switch (_view) {
                  case _ReportView.summary:
                    return _SummaryView(bundle: bundle);
                  case _ReportView.categories:
                    return _CategoriesView(items: bundle.byCategory);
                  case _ReportView.accounts:
                    return _AccountsView(items: bundle.byAccount);
                }
              },
            ),
          ),
        ],
      ),
      ),
    );
  }
}

enum _ReportView { summary, categories, accounts }

// ============================================================================
// Period selector
// ============================================================================

class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({
    required this.current,
    required this.onSelect,
  });

  final CashReportPeriodType current;
  final ValueChanged<CashReportPeriodType> onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: <Widget>[
          for (final CashReportPeriodType t
              in CashReportPeriodType.values) ...<Widget>[
            ChoiceChip(
              label: Text(_label(t)),
              selected: current == t,
              onSelected: (_) => onSelect(t),
              showCheckmark: false,
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  static String _label(CashReportPeriodType type) => switch (type) {
        CashReportPeriodType.today => 'اليوم',
        CashReportPeriodType.thisMonth => 'هذا الشهر',
        CashReportPeriodType.thisYear => 'هذا العام',
        CashReportPeriodType.all => 'كل الفترات',
      };
}

// ============================================================================
// View selector
// ============================================================================

class _ViewSelector extends StatelessWidget {
  const _ViewSelector({
    required this.current,
    required this.onSelect,
  });

  final _ReportView current;
  final ValueChanged<_ReportView> onSelect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: SegmentedButton<_ReportView>(
        segments: const <ButtonSegment<_ReportView>>[
          ButtonSegment<_ReportView>(
            value: _ReportView.summary,
            label: Text('ملخص'),
            icon: Icon(Icons.dashboard_outlined, size: 16),
          ),
          ButtonSegment<_ReportView>(
            value: _ReportView.categories,
            label: Text('تصنيفات'),
            icon: Icon(Icons.category_outlined, size: 16),
          ),
          ButtonSegment<_ReportView>(
            value: _ReportView.accounts,
            label: Text('حسابات'),
            icon: Icon(Icons.account_balance_wallet_outlined, size: 16),
          ),
        ],
        selected: <_ReportView>{current},
        onSelectionChanged: (Set<_ReportView> s) => onSelect(s.first),
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }
}

// ============================================================================
// Summary view
// ============================================================================

class _SummaryView extends StatelessWidget {
  const _SummaryView({required this.bundle});

  final CashReportBundle bundle;

  @override
  Widget build(BuildContext context) {
    final CashFlowSummary s = bundle.summary;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      children: <Widget>[
        // ---- Flow card with breakdown ----
        _FlowCard(summary: s),
        const SizedBox(height: 12),

        // ---- KPIs ----
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: _KpiCard(
                  icon: Icons.arrow_downward,
                  label: 'إجمالي الوارد',
                  value: AppFormatters.money(s.totalIn),
                  color: const Color(0xFF0F7B6C),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _KpiCard(
                  icon: Icons.arrow_upward,
                  label: 'إجمالي الصادر',
                  value: AppFormatters.money(s.totalOut),
                  color: const Color(0xFFC62828),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: _KpiCard(
                  icon: Icons.receipt_long_outlined,
                  label: 'عدد الحركات',
                  value: AppFormatters.integer(s.transactionCount),
                  color: const Color(0xFF0288D1),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _KpiCard(
                  icon: Icons.trending_up,
                  label: 'صافي التغيير',
                  value: AppFormatters.money(s.netChange),
                  color: s.netChange >= 0
                      ? const Color(0xFF0F7B6C)
                      : const Color(0xFFC62828),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FlowCard extends StatelessWidget {
  const _FlowCard({required this.summary});

  final CashFlowSummary summary;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.primaryContainer.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: scheme.primary.withValues(alpha: 0.3),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'التدفق النقدي',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              _FlowRow(
                label: 'الرصيد الافتتاحي',
                value: AppFormatters.money(summary.openingBalance),
              ),
              _FlowRow(
                label: 'الوارد (+)',
                value: AppFormatters.money(summary.totalIn),
                color: const Color(0xFF0F7B6C),
              ),
              // Sub-rows for incoming breakdown
              _FlowRow(
                label: '  منها نقدي',
                value: AppFormatters.money(summary.cashIn),
                color: const Color(0xFF0F7B6C),
                small: true,
              ),
              _FlowRow(
                label: '  منها بطاقة',
                value: AppFormatters.money(summary.cardIn),
                color: const Color(0xFF0F7B6C),
                small: true,
              ),
              _FlowRow(
                label: 'الصادر (−)',
                value: AppFormatters.money(summary.totalOut),
                color: const Color(0xFFC62828),
              ),
              // Sub-rows for outgoing breakdown
              _FlowRow(
                label: '  منها نقدي',
                value: AppFormatters.money(summary.cashOut),
                color: const Color(0xFFC62828),
                small: true,
              ),
              _FlowRow(
                label: '  منها بطاقة',
                value: AppFormatters.money(summary.cardOut),
                color: const Color(0xFFC62828),
                small: true,
              ),
              const Divider(height: 20),
              _FlowRow(
                label: 'الرصيد الختامي',
                value: AppFormatters.money(summary.closingBalance),
                emphasized: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FlowRow extends StatelessWidget {
  const _FlowRow({
    required this.label,
    required this.value,
    this.color,
    this.emphasized = false,
    this.small = false,
  });

  final String label;
  final String value;
  final Color? color;
  final bool emphasized;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: small ? 1 : 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: emphasized
                  ? theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    )
                  : small
                      ? theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        )
                      : theme.textTheme.bodyMedium,
            ),
          ),
          Text(
            value,
            style: (emphasized
                    ? theme.textTheme.titleMedium
                    : small
                        ? theme.textTheme.bodySmall
                        : theme.textTheme.bodyLarge)
                ?.copyWith(
              color: color ?? scheme.onSurface,
              fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Categories view
// ============================================================================

class _CategoriesView extends StatelessWidget {
  const _CategoriesView({required this.items});

  final List<CashCategoryBreakdown> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const AppEmptyView(
        icon: Icons.category_outlined,
        title: 'لا توجد حركات',
        message: 'لا توجد حركات في هذه الفترة لعرض تصنيفاتها.',
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (BuildContext _, int i) => _BreakdownCard(
        title: items[i].categoryName,
        icon: Icons.category_outlined,
        totalIn: items[i].totalIn,
        totalOut: items[i].totalOut,
        count: items[i].count,
      ),
    );
  }
}

// ============================================================================
// Accounts view
// ============================================================================

class _AccountsView extends StatelessWidget {
  const _AccountsView({required this.items});

  final List<CashAccountBreakdown> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const AppEmptyView(
        icon: Icons.account_balance_wallet_outlined,
        title: 'لا توجد حركات',
        message: 'لا توجد حركات في هذه الفترة لعرض الحسابات.',
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (BuildContext _, int i) => _BreakdownCard(
        title: items[i].accountName,
        icon: Icons.account_balance_wallet_outlined,
        totalIn: items[i].totalIn,
        totalOut: items[i].totalOut,
        count: items[i].count,
      ),
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({
    required this.title,
    required this.icon,
    required this.totalIn,
    required this.totalOut,
    required this.count,
  });

  final String title;
  final IconData icon;
  final double totalIn;
  final double totalOut;
  final int count;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double net = totalIn - totalOut;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 18, color: scheme.primary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    '${AppFormatters.integer(count)} حركة',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _MiniStat(
                      label: 'وارد',
                      value: AppFormatters.money(totalIn),
                      color: const Color(0xFF0F7B6C),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MiniStat(
                      label: 'صادر',
                      value: AppFormatters.money(totalOut),
                      color: const Color(0xFFC62828),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MiniStat(
                      label: 'الصافي',
                      value: AppFormatters.money(net),
                      color: net >= 0
                          ? const Color(0xFF0F7B6C)
                          : const Color(0xFFC62828),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

// ============================================================================
// KPI card
// ============================================================================

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          children: <Widget>[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    value,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Desktop
// ============================================================================

/// تقارير الخزنة على شاشة الويندوز: الفترة ونوع التقرير في الشريط، والأرقام
/// في صف واحد، والتفصيل جدول — بدل كروت فوق بعضها.
class _DesktopCashReports extends ConsumerWidget {
  const _DesktopCashReports({
    required this.period,
    required this.view,
    required this.async,
    required this.onPeriodChanged,
    required this.onViewChanged,
    required this.onRefresh,
  });

  final CashReportPeriod period;
  final _ReportView view;
  final AsyncValue<CashReportBundle> async;
  final ValueChanged<CashReportPeriodType> onPeriodChanged;
  final ValueChanged<_ReportView> onViewChanged;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final CashReportBundle? bundle = async.valueOrNull;

    return AppShell(
      hideAppBar: true,
      constrainContentWidth: false,
      applyHorizontalPadding: false,
      body: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.f5): () => onRefresh(),
          // F7 = طباعة / مشاركة، زي باقي التقارير. F8 = طباعة على الإيصال.
          const SingleActivator(LogicalKeyboardKey.f7): () => printReportDocument(
                context,
                ref,
                bundle == null ? null : CashReportDocument.build(bundle),
              ),
          const SingleActivator(LogicalKeyboardKey.f8): () =>
              printReportToReceipt(
                context,
                ref,
                bundle == null ? null : CashReportDocument.build(bundle),
              ),
        },
        child: Focus(
          autofocus: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              DesktopPageBar(
                title: 'تقارير الخزنة',
                leading: <Widget>[
                  DesktopSegmented<CashReportPeriodType>(
                    options: const <(CashReportPeriodType, String)>[
                      (CashReportPeriodType.today, 'اليوم'),
                      (CashReportPeriodType.thisMonth, 'هذا الشهر'),
                      (CashReportPeriodType.thisYear, 'هذا العام'),
                      (CashReportPeriodType.all, 'كل الفترات'),
                    ],
                    selected: period.type,
                    onSelected: onPeriodChanged,
                  ),
                  const SizedBox(width: 8),
                  DesktopSegmented<_ReportView>(
                    options: const <(_ReportView, String)>[
                      (_ReportView.summary, 'ملخص'),
                      (_ReportView.categories, 'تصنيفات'),
                      (_ReportView.accounts, 'حسابات'),
                    ],
                    selected: view,
                    onSelected: onViewChanged,
                  ),
                ],
                // كل إجراءات التقرير جوه ⋮ على الديسكتوب كمان.
                actions: <Widget>[
                  PageActionsMenu(
                    onDark: false,
                    actions: <PageAction>[
                      PageAction(
                        icon: Icons.refresh,
                        label: 'تحديث · F5',
                        onSelected: () => onRefresh(),
                      ),
                      PageAction(
                        icon: Icons.ios_share,
                        label: 'طباعة / مشاركة · F7',
                        isEnabled: bundle != null,
                        onSelected: () => printReportDocument(
                              context,
                              ref,
                              bundle == null
                                  ? null
                                  : CashReportDocument.build(bundle),
                            ),
                      ),
                      PageAction(
                        icon: Icons.receipt_long_outlined,
                        label: 'طباعة على الإيصال · F8',
                        isEnabled: bundle != null,
                        onSelected: () => printReportToReceipt(
                              context,
                              ref,
                              bundle == null
                                  ? null
                                  : CashReportDocument.build(bundle),
                            ),
                      ),
                    ],
                  ),
                ],
              ),
              if (bundle != null)
                DesktopKpiStrip(
                  items: <DesktopKpi>[
                    DesktopKpi(
                      'الافتتاحي',
                      AppFormatters.money(bundle.summary.openingBalance),
                    ),
                    DesktopKpi(
                      'وارد',
                      AppFormatters.money(bundle.summary.totalIn),
                      tone: DesktopKpiTone.success,
                    ),
                    DesktopKpi(
                      'صادر',
                      AppFormatters.money(bundle.summary.totalOut),
                      tone: DesktopKpiTone.danger,
                    ),
                    DesktopKpi(
                      'صافي التغيير',
                      AppFormatters.money(bundle.summary.netChange),
                      tone: DesktopKpiTone.primary,
                      emphasized: true,
                    ),
                    DesktopKpi(
                      'حركات',
                      AppFormatters.integer(bundle.summary.transactionCount),
                    ),
                    DesktopKpi(
                      'نقدي داخل',
                      AppFormatters.money(bundle.summary.cashIn),
                    ),
                    DesktopKpi(
                      'بطاقة',
                      AppFormatters.money(bundle.summary.cardIn),
                    ),
                  ],
                ),
              Expanded(
                child: async.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (Object error, StackTrace _) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(Icons.error_outline,
                            size: 36, color: scheme.error),
                        const SizedBox(height: 8),
                        Text(
                          'تعذّر تحميل التقرير.',
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          onPressed: () => onRefresh(),
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text('إعادة المحاولة'),
                        ),
                      ],
                    ),
                  ),
                  data: (CashReportBundle data) => Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: ListView(
                      children: <Widget>[
                        Text(
                          _viewTitle(view),
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _desktopTable(data),
                      ],
                    ),
                  ),
                ),
              ),
              const DesktopShortcutBar(
                hints: <(String, String)>[
                  ('F5', 'تحديث'),
                  ('F7', 'طباعة'),
                  ('F8', 'إيصال'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _viewTitle(_ReportView view) => switch (view) {
        _ReportView.summary => 'ملخص الحركة',
        _ReportView.categories => 'الحركة حسب التصنيف',
        _ReportView.accounts => 'الحركة حسب الحساب',
      };

  Widget _desktopTable(CashReportBundle bundle) {
    switch (view) {
      case _ReportView.summary:
        final CashFlowSummary s = bundle.summary;
        return DesktopTable(
          columns: const <DesktopTableColumn>[
            DesktopTableColumn(label: 'البند', flex: 4),
            DesktopTableColumn(label: 'نقدي', flex: 2, align: TextAlign.end),
            DesktopTableColumn(label: 'بطاقة', flex: 2, align: TextAlign.end),
            DesktopTableColumn(
              label: 'الإجمالي',
              flex: 2,
              align: TextAlign.end,
            ),
          ],
          rows: <List<String>>[
            <String>[
              'الرصيد الافتتاحي',
              AppFormatters.money(s.openingBalance),
              '—',
              AppFormatters.money(s.openingBalance),
            ],
            <String>[
              'وارد',
              AppFormatters.money(s.cashIn),
              AppFormatters.money(s.cardIn),
              AppFormatters.money(s.totalIn),
            ],
            <String>[
              'صادر',
              AppFormatters.money(s.cashOut),
              AppFormatters.money(s.cardOut),
              AppFormatters.money(s.totalOut),
            ],
            <String>[
              'صافي التغيير',
              AppFormatters.money(s.cashIn - s.cashOut),
              AppFormatters.money(s.cardIn - s.cardOut),
              AppFormatters.money(s.netChange),
            ],
            <String>[
              'عدد الحركات',
              '—',
              '—',
              AppFormatters.integer(s.transactionCount),
            ],
          ],
          rowHeight: 30,
        );
      case _ReportView.categories:
        return DesktopTable(
          columns: const <DesktopTableColumn>[
            DesktopTableColumn(label: 'التصنيف', flex: 4),
            DesktopTableColumn(label: 'وارد', flex: 2, align: TextAlign.end),
            DesktopTableColumn(label: 'صادر', flex: 2, align: TextAlign.end),
            DesktopTableColumn(label: 'الصافي', flex: 2, align: TextAlign.end),
            DesktopTableColumn(
              label: 'حركات',
              flex: 1,
              align: TextAlign.end,
            ),
          ],
          rows: <List<String>>[
            for (final CashCategoryBreakdown item in bundle.byCategory)
              <String>[
                item.categoryName,
                AppFormatters.money(item.totalIn),
                AppFormatters.money(item.totalOut),
                AppFormatters.money(item.totalIn - item.totalOut),
                AppFormatters.integer(item.count),
              ],
          ],
          rowHeight: 30,
          emptyMessage: 'لا توجد حركات في هذه الفترة.',
        );
      case _ReportView.accounts:
        return DesktopTable(
          columns: const <DesktopTableColumn>[
            DesktopTableColumn(label: 'الحساب', flex: 4),
            DesktopTableColumn(label: 'وارد', flex: 2, align: TextAlign.end),
            DesktopTableColumn(label: 'صادر', flex: 2, align: TextAlign.end),
            DesktopTableColumn(label: 'الصافي', flex: 2, align: TextAlign.end),
            DesktopTableColumn(
              label: 'حركات',
              flex: 1,
              align: TextAlign.end,
            ),
          ],
          rows: <List<String>>[
            for (final CashAccountBreakdown item in bundle.byAccount)
              <String>[
                item.accountName,
                AppFormatters.money(item.totalIn),
                AppFormatters.money(item.totalOut),
                AppFormatters.money(item.totalIn - item.totalOut),
                AppFormatters.integer(item.count),
              ],
          ],
          rowHeight: 30,
          emptyMessage: 'لا توجد حركات في هذه الفترة.',
        );
    }
  }
}
