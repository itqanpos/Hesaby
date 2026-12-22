// lib/features/pos/presentation/dialogs/pos_payment_widgets.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/money/number_input_formatter.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_input_theme.dart';
import '../../../../shared/widgets/customer_balance_chip.dart';
import 'pos_payment_entry.dart';
import '../../../../l10n/app_localizations.dart';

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
    this.amountHelper,
  });

  final PosPaymentEntry entry;
  final int index;
  final bool canRemove;
  final bool enabled;

  final ValueChanged<String> onMethodChanged;
  final ValueChanged<String> onAmountChanged;
  final VoidCallback onRemove;

  /// نص مساعد تحت خانة المبلغ — بيقول للكاشير ليه «إتمام البيع» قافل.
  final String? amountHelper;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.posFieldFill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.s10, AppSpacing.s8, AppSpacing.s6, AppSpacing.s8),
        child: Row(
          // فوق مش في النص: لما النص المساعد يظهر تحت خانة المبلغ، قائمة
          // طريقة الدفع تفضل مبطوطة مع الخانة نفسها.
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // طريقة الدفع: نفس ارتفاع ونصف قطر أي خانة إدخال، وفرقها إن
            // خلفيتها primaryContainer عشان تبان قائمة اختيار مش حقل كتابة.
            SizedBox(
              height: AppInputs.height,
              child: PopupMenuButton<String>(
                enabled: enabled,
                tooltip: L10n.current.paymentMethod,
                onSelected: onMethodChanged,
                itemBuilder: (BuildContext _) => <PopupMenuEntry<String>>[
                  for (final String m in PosPaymentMethod.all)
                    PopupMenuItem<String>(
                      value: m,
                      child: Row(
                        children: <Widget>[
                          Icon(PosPaymentMethod.icon(m), size: 18),
                          const SizedBox(width: AppSpacing.s8),
                          Text(PosPaymentMethod.label(m)),
                        ],
                      ),
                    ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s10),
                  decoration: BoxDecoration(
                    color: AppColors.posNetFill,
                    borderRadius: BorderRadius.circular(AppInputs.radius),
                    border: Border.all(color: AppColors.posNetBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        PosPaymentMethod.icon(entry.method),
                        size: 18,
                        color: AppColors.accent,
                      ),
                      const SizedBox(width: AppSpacing.s6),
                      Text(
                        PosPaymentMethod.label(entry.method),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s2),
                      Icon(
                        Icons.arrow_drop_down,
                        size: 16,
                        color: AppColors.accent,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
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
                  PasteSafeNumberInputFormatter(),
                ],
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
                // الشكل كله من InputDecorationTheme المشترك: نفس الحدود
                // والخلفية والحشو وارتفاع 46 زي أي خانة في التطبيق.
                decoration: AppInputs.decoration(
                  label: L10n.current.paymentAmount,
                  suffixText: AppFormatters.amountSymbol,
                  helper: amountHelper,
                ),
                onChanged: onAmountChanged,
              ),
            ),
            if (canRemove)
              SizedBox(
                height: AppInputs.height,
                child: IconButton(
                  tooltip: L10n.current.delete,
                  icon: Icon(
                    Icons.close,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                  onPressed: enabled ? onRemove : null,
                ),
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
    this.showRemainingLine = true,
  });

  final double remaining;
  final double overpay;
  final double totalPaid;
  final bool hasNoDue;

  /// هل في عميل مسجل يتحمّل الزيادة على رصيده؟
  final bool hasCustomer;

  /// لما في عميل مسجل: هل الزيادة رايحة على رصيده ولا بترجع باقي كاش؟
  final bool excessToBalance;

  /// على الديسكتوب المتبقي مكتوب في كارت الإجماليات فوق، فمش بيتكرر هنا.
  /// على الموبايل بيفضل زي ما هو.
  final bool showRemainingLine;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    final bool fullyPaid = remaining <= 0.01 && overpay <= 0.01;
    final bool overpaid = overpay > 0.01;

    // المتبقي مكتوب في كارت الإجماليات فوق؛ مفيش داعي يتكرر هنا.
    if (!showRemainingLine && !fullyPaid && !overpaid && !hasNoDue) {
      return const SizedBox.shrink();
    }

    // «لسه فاضل مبلغ» معلومة عادية مش خطأ: لون تحذيري هادي بدل أحمر الخطأ.
    final Color color = fullyPaid
        ? AppColors.success
        : overpaid
            ? AppColors.accent
            : AppColors.warning;

    final IconData icon = fullyPaid
        ? Icons.check_circle
        : overpaid
            ? Icons.trending_up
            : Icons.pending_outlined;

    // ✅ رسالة خاصة عندما الرصيد الدائن يغطي الفاتورة
    final String label;
    if (hasNoDue && !overpaid) {
      label = L10n.current.thePreviousBalanceCoversThisInvoiceNothingToPay;
    } else if (fullyPaid) {
      label = L10n.current.paidInFull;
    } else if (overpaid && hasCustomer) {
      label = excessToBalance
          ? L10n.current
              .extraGoesOntoTheCustomerBalance(AppFormatters.money(overpay))
          : L10n.current.changeForTheCustomer(AppFormatters.money(overpay));
    } else if (overpaid) {
      // عميل نقدي: مفيش حد يتحمّل الزيادة، فبترجع له باقي.
      label = L10n.current.changeForTheCustomer(AppFormatters.money(overpay));
    } else {
      label = L10n.current.stillDue(AppFormatters.money(remaining));
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: color),
          const SizedBox(width: AppSpacing.s8),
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
      padding: const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s10, AppSpacing.s12, AppSpacing.s12),
      decoration: BoxDecoration(
        color: AppColors.posFieldFill,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            L10n.current
                .extraWhatDoYouWantToDoWithIt(AppFormatters.money(amount)),
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: AppSpacing.s8),
          SegmentedButton<bool>(
            segments: <ButtonSegment<bool>>[
              ButtonSegment<bool>(
                value: true,
                label: Text(L10n.current.addToTheCustomerBalance),
                icon: Icon(Icons.account_balance_wallet_outlined, size: 16),
              ),
              ButtonSegment<bool>(
                value: false,
                label: Text(L10n.current.giveTheChangeInCash),
                icon: Icon(Icons.redeem_outlined, size: 16),
              ),
            ],
            selected: <bool>{toBalance},
            onSelectionChanged: enabled
                ? (Set<bool> selection) => onChanged(selection.first)
                : null,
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
        color: AppColors.posNetFill,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s12),
        child: Row(
          children: <Widget>[
            Icon(icon, color: scheme.primary, size: 20),
            const SizedBox(width: AppSpacing.s8),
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

    // نفس شكل أي خانة إدخال: ارتفاع 46، نصف قطر 15، نفس الخلفية والحد.
    return Container(
      height: AppInputs.height,
      decoration: BoxDecoration(
        color: AppColors.posFieldFill,
        borderRadius: BorderRadius.circular(AppInputs.radius),
        border: Border.all(color: AppColors.posFieldBorder),
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
      child: Row(
        children: <Widget>[
          Icon(
            hasCustomer ? Icons.person : Icons.person_outline,
            size: 20,
            color: scheme.primary,
          ),
          const SizedBox(width: AppSpacing.s10),
          Expanded(
            child: Text(
              hasCustomer ? customerName! : L10n.current.cashCustomer,
              style: theme.textTheme.titleMedium,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// The money conversation of one sale, in one card:
///
/// * the customer's balance before this invoice (`الرصيد السابق` when they owe
///   it, `رصيد سابق ليه` when the shop owes them and it comes off the total),
/// * the invoice itself,
/// * what is due altogether,
/// * what is still owed after the amount the cashier typed.
class PosTotalsCard extends StatelessWidget {
  const PosTotalsCard({
    super.key,
    required this.saleTotal,
    required this.customerBalance,
    required this.hasCustomer,
    this.paidAmount = 0,
    this.remaining = 0,
    this.desktopStyle = true,
  });

  final double saleTotal;
  final double customerBalance;
  final bool hasCustomer;

  /// What the cashier has entered so far, across every payment leg.
  final double paidAmount;

  /// What is still owed after [paidAmount].
  final double remaining;

  /// The full balance story (signed balance, credit wording, remaining after
  /// the typed amount) is the desktop/Windows POS. The phone sheet keeps the
  /// card exactly as it was.
  final bool desktopStyle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool showBalance = hasCustomer &&
        (desktopStyle ? customerBalance.abs() > 0.005 : customerBalance != 0);
    final double due = customerBalance + saleTotal;
    final double payable = desktopStyle && due < 0 ? 0 : due;
    final bool showRemaining =
        desktopStyle && paidAmount > 0.005 && remaining > 0.005;

    return DecoratedBox(
      decoration: BoxDecoration(
        // كارت «المطلوب» بنفس ألوان كارت «الصافي» في شريط نقطة البيع:
        // أخضر فاتح وحد أخضر. قبل كده كان primaryContainer وده اللي طلع
        // لافندر ومحمد رفضه.
        color: showBalance ? AppColors.posFieldFill : AppColors.posNetFill,
        border: Border.all(
          color: showBalance ? AppColors.posFieldBorder : AppColors.posNetBorder,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s14, horizontal: AppSpacing.s16),
        child: showBalance
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (desktopStyle)
                    _row(
                      context,
                      customerBalance > 0
                          ? L10n.current.previousBalance
                          : L10n.current.whyAPreviousBalance,
                      CustomerBalanceText.amountOf(customerBalance),
                      color: CustomerBalanceText.colorOf(
                        context,
                        customerBalance,
                      ),
                    )
                  else
                    _row(
                      context,
                      L10n.current.previousBalance,
                      AppFormatters.money(customerBalance.abs()),
                      color:
                          customerBalance > 0 ? scheme.error : scheme.primary,
                    ),
                  const SizedBox(height: AppSpacing.s6),
                  _row(context, L10n.current.invoiceAmount,
                      AppFormatters.money(saleTotal)),
                  const Divider(height: 16),
                  _row(context, L10n.current.totalDue,
                      AppFormatters.money(payable),
                      emphasized: true, color: scheme.primary),
                  if (showRemaining) ...<Widget>[
                    const SizedBox(height: AppSpacing.s6),
                    _row(context, L10n.current.leftOnTheCustomer,
                        AppFormatters.money(remaining),
                        color: scheme.error),
                  ],
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    L10n.current.totalDue,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.accent,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  Text(
                    AppFormatters.money(payable),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w800,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (showRemaining) ...<Widget>[
                    const SizedBox(height: AppSpacing.s6),
                    Text(
                      L10n.current
                          .leftOnTheCustomer2(AppFormatters.money(remaining)),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.accent,
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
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

/// The one switch that decides what the sale button does: print the invoice
/// after the sale, or just record it.
class PosPrintToggle extends StatelessWidget {
  const PosPrintToggle({
    super.key,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    // Only the checkbox flips the value. The row used to be tappable across its
    // whole width, and it sits directly above the pay button: a thumb landing
    // on the row instead of the button silently turned printing off, and the
    // sale completed with «تم إتمام البيع بدون طباعة».
    return Material(
      color: AppColors.posFieldFill,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.s6, AppSpacing.s2, AppSpacing.s12, AppSpacing.s2),
        child: Row(
          children: <Widget>[
            Checkbox(
              value: value,
              onChanged:
                  enabled ? (bool? next) => onChanged(next ?? false) : null,
              visualDensity: VisualDensity.compact,
            ),
            Icon(
              Icons.print_outlined,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Text(
                L10n.current.printTheInvoiceAfterTheSale,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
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
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12, vertical: AppSpacing.s10),
        child: Row(
          children: <Widget>[
            Icon(Icons.error_outline, color: scheme.onErrorContainer, size: 20),
            const SizedBox(width: AppSpacing.s8),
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
