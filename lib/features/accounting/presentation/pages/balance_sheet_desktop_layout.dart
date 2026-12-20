// lib/features/accounting/presentation/pages/balance_sheet_desktop_layout.dart

import 'package:flutter/material.dart';

import '../../../../../app/theme/app_colors.dart';
import '../../../../core/money/money.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../shared/desktop/desktop_kit.dart';
import '../../domain/entities/accounting_reports.dart';

/// الميزانية على الديسكتوب: عمودين جنب بعض، الأصول في مواجهة الخصوم وحقوق
/// الملكية، مع إجماليات فوق وحالة التوازن.
///
/// نفس بيانات شاشة الموبايل، بس بدل قايمة طويلة تحت بعض: كل جانب في جدول
/// مضغوط، والإجماليات في شريط فوق عشان تقدر تقراها من غير ما تنزل لآخر الشاشة.
class BalanceSheetDesktopLayout extends StatefulWidget {
  const BalanceSheetDesktopLayout({
    super.key,
    required this.sheet,
    required this.asOfLabel,
    required this.onPickDate,
    required this.onRefresh,
  });

  final BalanceSheet sheet;
  final String asOfLabel;
  final VoidCallback onPickDate;
  final Future<void> Function() onRefresh;

  @override
  State<BalanceSheetDesktopLayout> createState() =>
      _BalanceSheetDesktopLayoutState();
}

class _BalanceSheetDesktopLayoutState extends State<BalanceSheetDesktopLayout> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<BalanceSheetRow> _rows(BalanceSection section) {
    final List<BalanceSheetRow> rows = widget.sheet.of(section);
    final String query = _query.trim();
    if (query.isEmpty) return rows;
    return rows
        .where((BalanceSheetRow row) =>
            row.code.contains(query) || row.name.contains(query))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final BalanceSheet sheet = widget.sheet;
    final double liabilitiesAndEquity =
        (sheet.totalLiabilities + sheet.totalEquity).toDouble();

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DeskPageBar(
            title: 'الميزانية',
            subtitle: 'في ${widget.asOfLabel}',
            chips: <Widget>[
              DeskChip(
                label: sheet.isBalanced
                    ? 'متوازنة'
                    : 'فرق ${AppFormatters.money(sheet.imbalance.toDouble())}',
                color: sheet.isBalanced ? const Color(0xFF0F7B6C) : scheme.error,
              ),
            ],
            actions: <Widget>[
              SizedBox(
                width: 220,
                child: DesktopSearchBox(
                  controller: _search,
                  hint: 'بحث في الحسابات…',
                  onChanged: (String value) => setState(() => _query = value),
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              TextButton.icon(
                onPressed: widget.onPickDate,
                icon: const Icon(Icons.event, size: 17),
                label: Text(widget.asOfLabel),
              ),
              IconButton(
                tooltip: 'تحديث',
                onPressed: () => widget.onRefresh(),
                icon: const Icon(Icons.refresh, size: 18),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s10),
          Row(
            children: <Widget>[
              _Total(
                label: 'إجمالي الأصول',
                value: sheet.totalAssets.toDouble(),
                color: const Color(0xFF0288D1),
              ),
              const SizedBox(width: AppSpacing.s8),
              _Total(
                label: 'إجمالي الخصوم',
                value: sheet.totalLiabilities.toDouble(),
                color: const Color(0xFFC62828),
              ),
              const SizedBox(width: AppSpacing.s8),
              _Total(
                label: 'حقوق الملكية',
                value: sheet.totalEquity.toDouble(),
                color: const Color(0xFF6A1B9A),
              ),
              const SizedBox(width: AppSpacing.s8),
              _Total(
                label: 'الخصوم + حقوق الملكية',
                value: liabilitiesAndEquity,
                color: const Color(0xFF0F7B6C),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s10),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: _Side(
                    title: balanceSectionLabel(BalanceSection.asset),
                    rows: _rows(BalanceSection.asset),
                    total: sheet.totalAssets,
                    totalLabel: 'إجمالي الأصول',
                  ),
                ),
                const SizedBox(width: AppSpacing.s10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(
                        child: _Side(
                          title: balanceSectionLabel(BalanceSection.liability),
                          rows: _rows(BalanceSection.liability),
                          total: sheet.totalLiabilities,
                          totalLabel: 'إجمالي الخصوم',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s10),
                      Expanded(
                        child: _Side(
                          title: balanceSectionLabel(BalanceSection.equity),
                          rows: _rows(BalanceSection.equity),
                          total: sheet.totalEquity,
                          totalLabel: 'إجمالي حقوق الملكية',
                        ),
                      ),
                    ],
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

class _Total extends StatelessWidget {
  const _Total({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          border: Border.all(color: color.withValues(alpha: 0.25)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            Text(
              AppFormatters.money(value),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Side extends StatelessWidget {
  const _Side({
    required this.title,
    required this.rows,
    required this.total,
    required this.totalLabel,
  });

  final String title;
  final List<BalanceSheetRow> rows;
  final Money total;
  final String totalLabel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: AlignmentDirectional.centerStart,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(8)),
            ),
            child: Text(
              title,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: Text('—', style: theme.textTheme.bodyMedium),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemCount: rows.length,
                    itemBuilder: (BuildContext context, int index) {
                      final BalanceSheetRow row = rows[index];
                      return Container(
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: scheme.outlineVariant.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            SizedBox(
                              width: 52,
                              child: Text(
                                row.code,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontFeatures: const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                row.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                            Text(
                              AppFormatters.money(row.amount.toDouble()),
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              border: Border(top: BorderSide(color: scheme.outlineVariant)),
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(8)),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    totalLabel,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                Text(
                  AppFormatters.money(total.toDouble()),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontFeatures:
                        const <FontFeature>[FontFeature.tabularFigures()],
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
