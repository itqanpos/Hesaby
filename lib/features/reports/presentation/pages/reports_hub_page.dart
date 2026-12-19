// lib/features/reports/presentation/pages/reports_hub_page.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../core/responsive/responsive_helper.dart';
import '../../../../shared/layouts/app_shell.dart';
import '../../../../shared/widgets/desktop/desktop_bars.dart';
import '../../../../shared/widgets/desktop/desktop_table.dart';

/// One report as it appears in the hub.
@immutable
class _ReportEntry {
  const _ReportEntry({
    required this.section,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    this.routeName,
  });

  final String section;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;

  /// `null` means the report is not built yet and the row says «قريبًا».
  final String? routeName;
}

/// Every report the app has, grouped by what it is about.
///
/// One list feeds both layouts: the tiles on a phone and the table on a
/// desktop window. Keeping the list in one place is what stops the two from
/// drifting apart.
const List<_ReportEntry> _entries = <_ReportEntry>[
  _ReportEntry(
    section: 'المبيعات',
    icon: Icons.receipt_long_outlined,
    color: Color(0xFF0F7B6C),
    title: 'ملخص المبيعات',
    subtitle: 'إجماليات، مدفوع، متبقٍ، مرتجعات',
    routeName: AppRouter.reportSalesSummaryName,
  ),
  _ReportEntry(
    section: 'المبيعات',
    icon: Icons.badge_outlined,
    color: Color(0xFF6A1B9A),
    title: 'أداء الكاشير',
    subtitle: 'مبيعات ومحصَّل لكل كاشير',
    routeName: AppRouter.reportCashierName,
  ),
  _ReportEntry(
    section: 'المبيعات',
    icon: Icons.local_fire_department_outlined,
    color: Color(0xFFE65100),
    title: 'المنتجات الأكثر مبيعًا',
    subtitle: 'Top 20 حسب الكمية والقيمة',
    routeName: AppRouter.reportTopProductsName,
  ),
  _ReportEntry(
    section: 'العملاء والموردون',
    icon: Icons.star_outline,
    color: Color(0xFF0288D1),
    title: 'العملاء الأكثر شراءً',
    subtitle: 'Top 20 حسب القيمة',
    routeName: AppRouter.reportTopCustomersName,
  ),
  _ReportEntry(
    section: 'المخزون',
    icon: Icons.warehouse_outlined,
    color: Color(0xFF6A1B9A),
    title: 'تقييم المخزون',
    subtitle: 'قيمة المخزون الحالي لكل منتج',
    routeName: AppRouter.reportStockValuationName,
  ),
  _ReportEntry(
    section: 'المخزون',
    icon: Icons.warning_amber_outlined,
    color: Color(0xFFC62828),
    title: 'المخزون المنخفض',
    subtitle: 'منتجات تحت حد الطلب',
    routeName: AppRouter.reportLowStockName,
  ),
  _ReportEntry(
    section: 'المخزون',
    icon: Icons.hourglass_empty,
    color: Color(0xFF5D4037),
    title: 'المنتجات الراكدة',
    subtitle: 'لم تُبَع خلال 30 / 60 / 90 يومًا',
    routeName: AppRouter.reportDeadStockName,
  ),
  _ReportEntry(
    section: 'الأرباح',
    icon: Icons.trending_up_outlined,
    color: Color(0xFF2E7D32),
    title: 'الأرباح والخسائر',
    subtitle: 'إيرادات − تكلفة المبيعات − مرتجعات',
    routeName: AppRouter.reportProfitLossName,
  ),
  _ReportEntry(
    section: 'الأرباح',
    icon: Icons.savings_outlined,
    color: Color(0xFF0F7B6C),
    title: 'الربح من كل منتج',
    subtitle: 'إيراد − تكلفة لكل منتج مع الهامش',
    routeName: AppRouter.reportProfitByProductName,
  ),
  _ReportEntry(
    section: 'العملاء والموردون',
    icon: Icons.account_balance_wallet_outlined,
    color: Color(0xFFEF6C00),
    title: 'المدينون',
    subtitle: 'أرصدة العملاء المستحقة',
    routeName: AppRouter.reportReceivablesName,
  ),
  _ReportEntry(
    section: 'العملاء والموردون',
    icon: Icons.local_shipping_outlined,
    color: Color(0xFF00838F),
    title: 'الموردون',
    subtitle: 'مشتريات حسب المورد',
    routeName: AppRouter.reportPayablesName,
  ),
  _ReportEntry(
    section: 'الخزنة',
    icon: Icons.payments_outlined,
    color: Color(0xFFEF6C00),
    title: 'تقارير الخزنة',
    subtitle: 'حركات الخزنة والأرصدة والملخص',
    routeName: AppRouter.cashReportsName,
  ),
];

/// Reports hub — a single entry point that groups every report by theme.
class ReportsHubPage extends StatelessWidget {
  const ReportsHubPage({super.key});

  @override
  Widget build(BuildContext context) {
    if (context.isDesktopOrWider) {
      return const _DesktopReportsHub();
    }
    return AppShell(
      appBar: AppBar(title: const Text('التقارير')),
      body: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        children: <Widget>[
          for (final String section in _sections)
            _Section(
              title: section,
              tiles: <Widget>[
                for (final _ReportEntry entry
                    in _entries.where((_ReportEntry e) => e.section == section))
                  _ReportTile(entry: entry),
              ],
            ),
        ],
      ),
    );
  }
}

/// ترتيب المجموعات زي ما محمد طلبه: المبيعات، الأرباح، المخزون، العملاء
/// والموردون، الخزنة. الترتيب هنا مش من ترتيب القايمة، عشان لو تقرير اتحرك
/// بين مجموعتين الترتيب ما يتلخبطش.
const List<String> _sectionOrder = <String>[
  'المبيعات',
  'الأرباح',
  'المخزون',
  'العملاء والموردون',
  'الخزنة',
];

List<String> get _sections => _sectionOrder
    .where((String s) => _entries.any((_ReportEntry e) => e.section == s))
    .toList(growable: false);

// ============================================================================
// Desktop
// ============================================================================

class _DesktopReportsHub extends StatefulWidget {
  const _DesktopReportsHub();

  @override
  State<_DesktopReportsHub> createState() => _DesktopReportsHubState();
}

class _DesktopReportsHubState extends State<_DesktopReportsHub> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(_ReportEntry entry) {
    final String? route = entry.routeName;
    if (route == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('هذا التقرير قريبًا.')));
      return;
    }
    // كل تقرير بقى راوت حقيقي: المسار بيتغيّر، والتحديث بيفضل على نفس
    // التقرير، والقايمة (☰) بتفضل موجودة.
    context.goNamed(route);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<_ReportEntry> visible = _query.trim().isEmpty
        ? _entries
        : _entries
            .where((_ReportEntry e) =>
                '${e.title} ${e.subtitle} ${e.section}'
                    .toLowerCase()
                    .contains(_query.trim().toLowerCase()))
            .toList();

    return AppShell(
      hideAppBar: true,
      constrainContentWidth: false,
      applyHorizontalPadding: false,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DesktopPageBar(
            title: 'التقارير',
            subtitle: '${_entries.length} تقرير',
            search: DesktopSearchField(
              controller: _search,
              hint: 'بحث عن تقرير…',
              onChanged: (String value) => setState(() => _query = value),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
              children: <Widget>[
                for (final String section in _sections)
                  if (visible.any((_ReportEntry e) => e.section == section))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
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
                                  section,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          DesktopTable(
                            columns: const <DesktopTableColumn>[
                              DesktopTableColumn(label: 'التقرير', flex: 3),
                              DesktopTableColumn(label: 'الوصف', flex: 5),
                              DesktopTableColumn(
                                label: '',
                                flex: 1,
                                sortable: false,
                              ),
                            ],
                            rows: <List<String>>[
                              for (final _ReportEntry entry in visible
                                  .where((_ReportEntry e) =>
                                      e.section == section))
                                <String>[
                                  entry.title,
                                  entry.subtitle,
                                  entry.routeName == null ? 'قريبًا' : 'فتح',
                                ],
                            ],
                            rowHeight: 30,
                            onRowTap: (int index) {
                              final List<_ReportEntry> rows = visible
                                  .where((_ReportEntry e) =>
                                      e.section == section)
                                  .toList();
                              if (index < rows.length) _open(rows[index]);
                            },
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          const DesktopShortcutBar(
            hints: <(String, String)>[('F2', 'بحث')],
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Mobile
// ============================================================================

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.tiles});

  final String title;
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Row(
            children: <Widget>[
              Container(
                width: 4,
                height: 18,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        for (int i = 0; i < tiles.length; i++) ...<Widget>[
          tiles[i],
          if (i < tiles.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({required this.entry});

  final _ReportEntry entry;

  void _handleTap(BuildContext context) {
    final String? route = entry.routeName;
    if (route == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('هذا التقرير قريبًا.')),
        );
      return;
    }
    // الكارت كان بيعمل pushNamed: المحتوى بيفتح صح بس المسار بيفضل
    // `#/reports` والقايمة (☰) مش بتظهر. كل تقرير راوت حقيقي.
    context.goNamed(route);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isEnabled = entry.routeName != null;

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _handleTap(context),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: entry.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(entry.icon, color: entry.color, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        entry.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        entry.subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 2,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (!isEnabled)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      child: Text(
                        'قريبًا',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  )
                else
                  Icon(
                    Icons.chevron_left,
                    color: scheme.onSurfaceVariant,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
