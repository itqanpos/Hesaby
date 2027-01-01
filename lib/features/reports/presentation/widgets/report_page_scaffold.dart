// lib/features/reports/presentation/widgets/report_page_scaffold.dart

import 'package:flutter/material.dart';

import '../../../../shared/navigation/app_back.dart';
import '../../../../app/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/layouts/page_action.dart';
import '../../../../shared/widgets/pull_to_refresh.dart';
import '../../domain/entities/report_document.dart';
import '../../domain/entities/report_period.dart';
import 'desktop_report_view.dart';
import 'report_layout.dart';
import 'report_print_action.dart';
import 'report_period_selector.dart';

/// Shared scaffold for every report page.
///
/// Provides:
/// * a title bar,
/// * the current period as a tappable pill (opens the period selector),
/// * a consistent loading / error / body layout,
/// * on a desktop window, the same report drawn as a dense table with a
///   filter bar, a KPI strip and keyboard shortcuts ([desktopDocument]).
class ReportPageScaffold extends ConsumerWidget {
  const ReportPageScaffold({
    super.key,
    required this.title,
    required this.period,
    required this.onPeriodChanged,
    required this.body,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
    this.printAction,
    this.trailing,
    this.extraActions = const <PageAction>[],
    this.desktopDocument,
    this.desktopFilters = const <Widget>[],
    this.desktopActions = const <Widget>[],
    this.onDesktopTableRowTap,
    this.desktopHints = const <(String, String)>[],
    this.emptyMessage = 'لا توجد بيانات في هذه الفترة.',
    this.onBack,
    this.showPeriod = true,
    this.layout = ReportLayout.tables,
    this.banner,
  });

  /// سطر فوق التقرير في الشكلين (موبايل وديسكتوب) — «بيانات آخر تحديث» لما
  /// الأرقام جاية من الجهاز.
  final Widget? banner;

  final String title;
  final ReportPeriod period;
  final ValueChanged<ReportPeriod> onPeriodChanged;

  /// The report body, shown when [isLoading] is false and [errorMessage] is
  /// null.
  final Widget body;

  final bool isLoading;

  /// When non-null, an error view replaces the body.
  final String? errorMessage;
  final VoidCallback? onRetry;

  /// إجراءات الطباعة. بتتحوّل لبنود جوه قائمة ⋮ — مفيش زرار إجراء ظاهر في
  /// هيدر صفحة تقرير.
  final ReportPrintAction? printAction;

  /// عناصر تفضل ظاهرة في الهيدر لأنها فلاتر مش إجراءات (اختيار مدة، فلتر
  /// مستودع…). أي إجراء حقيقي مكانه في [extraActions] أو [printAction].
  final Widget? trailing;

  /// إجراءات إضافية للصفحة — بتتعرض جوه قائمة ⋮ مع إجراءات الطباعة.
  final List<PageAction> extraActions;

  /// The printable document the report already builds. On desktop it is the
  /// table: same numbers, same order as the paper. `null` means the report has
  /// nothing to show for the period.
  final ReportDocument? desktopDocument;

  /// Extra controls for the desktop filter bar (a 30/60/90 day choice, a
  /// warehouse selector…).
  final List<Widget> desktopFilters;

  /// Page actions shown in the desktop report bar, separate from mobile.
  final List<Widget> desktopActions;

  /// Opens a row using its original section and table index.
  final void Function(int sectionIndex, int rowIndex)? onDesktopTableRowTap;

  /// Extra keyboard hints for the desktop bottom bar.
  final List<(String, String)> desktopHints;

  final String emptyMessage;

  /// رجوع للجذر. الصفحة الفرعية بقت تُفتح بـ`go` (مش push)، فـ`canPop`
  /// بتبقى false ومفيش سهم رجوع تلقائي — لازم يتحط بإيد.
  final VoidCallback? onBack;

  /// State reports (stock, balances) have no period to choose.
  final bool showPeriod;

  /// شكل جسم التقرير على الديسكتوب — جدول للمحاسبة، صفوف للتقارير.
  final ReportLayout layout;

  Future<void> _openPeriodSelector(BuildContext context) async {
    final ReportPeriod? result = await showReportPeriodSelector(
      context: context,
      current: period,
    );
    if (result == null) {
      return;
    }
    onPeriodChanged(result);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (context.isDesktopOrWider) {
      return _buildDesktop(context);
    }

    final ReportPrintAction? print = printAction;

    return AppShell(
      pageActions: <PageAction>[
        ...extraActions,
        if (print != null)
          ...reportPrintActions(
            context: context,
            ref: ref,
            documentBuilder: print.documentBuilder,
          ),
      ],
      // الهيدر: رجوع + إشعارات + ⋮ بس. اختيار الفترة بقى فلتر فوق القايمة،
      // زي زرار الفلتر جنب البحث في باقي الصفحات.
      appBar: AppBar(
        title: Text(title),
        // رجوع آمن: pop لو فيه ستاك، وإلا مركز التقارير.
        leading: BackButton(
          onPressed: () => appBack(context, parent: AppRouter.reportsPath),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: <Widget>[
                if (showPeriod)
                  ReportPeriodButton(
                    period: period,
                    onPressed: () => _openPeriodSelector(context),
                  ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
          if (banner != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.s16,
                AppSpacing.s0,
                AppSpacing.s16,
                AppSpacing.s4,
              ),
              child: banner,
            ),
          Expanded(child: _buildBody(context)),
        ],
      ),
    );
  }

  /// The desktop window has no Material app bar: the report bar carries the
  /// title, the period and the actions, and the table keeps the height.
  Widget _buildDesktop(BuildContext context) {
    return AppShell(
      hideAppBar: true,
      constrainContentWidth: false,
      applyHorizontalPadding: false,
      body: DesktopReportView(
        title: title,
        period: period,
        onPeriodChanged: onPeriodChanged,
        document: desktopDocument,
        isLoading: isLoading,
        errorMessage: errorMessage,
        onRefresh: onRetry,
        extraFilters: desktopFilters,
        extraActions: desktopActions,
        onTableRowTap: onDesktopTableRowTap,
        // على الديسكتوب مفيش AppBar، فالسهم في شريط الصفحة.
        onBack: () => appBack(context, parent: AppRouter.reportsPath),
        emptyMessage: emptyMessage,
        hints: desktopHints,
        showPeriod: showPeriod,
        layout: layout,
        banner: banner,
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (errorMessage != null) {
      return _ReportErrorView(
        message: errorMessage!,
        onRetry: onRetry,
      );
    }

    final VoidCallback? retry = onRetry;
    if (retry == null) {
      return body;
    }
    return PullToRefresh(
      onRefresh: () async {
        retry();
        // The callback only invalidates the provider; keep the indicator up
        // until the rebuilt report lands.
        await Future<void>.delayed(const Duration(milliseconds: 400));
      },
      child: body,
    );
  }
}

class _ReportErrorView extends StatelessWidget {
  const _ReportErrorView({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.error_outline, color: scheme.error, size: 48),
            const SizedBox(height: 12),
            Text(
              message,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...<Widget>[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
