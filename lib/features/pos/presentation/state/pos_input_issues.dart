// lib/features/pos/presentation/state/pos_input_issues.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A cart line whose visible price or quantity cannot be read.
///
/// The cart itself keeps the last value that was accepted, so without this the
/// screen could show `1,250.00` in the price box while the invoice is built
/// from `850`. The key is the cart line key, the value is the message the
/// cashier sees under the field.
final StateProvider<Map<String, String>> posLineInputIssuesProvider =
    StateProvider<Map<String, String>>((Ref ref) => const <String, String>{});

/// The reason payment cannot start, or null when every visible field is valid.
///
/// Kept as a plain function so the gate can be tested without the payment
/// dialog, and so the pay button and the keyboard shortcut cannot drift apart:
/// both go through [PosPaymentGate].
String? paymentBlockedReason(Map<String, String> issues) {
  if (issues.isEmpty) return null;
  if (issues.length == 1) {
    return 'فيه خانة فيها رقم مش مقروء — صلّحها الأول قبل الدفع.';
  }
  return 'فيه ${issues.length} خانات فيها أرقام مش مقروءة — صلّحها الأول قبل الدفع.';
}

/// Refuses to start a payment while any visible field holds a value the cart
/// could not read.
abstract final class PosPaymentGate {
  /// Unfocuses the focused field first, so the value the cashier just typed is
  /// committed or refused before the check runs — tapping Pay without pressing
  /// done must not skip the check.
  static Future<String?> blockedReason({
    required void Function() unfocus,
    required Map<String, String> Function() readIssues,
  }) async {
    unfocus();
    // The refusal happens in the field's focus listener; give it the frame it
    // needs before reading the issues.
    await Future<void>.delayed(Duration.zero);
    return paymentBlockedReason(readIssues());
  }
}
