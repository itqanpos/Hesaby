// lib/features/pos/presentation/widgets/pos_cash_received_field.dart
//
// «المبلغ المستلم» — the cashier types what the customer handed over, right
// under the balance block of the payment sheet, so the amounts are known
// before the money is counted.
//
// Presentational on purpose: the payment sheet owns the controller (it is the
// cash leg of the payment), and the caller decides what the note says.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/utils/formatters.dart';

class PosCashReceivedField extends StatelessWidget {
  const PosCashReceivedField({
    super.key,
    required this.controller,
    required this.enabled,
    required this.onChanged,
    this.label = 'المبلغ المستلم',
    this.note,
    this.noteColor,
  });

  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final String label;

  /// Change due, remaining, or "matches the total" — whatever the sheet wants
  /// to say under the box.
  final String? note;
  final Color? noteColor;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            SizedBox(
              width: 170,
              height: 40,
              child: TextField(
                controller: controller,
                enabled: enabled,
                textAlign: TextAlign.center,
                textAlignVertical: TextAlignVertical.center,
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
                  hintText: '0',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onChanged: onChanged,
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
              note!,
              textAlign: TextAlign.end,
              style: theme.textTheme.labelMedium?.copyWith(
                color: noteColor ?? scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}
