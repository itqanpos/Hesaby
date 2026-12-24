// lib/features/pos/presentation/dialogs/pos_payment_widgets.dart

import 'dart:ui' show PathMetric;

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

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s2,
        AppSpacing.s2,
        AppSpacing.s2,
        AppSpacing.s2,
      ),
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
                    color: AppColors.posFieldFill,
                    borderRadius: BorderRadius.circular(AppInputs.radius),
                    border: Border.all(color: AppColors.posFieldBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        PosPaymentMethod.icon(entry.method),
                        size: 18,
                        color: AppColors.ink,
                      ),
                      const SizedBox(width: AppSpacing.s6),
                      Text(
                        PosPaymentMethod.label(entry.method),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s2),
                      Icon(
                        Icons.arrow_drop_down,
                        size: 16,
                        color: AppColors.meta,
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
                // «المبلغ» كـhint مش label عائم: الليبل العائم كان بيركب على
                // الرقم في الشكل المعتمد.
                decoration: AppInputs.decoration(
                  hint: L10n.current.paymentAmount,
                  suffixText: AppFormatters.amountSymbol,
                  helper: amountHelper,
                ).copyWith(
                  floatingLabelBehavior: FloatingLabelBehavior.never,
                  filled: true,
                  fillColor: AppColors.posFieldFill,
                  border: _entryBorder(AppColors.posFieldBorder),
                  enabledBorder: _entryBorder(AppColors.posFieldBorder),
                  focusedBorder: _entryBorder(AppColors.accent),
                  disabledBorder: _entryBorder(AppColors.posFieldBorder),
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
    );
  }

  static OutlineInputBorder _entryBorder(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppInputs.radius),
        borderSide: BorderSide(color: color),
      );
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
    final bool showBalance = hasCustomer && customerBalance.abs() > 0.005;
    final double due = customerBalance + saleTotal;
    final double payable = due < 0 ? 0 : due;
    final bool showPaid = paidAmount > 0.005;
    final double left = remaining <= 0.005 ? 0 : remaining;

    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        AppSpacing.s14,
        AppSpacing.s16,
        AppSpacing.s16,
      ),
      decoration: BoxDecoration(
        // الشكل المعتمد من محمد (٢٣/١٢): التركواز في مربع الإجماليات بس.
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[AppColors.payTotalsStart, AppColors.payTotalsEnd],
        ),
        borderRadius: BorderRadius.circular(AppRadius.r12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _row(theme, L10n.current.total, AppFormatters.money(saleTotal)),
          if (showBalance) ...<Widget>[
            const SizedBox(height: AppSpacing.s8),
            _row(
              theme,
              desktopStyle && customerBalance <= 0
                  ? L10n.current.whyAPreviousBalance
                  : L10n.current.previousBalance,
              CustomerBalanceText.amountOf(customerBalance),
            ),
          ],
          const SizedBox(height: AppSpacing.s10),
          // «المطلوب» على شريط أفتح — الرقم اللي بيتدفع.
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s12,
              vertical: AppSpacing.s10,
            ),
            decoration: BoxDecoration(
              // التصميم المعتمد (٢٤/١٢): «المطلوب» تيل-تينت.
              color: AppColors.tealActionSurface,
              borderRadius: BorderRadius.circular(AppRadius.r8),
            ),
            child: _row(
              theme,
              L10n.current.due,
              AppFormatters.money(payable),
              emphasized: true,
            ),
          ),
          // «المدفوع» و«المتبقي» بيظهروا بعد ما الكاشير يكتب مبلغ: صفر مش مبلغ.
          if (showPaid) ...<Widget>[
            const SizedBox(height: AppSpacing.s10),
            _row(theme, L10n.current.paid, AppFormatters.money(paidAmount)),
            const SizedBox(height: AppSpacing.s8),
            _row(
              theme,
              L10n.current.leftOnTheCustomer,
              AppFormatters.money(left),
              valueColor: AppColors.payRemaining,
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(
    ThemeData theme,
    String label,
    String value, {
    bool emphasized = false,
    Color? valueColor,
  }) {
    return Row(
      children: <Widget>[
        // النص والرقم الاتنين مرنين: أسماء زي «المتبقي على العميل» مع رقم
        // طويل مش بتطلع برة المربع على أي مقاس.
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (emphasized
                    ? theme.textTheme.titleMedium
                    : theme.textTheme.bodyMedium)
                ?.copyWith(
              // الشريط التيل فاتح (tealActionSurface): الأبيض عليه مش مقروء.
              color: emphasized ? AppColors.tealAction : AppColors.payOnGradientLabel,
              fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: (emphasized
                    ? theme.textTheme.headlineSmall
                    : theme.textTheme.bodyLarge)
                ?.copyWith(
              color: valueColor ??
                  (emphasized ? AppColors.tealAction : AppColors.onBrand),
              fontWeight: emphasized ? FontWeight.w900 : FontWeight.w700,
            ),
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

/// إطار منقّط حوالين «إضافة طريقة دفع» — الشكل المعتمد في شيت الدفع.
class PosDashedBorderPainter extends CustomPainter {
  const PosDashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final Path path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    const double dash = 6;
    const double gap = 4;
    for (final PathMetric metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final double next = distance + dash;
        canvas.drawPath(
          metric.extractPath(distance, next.clamp(0, metric.length)),
          paint,
        );
        distance = next + gap;
      }
    }
  }

  @override
  bool shouldRepaint(PosDashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
