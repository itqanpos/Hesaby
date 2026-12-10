// lib/features/pos/presentation/widgets/pos_cash_received_field.dart
//
// «المبلغ المستلم نقدًا» — a cash-in-hand box above the pay button.
//
// The cashier takes the notes first and reads the change off the screen before
// opening the payment sheet. What they type here pre-fills the cash leg inside
// the sheet, so the amount is entered once.
//
// The change uses the same split as the sheet ([PosPaymentSplit]): the total
// due is the invoice plus the customer's previous balance, never the invoice
// alone.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../domain/entities/pos_cart.dart';
import '../../pos_payment_split.dart';
import '../state/pos_providers.dart';

class PosCashReceivedField extends ConsumerStatefulWidget {
  const PosCashReceivedField({super.key});

  @override
  ConsumerState<PosCashReceivedField> createState() =>
      _PosCashReceivedFieldState();
}

class _PosCashReceivedFieldState extends ConsumerState<PosCashReceivedField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  double _amount = 0;

  @override
  void initState() {
    super.initState();
    _amount = ref.read(posCashReceivedProvider);
    _controller = TextEditingController(
      text: _amount > 0 ? _formatAmount(_amount) : '',
    );
    _focusNode = FocusNode();
    _controller.addListener(_onTextChanged);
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
    final double next = parsed < 0 ? 0 : parsed;
    if (next == _amount) return;
    setState(() => _amount = next);
    ref.read(posCashReceivedProvider.notifier).state = next;
  }

  static String _formatAmount(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final PosCart cart = ref.watch(posCartProvider);
    final PosTotals totals = ref.watch(posTotalsProvider);

    // A finished or cancelled sale empties the cart; the box starts clean for
    // the next customer instead of carrying the last amount over.
    ref.listen<bool>(
      posCartProvider.select((PosCart c) => c.isEmpty),
      (bool? previous, bool isEmpty) {
        if (isEmpty && _controller.text.isNotEmpty) {
          _controller.clear();
        }
      },
    );

    final PosPaymentSplit split = PosPaymentSplit.of(
      saleTotal: totals.total,
      previousBalance: cart.customerBalance,
      totalPaid: _amount,
      hasCustomer: cart.hasCustomer,
    );

    final String? note;
    final Color noteColor;
    if (_amount <= 0) {
      note = null;
      noteColor = scheme.onSurfaceVariant;
    } else if (split.excess > 0.005) {
      note = cart.hasCustomer
          ? 'زيادة على المطلوب: ${AppFormatters.money(split.excess)}'
          : 'الباقي للعميل: ${AppFormatters.money(split.changeToCustomer)}';
      noteColor = const Color(0xFF0F7B6C);
    } else if (split.remaining > 0.005) {
      note = 'المتبقي على العميل: ${AppFormatters.money(split.remaining)}';
      noteColor = scheme.onSurfaceVariant;
    } else {
      note = 'المبلغ مطابق للمطلوب';
      noteColor = const Color(0xFF2E7D32);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                'المبلغ المستلم نقدًا',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              SizedBox(
                width: 110,
                height: 38,
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  enabled: cart.isNotEmpty,
                  textAlign: TextAlign.center,
                  textAlignVertical: TextAlignVertical.center,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: InputDecoration(
                    hintText: '0',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                AppFormatters.currencySymbol,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                note,
                textAlign: TextAlign.end,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: noteColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
