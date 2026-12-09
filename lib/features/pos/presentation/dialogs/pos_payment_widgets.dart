// lib/features/pos/presentation/dialogs/pos_payment_widgets.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/utils/formatters.dart';
import 'pos_payment_entry.dart';

// ============================================================================
// Payment entry card
// ============================================================================

class PosPaymentEntryCard extends StatelessWidget {
  const PosPaymentEntryCard({
    super.key,
    required this.entry,
    required this.index,
    required this.canRemove,
    required this.enabled,
    required this.onMethodChanged,
    required this.onAmountChanged,
    required this.onRemove,
  });

  final PosPaymentEntry entry;
  final int index;
  final bool canRemove;
  final bool enabled;
  final ValueChanged<String> onMethodChanged;
  final ValueChanged<String> onAmountChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        child: Row(
          children: <Widget>[
            PopupMenuButton<String>(
              enabled: enabled,
              tooltip: 'طريقة الدفع',
              onSelected: onMethodChanged,
              itemBuilder: (BuildContext _) => <PopupMenuEntry<String>>[
                for (final String m in PosPaymentMethod.all)
                  PopupMenuItem<String>(
                    value: m,
                    child: Row(
                      children: <Widget>[
                        Icon(PosPaymentMethod.icon(m), size: 18),
                        const SizedBox(width: 8),
                        Text(PosPaymentMethod.label(m)),
                      ],
                    ),
                  ),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      PosPaymentMethod.icon(entry.method),
                      size: 18,
                      color: scheme.onPrimaryContainer,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      PosPaymentMethod.label(entry.method),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.arrow_drop_down,
                      size: 16,
                      color: scheme.onPrimaryContainer,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: entry.controller,
                enabled: enabled,
                textAlign: TextAlign.left,
                textDirection: TextDirection.ltr,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
                decoration: InputDecoration(
                  // مفيش hint برقم: الحقل فاضي فعلًا لحد ما الكاشير يكتب.
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  suffixText: '${AppFormatters.currencySymbol}',
                  border: OutlineInputBorder(),
                ),
                onChanged: onAmountChanged,
              ),
            ),
            if (canRemove)
              IconButton(
                tooltip: 'حذف',
                icon: Icon(
                  Icons.close,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                onPressed: enabled ? onRemove : null,
              ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Remaining indicator (✅ محدَّث — حالة "الرصيد يغطي")
// ============================================================================

class PosRemainingIndicator extends StatelessWidget {
  const PosRemainingIndicator({
    super.key,
    required this.remaining,
    required this.overpay,
    required this.totalPaid,
    required this.hasNoDue,
    required this.hasCustomer,
    this.excessToBalance = true,
  });

  final double remaining;
  final double overpay;
  final double totalPaid;
  final bool hasNoDue;

  /// هل في عميل مسجل يتحمّل الزيادة على رصيده؟
  final bool hasCustomer;

  /// لما في عميل مسجل: هل الزيادة رايحة على رصيده ولا بترجع باقي كاش؟
  final bool excessToBalance;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final bool fullyPaid = remaining <= 0.01 && overpay <= 0.01;
    final bool overpaid = overpay > 0.01;

    final Color color = fullyPaid
        ? const Color(0xFF2E7D32)
        : overpaid
            ? const Color(0xFF0F7B6C)
            : scheme.error;

    final IconData icon = fullyPaid
        ? Icons.check_circle
        : overpaid
            ? Icons.trending_up
            : Icons.pending_outlined;

    // ✅ رسالة خاصة عندما الرصيد الدائن يغطي الفاتورة
    final String label;
    if (hasNoDue && !overpaid) {
      label = 'الرصيد السابق يغطي الفاتورة — لا مبلغ مطلوب';
    } else if (fullyPaid) {
      label = 'المدفوع مطابق للمطلوب';
    } else if (overpaid && hasCustomer) {
      label = excessToBalance
          ? 'زيادة تُضاف لرصيد العميل: ${AppFormatters.money(overpay)}'
          : 'الباقي للعميل: ${AppFormatters.money(overpay)}';
    } else if (overpaid) {
      // عميل نقدي: مفيش حد يتحمّل الزيادة، فبترجع له باقي.
      label = 'الباقي للعميل: ${AppFormatters.money(overpay)}';
    } else {
      label = 'المتبقي: ${AppFormatters.money(remaining)}';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          // مش بنعرض مبلغ إلا لو الكاشير كتب حاجة فعلًا — صفر مش مبلغ.
          if (totalPaid > 0.01)
            Text(
              AppFormatters.money(totalPaid),
              style: theme.textTheme.titleSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================================
// Excess choice
// ============================================================================

/// لما عميل مسجل يدفع أكتر من الفاتورة: تحويل الزيادة لرصيده ولا إرجاعها باقي.
class PosExcessChoice extends StatelessWidget {
  const PosExcessChoice({
    super.key,
    required this.amount,
    required this.toBalance,
    required this.enabled,
    required this.onChanged,
  });

  final double amount;
  final bool toBalance;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'الزيادة ${AppFormatters.money(amount)} — تعمل فيها إيه؟',
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: const <ButtonSegment<bool>>[
              ButtonSegment<bool>(
                value: true,
                label: Text('أضف لرصيد العميل'),
                icon: Icon(Icons.account_balance_wallet_outlined, size: 16),
              ),
              ButtonSegment<bool>(
                value: false,
                label: Text('ارجّع الباقي كاش'),
                icon: Icon(Icons.redeem_outlined, size: 16),
              ),
            ],
            selected: <bool>{toBalance},
            onSelectionChanged:
                enabled ? (Set<bool> selection) => onChanged(selection.first) : null,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Info banner
// ============================================================================

class PosInfoBanner extends StatelessWidget {
  const PosInfoBanner({
    super.key,
    required this.icon,
    required this.message,
  });

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: <Widget>[
            Icon(icon, color: scheme.primary, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: scheme.onSurface),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Sub-widgets
// ============================================================================

class PosCustomerRow extends StatelessWidget {
  const PosCustomerRow({
    super.key,
    required this.customerName,
  });
  final String? customerName;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool hasCustomer = customerName != null;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: <Widget>[
            Icon(
              hasCustomer ? Icons.person : Icons.person_outline,
              color: scheme.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                hasCustomer ? customerName! : 'عميل نقدي',
                style: theme.textTheme.titleMedium,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PosTotalsCard extends StatelessWidget {
  const PosTotalsCard({
    super.key,
    required this.saleTotal,
    required this.customerBalance,
    required this.hasCustomer,
  });

  final double saleTotal;
  final double customerBalance;
  final bool hasCustomer;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool showBalance = hasCustomer && customerBalance != 0;
    final double total =
        showBalance ? customerBalance + saleTotal : saleTotal;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: showBalance
            ? scheme.surfaceContainerHighest
            : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        child: showBalance
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _row(context, 'الرصيد السابق',
                      AppFormatters.money(customerBalance.abs()),
                      color: customerBalance > 0
                          ? scheme.error
                          : scheme.primary),
                  const SizedBox(height: 6),
                  _row(context, 'قيمة الفاتورة',
                      AppFormatters.money(saleTotal)),
                  const Divider(height: 16),
                  _row(context, 'الإجمالي المطلوب',
                      AppFormatters.money(total),
                      emphasized: true,
                      color: scheme.primary),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'الإجمالي المطلوب',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppFormatters.money(total),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w800,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    bool emphasized = false,
    Color? color,
  }) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: emphasized
                ? theme.textTheme.titleMedium
                : theme.textTheme.bodyMedium,
          ),
        ),
        Text(
          value,
          style: (emphasized
                  ? theme.textTheme.headlineSmall
                  : theme.textTheme.bodyLarge)
              ?.copyWith(
            color: color ?? scheme.onSurface,
            fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class PosErrorBanner extends StatelessWidget {
  const PosErrorBanner({
    super.key,
    required this.message,
  });
  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: <Widget>[
            Icon(Icons.error_outline,
                color: scheme.onErrorContainer, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: scheme.onErrorContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
