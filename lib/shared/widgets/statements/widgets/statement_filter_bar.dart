// lib/shared/widgets/statements/widgets/statement_filter_bar.dart
//
// Inline filter row that sits between the summary bar and the table:
//
//   [ الكل | فواتير | مرتجعات | دفعات ]   [ من 01/12/2026 ] [ إلى 07/12/2026 ]   [ طباعة ]
//
// Replaces the old app-bar filter sheet: the accountant changes the type or
// the period without losing sight of the statement, and the print button is
// where the numbers are.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../../app/theme/app_colors.dart';
import '../models/statement_models.dart';

/// Short chip label — the sheet used long labels (`فواتير بيع`), the inline
/// row needs them to fit next to the dates.
extension StatementEntryFilterShortLabel on StatementEntryFilter {
  String get shortLabel {
    switch (this) {
      case StatementEntryFilter.all:
        return 'الكل';
      case StatementEntryFilter.sale:
        return 'فواتير';
      case StatementEntryFilter.saleReversal:
        return 'مرتجعات';
      case StatementEntryFilter.purchase:
        return 'مشتريات';
      case StatementEntryFilter.payment:
        return 'دفعات';
      case StatementEntryFilter.adjustment:
        return 'تسويات';
    }
  }
}

class StatementFilterBar extends StatelessWidget {
  const StatementFilterBar({
    required this.filters,
    required this.activeFilter,
    required this.onFilterChanged,
    required this.fromDate,
    required this.toDate,
    required this.onPickRange,
    required this.onClearRange,
    this.onPrint,
    this.isPrinting = false,
    super.key,
  });

  final List<StatementEntryFilter> filters;
  final StatementEntryFilter activeFilter;
  final ValueChanged<StatementEntryFilter> onFilterChanged;

  final DateTime? fromDate;
  final DateTime? toDate;
  final VoidCallback onPickRange;
  final VoidCallback onClearRange;

  final VoidCallback? onPrint;
  final bool isPrinting;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    final Widget segmented = _Segmented(
      filters: filters,
      active: activeFilter,
      onChanged: onFilterChanged,
    );

    final List<Widget> range = <Widget>[
      _DateField(
        label: 'من',
        value: fromDate == null
            ? '—'
            : DateFormat('dd/MM/yyyy', 'en_US').format(fromDate!),
        onTap: onPickRange,
      ),
      const SizedBox(width: AppSpacing.s6),
      _DateField(
        label: 'إلى',
        value: toDate == null
            ? '—'
            : DateFormat('dd/MM/yyyy', 'en_US').format(toDate!),
        onTap: onPickRange,
      ),
      if (fromDate != null || toDate != null)
        IconButton(
          tooltip: 'مسح الفترة',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.close, size: 16),
          onPressed: onClearRange,
        ),
    ];

    final Widget? printButton = onPrint == null
        ? null
        : FilledButton.icon(
            onPressed: isPrinting ? null : onPrint,
            icon: isPrinting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.print_outlined, size: 18),
            label: const Text('طباعة'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF016B5D),
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
          );

    return Container(
      margin: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          // Narrow (phone) width: the chips keep their own line so the dates
          // and the print button never fall off the edge of the screen.
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: segmented,
                ),
                const SizedBox(height: AppSpacing.s8),
                Row(
                  children: <Widget>[
                    ...range,
                    const Spacer(),
                    if (printButton != null) printButton,
                  ],
                ),
              ],
            );
          }
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                segmented,
                const SizedBox(width: AppSpacing.s10),
                ...range,
                if (printButton != null) ...<Widget>[
                  const SizedBox(width: AppSpacing.s10),
                  printButton,
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({
    required this.filters,
    required this.active,
    required this.onChanged,
  });

  final List<StatementEntryFilter> filters;
  final StatementEntryFilter active;
  final ValueChanged<StatementEntryFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    const Color teal = Color(0xFF016B5D);

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final StatementEntryFilter filter in filters)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: GestureDetector(
                onTap: () => onChanged(filter),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: filter == active ? scheme.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    filter.shortLabel,
                    style: TextStyle(
                      fontSize: AppFontSize.f12,
                      fontWeight:
                          filter == active ? FontWeight.w700 : FontWeight.w500,
                      color: filter == active
                          ? teal
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontSize: AppFontSize.f11,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: AppSpacing.s6),
            Text(
              value,
              style: const TextStyle(
                fontSize: AppFontSize.f11_5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(width: AppSpacing.s6),
            Icon(
              Icons.calendar_today_outlined,
              size: 13,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
