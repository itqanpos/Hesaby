// lib/features/cash/presentation/widgets/shift_required_dialog.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/app_button.dart';
import '../../domain/entities/cash_entities.dart';
import '../providers/cash_providers.dart';
import 'open_shift_dialog.dart';

/// The one sentence a cashier sees when cash is refused for lack of a shift.
const String kShiftRequiredMessage =
    'حركات الكاش بتتسجل جوه وردية مفتوحة. افتح وردية عشان تكمّل.';

/// Makes sure a shift is open before a cash movement is written.
///
/// Returns true when a shift is open (already, or just opened from the
/// dialog). Returns false when the cashier dismissed the dialog, and then the
/// caller must not write the movement.
Future<bool> ensureOpenShiftForCash(
  BuildContext context,
  WidgetRef ref, {
  String message = kShiftRequiredMessage,
}) async {
  final Shift? existing = await ref.read(activeShiftProvider.future);
  if (existing != null && existing.isOpen) {
    return true;
  }
  if (!context.mounted) {
    return false;
  }

  final bool? wants = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext ctx) => _ShiftRequiredDialog(message: message),
  );
  if (wants != true || !context.mounted) {
    return false;
  }

  final Shift? opened = await showOpenShiftDialog(context: context);
  return opened != null && opened.isOpen;
}

class _ShiftRequiredDialog extends StatelessWidget {
  const _ShiftRequiredDialog({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: <Widget>[
          Icon(Icons.lock_clock, color: scheme.primary),
          const SizedBox(width: 8),
          const Expanded(child: Text('وردية مفتوحة مطلوبة')),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(message),
          const SizedBox(height: 12),
          Text(
            'افتح وردية بالمبلغ الموجود في الدرج، وبعدها تكمّل العملية عادي.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      actions: <Widget>[
        AppButton(
          label: 'إلغاء',
          variant: AppButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        AppButton(
          label: 'افتح وردية',
          icon: Icons.play_arrow,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}
