// lib/features/cash/presentation/widgets/shift_gate.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../domain/entities/cash_entities.dart';
import '../providers/cash_providers.dart';
import 'close_shift_dialog.dart';
import 'open_shift_dialog.dart';

/// The sentences a cashier sees when cash is refused. One place, so the app
/// never says the same thing two different ways.
const String kShiftRequiredMessage =
    'حركات الكاش بتتسجل جوه وردية مفتوحة. افتح وردية عشان تكمّل.';
const String kShiftPreviousDayMessage =
    'فيه وردية مفتوحة من يوم سابق. اقفلها الأول (المعدود والفرق) قبل أي حركة كاش النهاردة.';

/// Makes sure the person can write cash right now.
///
/// Three states, each with its own sentence and its own button on the same
/// screen:
///   * no shift open          -> «افتح وردية»
///   * a shift open today     -> pass
///   * a shift open from an
///     earlier day            -> «اقفل الوردية» (counted cash + variance)
///
/// Returns true only when a shift of today is open and the caller may write
/// the movement. Nothing here closes a shift on its own.
Future<bool> ensureShiftReadyForCash(BuildContext context, WidgetRef ref) async {
  final Shift? shift = await ref.read(activeShiftProvider.future);
  if (!context.mounted) {
    return false;
  }

  if (shift == null) {
    final bool? wants = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) => const _ShiftGateDialog(
        title: 'وردية مفتوحة مطلوبة',
        message: kShiftRequiredMessage,
        body: 'افتح وردية بالمبلغ الموجود في الدرج، وبعدها تكمّل العملية عادي.',
        actionLabel: 'افتح وردية',
        actionIcon: Icons.play_arrow,
      ),
    );
    if (wants != true || !context.mounted) {
      return false;
    }
    final Shift? opened = await showOpenShiftDialog(context: context);
    if (opened == null || !context.mounted) {
      return false;
    }
    return !opened.isFromPreviousDay(DateTime.now());
  }

  if (shift.isFromPreviousDay(DateTime.now())) {
    final bool? wants = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) => const _ShiftGateDialog(
        title: 'وردية مفتوحة من يوم سابق',
        message: kShiftPreviousDayMessage,
        body: 'اقفلها بالمبلغ المعدود، والفرق بيتسجل زي ما هو. مفيش قفل أوتوماتيك.',
        actionLabel: 'اقفل الوردية',
        actionIcon: Icons.stop_circle_outlined,
      ),
    );
    if (wants != true || !context.mounted) {
      return false;
    }
    final Shift? closed = await showCloseShiftDialog(context: context, shift: shift);
    if (closed == null || !context.mounted) {
      return false;
    }
    // After closing yesterday's shift the person still needs one for today.
    return ensureShiftReadyForCash(context, ref);
  }

  return true;
}

class _ShiftGateDialog extends StatelessWidget {
  const _ShiftGateDialog({
    required this.title,
    required this.message,
    required this.body,
    required this.actionLabel,
    required this.actionIcon,
  });

  final String title;
  final String message;
  final String body;
  final String actionLabel;
  final IconData actionIcon;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Row(
        children: <Widget>[
          Icon(Icons.lock_clock, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(child: Text(title)),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(message),
          const SizedBox(height: 12),
          Text(body, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
      actions: <Widget>[
        AppButton(
          label: 'إلغاء',
          variant: AppButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        AppButton(
          label: actionLabel,
          icon: actionIcon,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}

/// Error shown when the database refuses a cash movement because the active
/// user has no eligible shift. The current form remains in place so it can be
/// retried after the user opens a shift.
class CashShiftRequiredBanner extends StatelessWidget {
  const CashShiftRequiredBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.error.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'لا يمكن تسجيل الحركة بدون وردية مفتوحة. افتح وردية ثم أعد المحاولة.',
              style: TextStyle(color: scheme.onErrorContainer),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                onPressed: () => context.pushNamed(AppRouter.cashRegisterName),
                icon: const Icon(Icons.play_arrow),
                label: const Text('افتح وردية'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Snack-bar variant for operations whose failure is reported outside a form.
void showShiftRequiredSnackBar(BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: const Text(
          'لا يمكن تسجيل الحركة بدون وردية مفتوحة. افتح وردية ثم أعد المحاولة.',
        ),
        action: SnackBarAction(
          label: 'افتح وردية',
          onPressed: () => context.pushNamed(AppRouter.cashRegisterName),
        ),
      ),
    );
}
