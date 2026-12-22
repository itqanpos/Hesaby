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
import '../../domain/entities/pos_cart_line.dart';
import '../dialogs/pos_payment_dialog.dart';
import '../state/pos_providers.dart';
import '../../domain/entities/pos_discount_input.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../l10n/app_localizations.dart';
import 'pos_drawer_button.dart';
import '../../../../app/theme/app_colors.dart';

/// شريط نقطة البيع السفلي في **الموبايل** — الشكل المعتمد من محمد (٢٢/١٢).
///
/// صفّين بس، من غير أي شرح مكتوب:
/// * فوق: «أصناف» و«كمية» (عدد) و«الخصم» (خانة + شريحة ج.م | %) والدرج.
/// * تحت: كارت «الصافي» (خلفية خضرا فاتحة + الإجمالي قبله)، زرار «دفع»
///   تركواز، وزرار «إلغاء».
///
/// كل الأرقام من `posCartProvider` و`posTotalsProvider` — نفس مصدر الدفع
/// والإيصال، فمفيش رقم محسوب هنا لوحده.
class PosBottomPanel extends ConsumerWidget {
  const PosBottomPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final PosCart cart = ref.watch(posCartProvider);
    final PosTotals totals = ref.watch(posTotalsProvider);
    final double maxDiscountPercent = ref.watch(maxDiscountPercentProvider);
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
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.s12,
            AppPosBar.barTopPadding,
            AppSpacing.s12,
            AppSpacing.s6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // رسائل الحماية بتظهر بس لما يكون فيه مشكلة: الخصم فوق سقف
              // الشركة أو أكبر من الإجمالي. مش جزء من الشكل العادي.
              if (ref.watch(posDiscountInputProvider).overCap)
                _GuardLine(
                  text:
                      'الحد الأقصى للخصم ${maxDiscountPercent == maxDiscountPercent.roundToDouble() ? maxDiscountPercent.toInt() : maxDiscountPercent}%',
                ),
              if (cart.discount > cart.subtotal)
                _GuardLine(
                  text: L10n.current.theDiscountIsLargerThanTheTotal(
                    _Money.text(cart.subtotal),
                  ),
                ),
              _StatsRow(
                lineCount: cart.lines.length,
                quantity: cart.lines.fold<double>(
                  0,
                  (double sum, PosCartLine line) => sum + line.quantity,
                ),
                discount: cart.discount,
                maxAllowed: maxDiscountValue,
                maxPercent: maxDiscountPercent,
              ),
              const SizedBox(height: AppSpacing.s6),
              _ActionsRow(isEmpty: cart.isEmpty, totals: totals),
            ],
          ),
        ),
      ),
    );
  }
}

/// تنسيق المبالغ في الشريط — نفس اللي الدفع والإيصال بيستخدموه.
abstract final class _Money {
  static NumberFormat get _format => NumberFormat.currency(
        locale: 'en_US',
        symbol: AppFormatters.amountPrefix,
        decimalDigits: 2,
      );

  static String text(double value) => _format.format(value);

  /// من غير رمز العملة: الرمز بيتعرض كعنصر أصغر جنب الرقم.
  static String plain(double value) => NumberFormat.currency(
        locale: 'en_US',
        symbol: '',
        decimalDigits: 2,
      ).format(value);
}

class _GuardLine extends StatelessWidget {
  const _GuardLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s4),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.error,
        ),
        textAlign: TextAlign.end,
      ),
    );
  }
}

/// الصف الأول: أصناف · كمية · الخصم · الدرج — محزوم من اليمين.
class _StatsRow extends ConsumerWidget {
  const _StatsRow({
    required this.lineCount,
    required this.quantity,
    required this.discount,
    required this.maxAllowed,
    required this.maxPercent,
  });

  final int lineCount;
  final double quantity;
  final double discount;
  final double maxAllowed;
  final double maxPercent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // ارتفاع أدنى مش ارتفاع ثابت: لما المستخدم يكبّر الخط (١.٥) المحتوى بيكبر
    // والصف بيمدّ نفسه بدل ما يعمل overflow. الكروت بتتمدد معاه كلها بنفس
    // الطول لأن الـRow بيـstretch جوه IntrinsicHeight.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppPosBar.rowHeight),
      child: IntrinsicHeight(
        child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.end,
        children: <Widget>[
          // التلات كروت بعرض متساوي (flex 1 كل واحد) والدرج مقاسه ثابت —
          // قبل كده كانوا بعروض ثابتة (٦٢/٦٢/١٤٢) والكارت الأخير كان بيضيق
          // فالعنوان يتقصّ.
          Expanded(
            child: _StatCard(
              label: 'أصناف',
              value: AppFormatters.integer(lineCount),
            ),
          ),
          const SizedBox(width: AppSpacing.s6),
          Expanded(
            child: _StatCard(
              label: 'كمية',
              value: AppFormatters.quantity(quantity),
            ),
          ),
          const SizedBox(width: AppSpacing.s6),
          Expanded(
            child: _DiscountCard(
            discount: discount,
            maxAllowed: maxAllowed,
            maxPercent: maxPercent,
            ),
          ),
          const SizedBox(width: AppSpacing.s6),
          const PosDrawerButton(
            compact: true,
            compactSize: AppPosBar.drawerSize,
            trailingGap: AppSpacing.s0,
          ),
        ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.r12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: AppFontSize.f11,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.s2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// كارت الخصم: «الخصم» + شريحة ج.م | % + الخانة.
class _DiscountCard extends ConsumerWidget {
  const _DiscountCard({
    required this.discount,
    required this.maxAllowed,
    required this.maxPercent,
  });

  final double discount;
  final double maxAllowed;
  final double maxPercent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final PosDiscountInput input = ref.watch(posDiscountInputProvider);

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.r12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s6,
        vertical: AppSpacing.s4,
      ),
      // العنوان فوق والخانة والنسبة تحته جوه نفس الكارت: الكارت بقى بنفس
      // عرض الكروت التانية، فالمساحة الأفقية مش كفاية للاتنين في سطر واحد.
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              L10n.current.discount,
              maxLines: 1,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: AppFontSize.f11,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s2),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
          // مفيش أي عرض ثابت في الصف ده: الشريحتين والخانة كلهم مرنين،
          // فتكبير الخط بيوزّع المساحة بينهم بدل ما يفيض.
          Flexible(
            child: _ModeChip(
              label: AppFormatters.currencySymbol,
              selected: input.mode == PosDiscountMode.amount,
              onTap: () => ref
                  .read(posDiscountInputProvider.notifier)
                  .setMode(PosDiscountMode.amount),
            ),
          ),
          const SizedBox(width: AppSpacing.s2),
          Flexible(
            child: _ModeChip(
              label: '%',
              selected: input.mode == PosDiscountMode.percent,
              onTap: () => ref
                  .read(posDiscountInputProvider.notifier)
                  .setMode(PosDiscountMode.percent),
            ),
          ),
          const SizedBox(width: AppSpacing.s4),
          Flexible(
            flex: 2,
            child: _DiscountField(
            discount: discount,
            maxAllowed: maxAllowed,
            maxPercent: maxPercent,
            mode: input.mode,
            percent: input.percent,
            height: AppPosBar.fieldHeight,
            onAmount: (double value) =>
                ref.read(posDiscountInputProvider.notifier).setAmount(value),
            onPercent: (double value) =>
                ref.read(posDiscountInputProvider.notifier).setPercent(value),
            ),
          ),
            ],
          ),
        ],
      ),
    );
  }
}

/// الصف التاني: الصافي · دفع · إلغاء.
class _ActionsRow extends ConsumerWidget {
  const _ActionsRow({required this.isEmpty, required this.totals});

  final bool isEmpty;
  final PosTotals totals;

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
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    // نفس القاعدة: ارتفاع أدنى ٥٦، والصف بيكبر مع الخط بدل ما يعمل overflow.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppPosBar.actionHeight),
      child: IntrinsicHeight(
        child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // كل حاجة مرنة بنسب: مفيش عرض ثابت يقدر يطلع بره الشاشة، ولا زر
          // بيتقصّ على ٣٩٠ أو مع تكبير الخط.
          Expanded(
            flex: 5,
            child: _NetCard(
              total: totals.total,
              subtotal: totals.subtotal,
              showSubtotal: totals.discount > 0,
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            flex: 6,
            child: Material(
              color: isEmpty ? scheme.outlineVariant : AppColors.accent,
              borderRadius: BorderRadius.circular(AppRadius.r12),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.r12),
                onTap: isEmpty ? null : () => _handlePay(context, ref),
                child: Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        Icons.check_circle_outline,
                        color: scheme.onPrimary,
                        size: AppFontSize.f18,
                      ),
                      const SizedBox(width: AppSpacing.s6),
                      Text(
                        L10n.current.pay,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: scheme.onPrimary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            flex: 3,
            child: Material(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.r12),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.r12),
                onTap: isEmpty ? null : () => _handleCancel(context, ref),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.r12),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Center(
                    child: Text(
                      L10n.current.cancel,
                      maxLines: 1,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isEmpty
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }
}

/// كارت «الصافي»: الرقم هو اللي بيتدفع، وتحته الإجمالي قبل الخصم لو فيه خصم.
class _NetCard extends StatelessWidget {
  const _NetCard({
    required this.total,
    required this.subtotal,
    required this.showSubtotal,
  });

  final double total;
  final double subtotal;
  final bool showSubtotal;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.posNetFill,
        borderRadius: BorderRadius.circular(AppRadius.r12),
        border: Border.all(color: AppColors.posNetBorder),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s10,
        vertical: AppSpacing.s4,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Text(
            L10n.current.net,
            maxLines: 1,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: AppFontSize.f11,
              color: scheme.onSurfaceVariant,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerEnd,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: <Widget>[
                Text(
                  _Money.plain(total),
                  style: TextStyle(
                    fontSize: AppPosBar.netValueSize,
                    fontWeight: FontWeight.w800,
                    color: AppColors.accent,
                  ),
                ),
                if (AppFormatters.amountSymbol.isNotEmpty) ...<Widget>[
                  const SizedBox(width: AppSpacing.s4),
                  Text(
                    AppFormatters.amountSymbol,
                    style: TextStyle(
                      fontSize: AppFontSize.f11,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (showSubtotal)
            Text(
              '${L10n.current.total} ${_Money.plain(subtotal)}',
              maxLines: 1,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: AppFontSize.f10_5,
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// شريحة صغيرة «ج.م» / «%» بكلمة واحدة — بدل الشريحة المقسمة اللي كانت
/// بتزنق النص في كارت بعرض الكروت التانية.
class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.r8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s6,
          vertical: AppSpacing.s2,
        ),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : AppColors.posFieldFill,
          borderRadius: BorderRadius.circular(AppRadius.r8),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: AppFontSize.f11,
              fontWeight: FontWeight.w700,
              color: selected
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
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
    this.width,
    this.height = 32,
  });

  final double discount;
  final double maxAllowed;

  /// سقف النسبة من إعدادات الشركة — الخانة بتقصّ عليه وبتكتب المقصوص.
  final double maxPercent;
  final PosDiscountMode mode;
  final double percent;
  final ValueChanged<double> onAmount;
  final ValueChanged<double> onPercent;
  /// null = العرض من الأب (Flexible). مفيش عرض ثابت للخانة.
  final double? width;
  final double height;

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
      width: widget.width,
      height: widget.height,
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
          contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
          isDense: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.r8),
          ),
        ),
      ),
    );
  }
}
