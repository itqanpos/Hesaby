// lib/features/purchases/presentation/widgets/purchase_bottom_panel.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../domain/entities/purchase_cart.dart';
import '../state/purchase_providers.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/money/latin_digits_formatter.dart';

/// Bottom panel: totals + discount/tax + save actions.
class PurchaseBottomPanel extends ConsumerStatefulWidget {
  const PurchaseBottomPanel({
    super.key,
    required this.onSaveDraft,
    required this.onSaveAndConfirm,
    this.isSubmitting = false,
    this.paidAmountLocked = false,
    this.onRecordPayment,
  });

  final VoidCallback onSaveDraft;
  final VoidCallback onSaveAndConfirm;
  final bool isSubmitting;

  /// الفاتورة مؤكدة/ملغاة: «المدفوع» مش بيتعدّل من الفورم.
  ///
  /// الداتابيز بترفض التعديل (`guard_purchases_paid_amount`)، والتصميم
  /// المحاسبي صح: المبلغ المدفوع بيتغيّر بتسجيل دفعة، مش بتعديل الفاتورة.
  /// قبل كده الخانة كانت مفتوحة، فأول حفظ بيترمي للمستخدم خطأ تقني غامض.
  final bool paidAmountLocked;

  /// بيفتح شيت «تسجيل دفعة» — الحل الصح بدل تعديل المبلغ المدفوع.
  final VoidCallback? onRecordPayment;

  @override
  ConsumerState<PurchaseBottomPanel> createState() =>
      _PurchaseBottomPanelState();
}

class _PurchaseBottomPanelState
    extends ConsumerState<PurchaseBottomPanel> {
  late final TextEditingController _discountController;
  late final TextEditingController _taxController;
  late final TextEditingController _paidAmountController;
  final FocusNode _paidFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    final PurchaseCart cart = ref.read(purchaseCartProvider);
    _discountController = TextEditingController(
      text: cart.discount > 0 ? _formatNumber(cart.discount) : '',
    );
    _taxController = TextEditingController(
      text: cart.taxAmount > 0 ? _formatNumber(cart.taxAmount) : '',
    );
    _paidAmountController = TextEditingController(
      text: cart.paidAmount > 0 ? _formatNumber(cart.paidAmount) : '',
    );
  }

  @override
  void dispose() {
    _discountController.dispose();
    _taxController.dispose();
    _paidAmountController.dispose();
    _paidFocus.dispose();
    super.dispose();
  }

  static String _formatNumber(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(2);
  }

  void _onDiscountChanged(String raw) {
    final double v = double.tryParse(raw.trim()) ?? 0;
    ref.read(purchaseCartProvider.notifier).setDiscount(v);
  }

  void _onTaxChanged(String raw) {
    final double v = double.tryParse(raw.trim()) ?? 0;
    ref.read(purchaseCartProvider.notifier).setTaxAmount(v);
  }

  void _onPaidAmountChanged(String raw) {
    final double v = double.tryParse(raw.trim()) ?? 0;
    ref.read(purchaseCartProvider.notifier).setPaidAmount(v);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final PurchaseCart cart = ref.watch(purchaseCartProvider);

    // «آجل»: الفاتورة كلها على حساب المورد، فخانة «المدفوع» مقفولة على صفر
    // (المبلغ بيتسجل بعدين كدفعة مورد). بدون القفل ده الخانة كانت هتقبل رقم
    // والطريقة تفضل credit، والقاعدة بترفض دفعة مورد بطريقة credit.
    final bool isCredit = cart.paymentMethod == 'credit';

    // لو المبلغ المدفوع اتغيّر من مكان تاني (تحميل مسودة، إعادة بناء الشاشة)،
    // الخانة تتحدّث معاه. وإحنا مش بنلمس النص وهو متعلم/مكتوب فيه.
    ref.listen<PurchaseCart>(purchaseCartProvider, (PurchaseCart? prev, PurchaseCart next) {
      if (_paidFocus.hasFocus) return;
      final String nextText =
          next.paidAmount > 0 ? _formatNumber(next.paidAmount) : '';
      if (nextText != _paidAmountController.text) {
        _paidAmountController.text = nextText;
      }
    });

    final bool canSave = cart.isNotEmpty &&
        cart.hasSupplier &&
        cart.hasPurchaseDate &&
        !widget.isSubmitting;

    return Container(
      padding: const EdgeInsets.fromLTRB(AppSpacing.s12, AppSpacing.s8, AppSpacing.s12, AppSpacing.s12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          top: BorderSide(
            color: scheme.outlineVariant,
            width: 0.5,
          ),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // ---- Discount + Tax + Paid Amount + Payment Method ----
            Row(
              children: <Widget>[
                Expanded(
                  child: _SmallNumberField(
                    controller: _discountController,
                    label: 'الخصم',
                    onChanged: _onDiscountChanged,
                    enabled: !widget.isSubmitting,
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: _SmallNumberField(
                    controller: _taxController,
                    label: 'الضريبة',
                    onChanged: _onTaxChanged,
                    enabled: !widget.isSubmitting,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),

            // ---- Paid Amount + Payment Method ----
            Row(
              children: <Widget>[
                Expanded(
                  child: TextFormField(
                    controller: _paidAmountController,
                    focusNode: _paidFocus,
                    enabled: !widget.isSubmitting &&
                        !widget.paidAmountLocked &&
                        !isCredit,
                    // الضغط على الخانة بيعلّم الرقم كله، فأول رقم بيكتبه
                    // المستخدم بيستبدله — قبل كده الأرقام كانت بتتضاف على
                    // اللي موجود (500 بقت 550000 على إجمالي 500).
                    onTap: () {
                      _paidAmountController.selection = TextSelection(
                        baseOffset: 0,
                        extentOffset: _paidAmountController.text.length,
                      );
                    },
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: <TextInputFormatter>[
                      const LatinDigitsFormatter(),
                    ],
                    onChanged: _onPaidAmountChanged,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: 'المبلغ المدفوع',
                      hintText: '0',
                      helper: widget.paidAmountLocked
                          ? Row(
                              children: <Widget>[
                                const Expanded(
                                  child: Text(
                                    'المبلغ المدفوع بيتغيّر بتسجيل دفعة.',
                                    style: TextStyle(fontSize: AppFontSize.f11),
                                  ),
                                ),
                                if (widget.onRecordPayment != null)
                                  TextButton(
                                    onPressed: widget.onRecordPayment,
                                    style: TextButton.styleFrom(
                                      padding: EdgeInsets.zero,
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    child: const Text(
                                      'تسجيل دفعة',
                                      style: TextStyle(fontSize: AppFontSize.f11),
                                    ),
                                  ),
                              ],
                            )
                          : null,
                      helperMaxLines: 2,
                      suffixText: AppFormatters.amountSymbol,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.s8,
                        vertical: AppSpacing.s10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey<String>(cart.paymentMethod),
                    initialValue: cart.paymentMethod,
                    isExpanded: true,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: 'طريقة الدفع',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.s8,
                        vertical: AppSpacing.s10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    items: const <DropdownMenuItem<String>>[
                      DropdownMenuItem<String>(
                        value: 'cash',
                        child: Text('نقدي'),
                      ),
                      DropdownMenuItem<String>(
                        value: 'card',
                        child: Text('بطاقة'),
                      ),
                      DropdownMenuItem<String>(
                        value: 'instapay',
                        child: Text('InstaPay'),
                      ),
                      DropdownMenuItem<String>(
                        value: 'bank_transfer',
                        child: Text('تحويل بنكي'),
                      ),
                      DropdownMenuItem<String>(
                        value: 'credit',
                        child: Text('آجل'),
                      ),
                    ],
                    onChanged: widget.isSubmitting
                        ? null
                        : (String? v) {
                            if (v != null) {
                              ref.read(purchaseCartProvider.notifier).setPaymentMethod(v);
                            }
                          },
                  ),
                ),
              ],
            ),

            if (isCredit)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.s6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      Icons.schedule,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.s6),
                    Expanded(
                      child: Text(
                        'فاتورة آجلة: رصيد المورد هيزيد بقيمة الفاتورة، '
                        'والمدفوع يتسجل بعدين من كشف حساب المورد أو من الفاتورة.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            const SizedBox(height: AppSpacing.s8),

            // ---- Subtotals ----
            _row(theme, 'المجموع الفرعي',
                AppFormatters.money(cart.subtotal)),
            if (cart.discount > 0)
              _row(theme, 'الخصم',
                  '- ${AppFormatters.money(cart.discount)}'),
            if (cart.taxAmount > 0)
              _row(theme, 'الضريبة',
                  '+ ${AppFormatters.money(cart.taxAmount)}'),
            const Divider(height: 12),
            _row(
              theme,
              'الإجمالي',
              AppFormatters.money(cart.total),
              emphasized: true,
            ),
            // المتبقي بعد الدفع: بيتحدّث مع كل تغيير في «المبلغ المدفوع»،
            // ولو المدفوع زاد عن الإجمالي بيقول «زيادة» بالرقم.
            ..._remainingRows(theme, cart),
            const SizedBox(height: AppSpacing.s10),

            // ---- Save actions ----
            Row(
              children: <Widget>[
                Expanded(
                  child: AppButton(
                    label: 'حفظ كمسودة',
                    icon: Icons.save_outlined,
                    variant: AppButtonVariant.secondary,
                    expanded: true,
                    onPressed: canSave ? widget.onSaveDraft : null,
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: AppButton(
                    label: 'حفظ وتأكيد',
                    icon: Icons.check_circle_outline,
                    expanded: true,
                    isLoading: widget.isSubmitting,
                    onPressed: canSave ? widget.onSaveAndConfirm : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// سطر «المتبقي بعد الدفع» (أو «زيادة» لو المدفوع أكبر من الإجمالي).
  List<Widget> _remainingRows(ThemeData theme, PurchaseCart cart) {
    final double diff = cart.total - cart.paidAmount;
    if (diff < -0.005) {
      return <Widget>[
        _row(
          theme,
          'زيادة عن الإجمالي',
          AppFormatters.money(-diff),
          color: AppColors.success,
        ),
      ];
    }
    return <Widget>[
      _row(
        theme,
        'المتبقي بعد الدفع',
        AppFormatters.money(diff),
        color: diff > 0.005
            ? AppColors.warning
            : theme.colorScheme.onSurfaceVariant,
      ),
    ];
  }

  Widget _row(
    ThemeData theme,
    String label,
    String value, {
    bool emphasized = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: (emphasized
                      ? theme.textTheme.titleSmall
                      : theme.textTheme.bodySmall)
                  ?.copyWith(
                fontWeight: emphasized ? FontWeight.w700 : null,
              ),
            ),
          ),
          Text(
            value,
            style: (emphasized
                    ? theme.textTheme.titleMedium
                    : theme.textTheme.bodyMedium)
                ?.copyWith(
              fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
              color: color ?? (emphasized ? theme.colorScheme.primary : null),
            ),
          ),
        ],
      ),
    );
  }
}

class _SmallNumberField extends StatelessWidget {
  const _SmallNumberField({
    required this.controller,
    required this.label,
    required this.onChanged,
    required this.enabled,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      textAlign: TextAlign.center,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: <TextInputFormatter>[
        const LatinDigitsFormatter(),
      ],
      onChanged: onChanged,
      decoration: InputDecoration(
        isDense: true,
        labelText: label,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s8,
          vertical: AppSpacing.s10,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }
}
