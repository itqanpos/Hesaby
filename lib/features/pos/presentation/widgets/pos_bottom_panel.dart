// lib/features/pos/presentation/widgets/pos_bottom_panel.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../../shared/widgets/app_button.dart';
import '../../../../core/money/number_input_formatter.dart';
import '../../../companies/presentation/widgets/subscription_guard.dart';
import '../../../settings/presentation/providers/company_settings_providers.dart';
import '../../domain/entities/pos_cart.dart';
import '../dialogs/pos_payment_dialog.dart';
import '../state/pos_providers.dart';
import '../../domain/entities/pos_discount_input.dart';
import 'pos_discount_mode_toggle.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../l10n/app_localizations.dart';
import 'pos_drawer_button.dart';
import '../../../../app/theme/app_colors.dart';

/// Compact bottom panel used by the POS **mobile** layout.
class PosBottomPanel extends ConsumerWidget {
  const PosBottomPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final PosCart cart = ref.watch(posCartProvider);
    final PosTotals totals = ref.watch(posTotalsProvider);
    final double maxDiscountPercent = ref.watch(maxDiscountPercentProvider);

    // Same total as the payment dialog and the receipt.
    final double maxDiscountValue = cart.subtotal * maxDiscountPercent / 100;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          top: BorderSide(color: scheme.outlineVariant, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s8, AppSpacing.s12, AppSpacing.s8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _TopRow(
                lineCount: cart.lines.length,
                discount: cart.discount,
                maxDiscountValue: maxDiscountValue,
              ),
              // With a discount on, the pre-discount total has to stay visible:
              // otherwise the customer sees one number and no way to check it.
              if (cart.discount > 0) ...<Widget>[
                const SizedBox(height: AppSpacing.s2),
                _SummaryLine(label: L10n.current.total, value: cart.subtotal),
              ],
              // الخصم فوق سقف الشركة: الرقم بيتقصّ، والرسالة بتقول الحد.
              if (ref.watch(posDiscountInputProvider).overCap) ...<Widget>[
                const SizedBox(height: AppSpacing.s2),
                Text(
                  'الحد الأقصى للخصم ${maxDiscountPercent == maxDiscountPercent.roundToDouble() ? maxDiscountPercent.toInt() : maxDiscountPercent}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.error,
                  ),
                  textAlign: TextAlign.end,
                ),
              ],
              if (cart.discount > cart.subtotal) ...<Widget>[
                const SizedBox(height: AppSpacing.s2),
                Text(
                  L10n.current.theDiscountIsLargerThanTheTotal(_SummaryLine.format(cart.subtotal)),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.error,
                  ),
                  textAlign: TextAlign.end,
                ),
              ],
              const SizedBox(height: AppSpacing.s6),
              if (totals.taxAmount > 0) ...<Widget>[
                _TaxRow(tax: totals.taxAmount),
                const SizedBox(height: AppSpacing.s2),
              ],
              _TotalRow(total: totals.total),
              const SizedBox(height: AppSpacing.s8),
              _ActionButtons(isEmpty: cart.isEmpty),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopRow extends ConsumerWidget {
  const _TopRow({
    required this.lineCount,
    required this.discount,
    required this.maxDiscountValue,
  });

  final int lineCount;
  final double discount;
  final double maxDiscountValue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Row(
      children: <Widget>[
        Icon(
          Icons.shopping_bag_outlined,
          size: 16,
          color: scheme.onSurfaceVariant,
        ),
        const SizedBox(width: AppSpacing.s4),
        Text(
          L10n.current.items(lineCount),
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const Spacer(),
        Text(
          L10n.current.discount,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: AppSpacing.s6),
        // شريحة ج.م | % — الخصم مبلغ أو نسبة (قرار محمد).
        PosDiscountModeToggle(
          mode: ref.watch(posDiscountInputProvider).mode,
          onChanged: (PosDiscountMode mode) =>
              ref.read(posDiscountInputProvider.notifier).setMode(mode),
        ),
        const SizedBox(width: AppSpacing.s6),
        _DiscountField(
          discount: discount,
          maxAllowed: maxDiscountValue,
          maxPercent: ref.watch(maxDiscountPercentProvider),
          mode: ref.watch(posDiscountInputProvider).mode,
          percent: ref.watch(posDiscountInputProvider).percent,
          onAmount: (double value) =>
              ref.read(posDiscountInputProvider.notifier).setAmount(value),
          onPercent: (double value) =>
              ref.read(posDiscountInputProvider.notifier).setPercent(value),
        ),
        const SizedBox(width: AppSpacing.s4),
        Text(
          AppFormatters.amountSymbol,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// A quiet one-line total, used for the pre-discount الإجمالي.
class _SummaryLine extends StatelessWidget {
  const _SummaryLine({required this.label, required this.value});

  final String label;
  final double value;

  static NumberFormat get _money => NumberFormat.currency(
    locale: 'en_US',
    symbol: AppFormatters.amountPrefix,
    decimalDigits: 2,
  );

  static String format(double value) => _money.format(value);

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Row(
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        Text(
          format(value),
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _TaxRow extends StatelessWidget {
  const _TaxRow({required this.tax});

  final double tax;

  static NumberFormat get _money => NumberFormat.currency(
    locale: 'en_US',
    symbol: AppFormatters.amountPrefix,
    decimalDigits: 2,
  );

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Row(
      children: <Widget>[
        Text(
          L10n.current.tax,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        Text(
          _money.format(tax),
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({required this.total});

  final double total;

  static NumberFormat get _money => NumberFormat.currency(
    locale: 'en_US',
    symbol: AppFormatters.amountPrefix,
    decimalDigits: 2,
  );

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Text(
          L10n.current.net,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const Spacer(),
        Text(
          _money.format(total),
          style: theme.textTheme.headlineSmall?.copyWith(
            color: scheme.primary,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

/// أزرار أسفل الشاشة: إلغاء + دفع
class _ActionButtons extends ConsumerWidget {
  const _ActionButtons({required this.isEmpty});

  final bool isEmpty;

  Future<void> _handleCancel(BuildContext context, WidgetRef ref) async {
    if (isEmpty) return;

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(L10n.current.cancelInvoice),
        content: Text(
          L10n.current.cancelTheCurrentInvoiceAndRemoveEveryLine,
        ),
        actions: <Widget>[
          AppButton(
            label: L10n.current.back,
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          AppButton(
            label: L10n.current.yesCancel,
            variant: AppButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );

    if (confirm == true) {
      ref.read(posCartProvider.notifier).reset();
    }
  }

  Future<void> _handlePay(BuildContext context, WidgetRef ref) async {
    final bool allowed = await SubscriptionGuard.ensureCanWrite(
      context: context,
      ref: ref,
    );
    if (!allowed || !context.mounted) return;

    await showPosPaymentDialog(context: context);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: <Widget>[
        // زر الدرج: بيظهر بس لما يتفعّل من الإعدادات (بيشيل نفسه لوحده).
        const PosDrawerButton(compact: true),
        Expanded(
          child: AppButton(
            label: L10n.current.cancel,
            icon: Icons.delete_outline,
            variant: AppButtonVariant.outline,
            expanded: true,
            size: AppButtonSize.large,
            onPressed: isEmpty ? null : () => _handleCancel(context, ref),
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          flex: 2,
          child: AppButton(
            label: L10n.current.pay,
            icon: Icons.check_circle_outline,
            expanded: true,
            size: AppButtonSize.large,
            onPressed: isEmpty ? null : () => _handlePay(context, ref),
          ),
        ),
      ],
    );
  }
}

class _DiscountField extends StatefulWidget {
  const _DiscountField({
    required this.discount,
    required this.maxAllowed,
    required this.maxPercent,
    required this.mode,
    required this.percent,
    required this.onAmount,
    required this.onPercent,
  });

  final double discount;
  final double maxAllowed;

  /// سقف النسبة من إعدادات الشركة — الخانة بتقصّ عليه وبتكتب المقصوص.
  final double maxPercent;
  final PosDiscountMode mode;
  final double percent;
  final ValueChanged<double> onAmount;
  final ValueChanged<double> onPercent;

  @override
  State<_DiscountField> createState() => _DiscountFieldState();
}

class _DiscountFieldState extends State<_DiscountField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  bool get _isPercent => widget.mode == PosDiscountMode.percent;

  /// الرقم اللي بيتعرض: النسبة في وضع النسبة، والمبلغ في وضع المبلغ.
  double get _shownValue => _isPercent ? widget.percent : widget.discount;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _formatDiscount(_shownValue));
    _focusNode = FocusNode();
    _controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(_DiscountField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_shownValue != (_isPercent ? oldWidget.percent : oldWidget.discount) &&
        !_focusNode.hasFocus) {
      _controller.text = _formatDiscount(_shownValue);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final double parsed = double.tryParse(_controller.text.trim()) ?? 0;
    if (_isPercent) {
      // الخانة كانت بتقبل 150% والحساب بيتقص عند 100% بصمت، فالرقم اللي
      // الكاشير شايفه مش اللي بيتطبق. بنقص هنا ونكتب الرقم المقصوص في
      // الخانة، فيبان اللي اتطبق فعلاً.
      final double capped = parsed > widget.maxPercent
          ? widget.maxPercent
          : (parsed < 0 ? 0 : parsed);
      if (capped != parsed) {
        _controller.text = _formatDiscount(capped);
      }
      // بنبلّغ بالرقم اللي الكاشير كتبه (مش المقصوص) عشان الشاشة تعرف
      // تقول «الحد الأقصى للخصم 20%» — القص نفسه بيحصل في الـnotifier.
      widget.onPercent(parsed);
      return;
    }
    widget.onAmount(parsed < 0 ? 0 : parsed);
  }

  static String _formatDiscount(double value) {
    if (value == 0) {
      return '';
    }
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return SizedBox(
      width: 84,
      height: 32,
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        textAlign: TextAlign.center,
        textAlignVertical: TextAlignVertical.center,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: <TextInputFormatter>[
          PasteSafeNumberInputFormatter(),
        ],
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          hintText: '0',
          contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.s6),
          isDense: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
    );
  }
}
