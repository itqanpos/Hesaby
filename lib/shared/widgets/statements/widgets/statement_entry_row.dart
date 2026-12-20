// lib/shared/widgets/statements/widgets/statement_entry_row.dart
//
// Single row of the account statement table.
//
// Layout (RTL: rightmost first): date | type badge | description | debit |
// credit | balance after the movement. One balance column only — the balance
// before a movement is the previous row's balance, so printing both columns
// said the same thing twice.
//
// A credit balance (the customer is owed) never renders as a negative number:
// it reads `له 200.00` in green. The signed value stays in the data layer.

import '../../../../../app/theme/app_colors.dart';
import '../../../../features/suppliers/domain/supplier_balance_text.dart'
    show supplierStatementBalanceText;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../core/utils/formatters.dart';
import '../models/statement_models.dart';
import 'statement_table_header.dart';

/// Red: the customer owes more. Green: the customer owes less.
const Color kStatementDebitColor = Color(0xFFC0392B);
const Color kStatementCreditColor = Color(0xFF1E8E63);

class StatementEntryRow extends StatelessWidget {
  const StatementEntryRow({
    required this.aug,
    required this.isEven,
    this.partyKind = StatementPartyKind.customer,
    this.onTap,
    super.key,
  });

  final AugmentedEntry aug;

  /// Alternating row background (zebra striping).
  final bool isEven;

  final StatementPartyKind partyKind;

  /// Optional tap handler. When null, the row is a plain container.
  final void Function(AugmentedEntry)? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final StatementEntryView entry = aug.entry;

    final Color rowColor = isEven
        ? scheme.surface
        : scheme.surfaceContainerHighest.withValues(alpha: 0.3);

    final Widget content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          SizedBox(
            width: StatementColumns.date,
            child: Text(
              DateFormat('dd/MM/yy', 'en_US').format(entry.date.toLocal()),
              maxLines: 1,
              softWrap: false,
              style: TextStyle(fontSize: AppFontSize.f11, color: scheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: _DescriptionCell(entry: entry),
          ),
          SizedBox(
            width: StatementColumns.type,
            child: _TypeBadge(entry: entry),
          ),
          _NumericCell(
            width: StatementColumns.debit,
            text: entry.debit > 0
                ? AppFormatters.moneyPlain(entry.debit)
                : '—',
            color: entry.debit > 0
                ? kStatementDebitColor
                : scheme.onSurfaceVariant,
            weight: entry.debit > 0 ? FontWeight.w700 : FontWeight.normal,
          ),
          _NumericCell(
            width: StatementColumns.credit,
            text: entry.credit > 0
                ? AppFormatters.moneyPlain(entry.credit)
                : '—',
            color: entry.credit > 0
                ? kStatementCreditColor
                : scheme.onSurfaceVariant,
            weight: entry.credit > 0 ? FontWeight.w700 : FontWeight.normal,
          ),
          _NumericCell(
            width: StatementColumns.balance,
            text: partyKind == StatementPartyKind.supplier
                ? supplierStatementBalanceText(
                    aug.currentBalance, AppFormatters.moneyPlain)
                : AppFormatters.balanceText(aug.currentBalance),
            color: balanceColor(aug.currentBalance, scheme),
            weight: FontWeight.w800,
          ),
        ],
      ),
    );

    if (onTap == null) {
      return Container(color: rowColor, child: content);
    }
    return Material(
      color: rowColor,
      child: InkWell(
        onTap: () => onTap!(aug),
        child: content,
      ),
    );
  }
}

/// Colour for a balance value: red when the customer owes, green when the
/// balance is a credit in their favour, muted at zero.
Color balanceColor(double balance, ColorScheme scheme) {
  if (balance > 0.01) return kStatementDebitColor;
  if (balance < -0.01) return kStatementCreditColor;
  return scheme.onSurfaceVariant;
}

// ============================================================================
// Type badge
// ============================================================================

class _TypeBadge extends StatelessWidget {
  const _TypeBadge({required this.entry});

  final StatementEntryView entry;

  /// Badge text for the movement. A cancelled invoice is a reversal, not a
  /// customer return, so it keeps its own label.
  String get _label {
    if (entry.kind == StatementEntryKind.saleReversal &&
        (entry.description ?? '').contains('إلغاء')) {
      return 'إلغاء';
    }
    switch (entry.kind) {
      case StatementEntryKind.sale:
        return 'فاتورة';
      case StatementEntryKind.purchase:
        return 'مشتريات';
      case StatementEntryKind.purchaseReturn:
        return 'مرتجع شراء';
      case StatementEntryKind.saleReversal:
        return 'مرتجع';
      case StatementEntryKind.payment:
        return 'دفعة';
      case StatementEntryKind.adjustment:
        return 'تسوية';
      case StatementEntryKind.unknown:
        return 'حركة';
    }
  }

  Color get _color {
    switch (entry.kind) {
      case StatementEntryKind.sale:
      case StatementEntryKind.purchase:
        return kStatementDebitColor;
      case StatementEntryKind.saleReversal:
      case StatementEntryKind.purchaseReturn:
        return const Color(0xFFB26A00);
      case StatementEntryKind.payment:
        return kStatementCreditColor;
      case StatementEntryKind.adjustment:
        return const Color(0xFF4A6FA5);
      case StatementEntryKind.unknown:
        return const Color(0xFF6B7B78);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color color = _color;
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          _label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: AppFontSize.f10,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Description cell
// ============================================================================

class _DescriptionCell extends StatelessWidget {
  const _DescriptionCell({required this.entry});

  final StatementEntryView entry;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            entry.hasDescription ? entry.description! : entry.kind.arabicLabel,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: AppFontSize.f12,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          if (entry.hasReference) ...<Widget>[
            const SizedBox(height: AppSpacing.s2),
            Text(
              entry.reference!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppFontSize.f10,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (entry.hasNotes) ...<Widget>[
            const SizedBox(height: AppSpacing.s2),
            Text(
              entry.notes!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppFontSize.f10,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================================
// Numeric cell
// ============================================================================

class _NumericCell extends StatelessWidget {
  const _NumericCell({
    required this.width,
    required this.text,
    required this.color,
    required this.weight,
  });

  final double width;
  final String text;
  final Color color;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Text(
            text,
            textAlign: TextAlign.right,
            maxLines: 1,
            style: TextStyle(
              fontSize: AppFontSize.f11,
              fontWeight: weight,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}
