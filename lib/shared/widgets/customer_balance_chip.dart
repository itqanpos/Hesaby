// lib/shared/widgets/customer_balance_chip.dart
//
// One place that decides how a customer balance reads on screen.
//
// `customers.balance` is signed: positive = the customer owes the shop,
// negative = the shop owes the customer (a credit balance). A bare number
// leaves the cashier guessing which way it points, so every surface (POS bar,
// POS picker, customers list, statement header) shows the same signed phrase:
//
//   عليه + 250.00 ج.م   (red)   he owes us
//   له − 40.00 ج.م      (teal)  he is in credit
//   مسدَّد               (grey)  nothing owed either way

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../core/utils/formatters.dart';

/// Which way a customer balance points.
enum BalanceSide {
  /// The customer owes the shop.
  debit,

  /// The shop owes the customer.
  credit,

  /// Nothing owed either way.
  settled,
}

/// Text and colour for a signed customer balance.
abstract final class CustomerBalanceText {
  static BalanceSide sideOf(double balance) {
    if (balance > 0.005) return BalanceSide.debit;
    if (balance < -0.005) return BalanceSide.credit;
    return BalanceSide.settled;
  }

  /// `عليه` / `له` / `مسدَّد`.
  static String wordOf(double balance) => switch (sideOf(balance)) {
        BalanceSide.debit => 'عليه',
        BalanceSide.credit => 'له',
        BalanceSide.settled => 'مسدَّد',
      };

  /// `+ 250.00 ج.م` / `− 40.00 ج.م` / `0.00 ج.م`.
  static String amountOf(double balance, {bool withCurrency = true}) {
    final String magnitude = withCurrency
        ? AppFormatters.money(balance.abs())
        : AppFormatters.moneyPlain(balance.abs());
    return switch (sideOf(balance)) {
      BalanceSide.debit => '+ $magnitude',
      BalanceSide.credit => '− $magnitude',
      BalanceSide.settled =>
        withCurrency ? AppFormatters.money(0) : AppFormatters.moneyPlain(0),
    };
  }

  /// The whole phrase: `عليه + 250.00 ج.م`.
  static String sentenceOf(double balance, {bool withCurrency = true}) =>
      switch (sideOf(balance)) {
        BalanceSide.settled => 'مسدَّد',
        _ =>
          '${wordOf(balance)} ${amountOf(balance, withCurrency: withCurrency)}',
      };

  static Color colorOf(BuildContext context, double balance) =>
      switch (sideOf(balance)) {
        BalanceSide.debit => Theme.of(context).colorScheme.error,
        BalanceSide.credit => AppColors.brandPrimary,
        BalanceSide.settled => Theme.of(context).colorScheme.onSurfaceVariant,
      };

  static IconData iconOf(double balance) => switch (sideOf(balance)) {
        BalanceSide.debit => Icons.trending_up,
        BalanceSide.credit => Icons.account_balance_wallet_outlined,
        BalanceSide.settled => Icons.check_circle_outline,
      };
}

/// A signed customer balance: the sign, the word and the colour that say which
/// way the money points.
class CustomerBalanceChip extends StatelessWidget {
  const CustomerBalanceChip({
    required this.balance,
    this.dense = false,
    this.withCurrency = true,
    this.showIcon = true,
    this.filled = true,
    super.key,
  });

  /// Signed balance: positive = owes the shop, negative = in credit.
  final double balance;

  /// Compact variant for list rows and the POS customer bar.
  final bool dense;

  final bool withCurrency;
  final bool showIcon;

  /// Paint a tinted background. Turn off where the chip already sits on a
  /// surface that carries the meaning.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color color = CustomerBalanceText.colorOf(context, balance);
    final BalanceSide side = CustomerBalanceText.sideOf(balance);

    final TextStyle? style =
        (dense ? theme.textTheme.labelMedium : theme.textTheme.titleSmall)
            ?.copyWith(color: color, fontWeight: FontWeight.w700);

    final Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (showIcon) ...<Widget>[
          Icon(
            CustomerBalanceText.iconOf(balance),
            size: dense ? 14 : 18,
            color: color,
          ),
          SizedBox(width: dense ? 4 : 6),
        ],
        Flexible(
          child: Text(
            CustomerBalanceText.sentenceOf(balance, withCurrency: withCurrency),
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    if (!filled) {
      return content;
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 12,
        vertical: dense ? 3 : 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: side == BalanceSide.settled ? 0.08 : 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: content,
    );
  }
}
