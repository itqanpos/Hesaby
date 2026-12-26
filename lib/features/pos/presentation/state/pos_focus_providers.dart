// lib/features/pos/presentation/state/pos_focus_providers.dart

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared [FocusNode] for the POS search field.
///
/// Exposed as a provider so keyboard-shortcut handlers at the page level
/// can request focus on the search field without the field having to
/// listen for global keyboard events itself.
///
/// The node is created once per container and disposed with the container.
final Provider<FocusNode> posSearchFocusNodeProvider =
    Provider<FocusNode>((ref) {
  final FocusNode node = FocusNode(debugLabel: 'pos-search-field');
  ref.onDispose(node.dispose);
  return node;
});

/// بيرجّع التركيز لخانة البحث بعد إضافة صنف، عشان أول حرف من الصنف اللي بعده
/// يدخل على طول.
///
/// **مايخطفش التركيز** لو الكاشير بيكتب في خانة تانية في السلة (كمية أو سعر):
/// خانات السلة بتتعلّم بـ`pos-cart-input` في الـdebugLabel، والكتابة اللي في
/// إيده أهم من إرجاع التركيز.
void requestPosSearchFocus(WidgetRef ref) {
  if (isTypingInCartInput(FocusManager.instance.primaryFocus)) return;
  ref.read(posSearchFocusNodeProvider).requestFocus();
}

/// هل التركيز الحالي جوه خانة في سطر السلة (كمية أو سعر)؟
///
/// خانات السلة بتتعلّم بـ`pos-cart-input` في الـdebugLabel، والدالة دي بتقرا
/// العلامة — عشان إرجاع التركيز لخانة البحث ما يخطفش الكتابة من إيد الكاشير.
@visibleForTesting
bool isTypingInCartInput(FocusNode? node) =>
    (node?.debugLabel ?? '').startsWith('pos-cart-input');
