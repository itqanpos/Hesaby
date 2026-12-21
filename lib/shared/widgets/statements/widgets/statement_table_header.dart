// lib/shared/widgets/statements/widgets/statement_table_header.dart
//
// Sticky table header row for the account statement.
//
// **Sticky, not scrolled:** the parent places this header in a `Column` above
// the `ListView`, so it must render it only when the statement has entries.
//
// **Column widths** are exported via `StatementColumns` so the row widget in
// `statement_entry_row.dart` consumes the exact same constants — no drift
// between header and rows.
//
// Column order (RTL visual order is the reverse of the widget order, i.e.
// `Date` appears rightmost and `Balance` leftmost):
//
//   [Date] | [Type] | [Description (Expanded)] | [Debit] | [Credit] | [Balance]

import 'package:flutter/material.dart';
import '../../../../../app/theme/app_colors.dart';

/// Shared column widths for the statement table header **and** entry rows.
///
/// Changing any value here automatically affects both.
abstract final class StatementColumns {
  /// Fits `dd/MM/yy` at fontSize 11.
  static const double date = 58;

  /// Fits the type badge (`فاتورة`, `مرتجع`, `دفعة`, `تسوية`).
  static const double type = 48;

  /// Fits `1,234.56` at fontSize 11.
  static const double debit = 58;

  /// Fits `1,234.56` at fontSize 11.
  static const double credit = 58;

  /// Fits `له 1,234.56` at fontSize 11 in bold, plus the cell's horizontal
  /// padding. 78 clipped the له off a credit balance on a 1280-wide window.
  static const double balance = 104;
}

class StatementTableHeader extends StatelessWidget {
  const StatementTableHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    const TextStyle style = TextStyle(
      fontSize: AppFontSize.f11,
      fontWeight: FontWeight.w800,
      color: AppColors.neutralGrey,
    );

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant, width: 1),
        ),
      ),
      child: const Row(
        children: <Widget>[
          _HeaderCell(
            width: StatementColumns.date,
            text: 'التاريخ',
            style: style,
          ),
          _HeaderCell(
            text: 'البيان',
            style: style,
            isExpanded: true,
          ),
          _HeaderCell(
            width: StatementColumns.type,
            text: 'النوع',
            style: style,
          ),
          _HeaderCell(
            width: StatementColumns.debit,
            text: 'مدين',
            style: style,
            alignRight: true,
          ),
          _HeaderCell(
            width: StatementColumns.credit,
            text: 'دائن',
            style: style,
            alignRight: true,
          ),
          _HeaderCell(
            width: StatementColumns.balance,
            text: 'الرصيد',
            style: style,
            alignRight: true,
          ),
        ],
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell({
    required this.text,
    required this.style,
    this.width = 0,
    this.isExpanded = false,
    this.alignRight = false,
  });

  final double width;
  final String text;
  final TextStyle style;
  final bool isExpanded;
  final bool alignRight;

  @override
  Widget build(BuildContext context) {
    final Widget content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        text,
        style: style,
        textAlign: alignRight ? TextAlign.right : TextAlign.left,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );

    if (isExpanded) {
      return Expanded(child: content);
    }
    return SizedBox(width: width, child: content);
  }
}
