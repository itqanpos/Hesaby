// lib/features/pos/presentation/state/pos_keypad_state.dart
//
// الحالة اللي بتربط خانة رقمية في السلة بلوحة الأرقام الجانبية على الديسكتوب
// (اتجاه «ب» المعتمد ٢٦ ديسمبر: لوحة على الجنب بعرض ٣٠٠، السلة تفضل ٤ صفوف،
// وبيان الدفع ظاهر كامل، مفيش شريط سفلي).
//
// الخانة اللي عليها فوكس بتسجّل نفسها هنا، واللوحة بتقرا الرقم من الكونترولر
// بتاعها وتكتب فيه على طول — يعني مفيش نسخة تانية من الرقم بين اللوحة والخانة.

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// الخانة الرقمية المفتوحة دلوقتي في لوحة الأرقام.
class PosKeypadTarget {
  PosKeypadTarget({
    required this.label,
    required this.productName,
    required this.unitName,
    required this.controller,
    required this.onCommit,
    required this.onClose,
    this.allowDecimal = true,
  });

  /// اسم الخانة زي ما بيتكتب فوق الرقم: «الكمية» أو «السعر».
  final String label;

  /// سطر الصنف اللي الخانة دي بتخصّه — عشان الكاشير يعرف هو بيعدّل إيه.
  final String productName;
  final String unitName;

  /// نفس الكونترولر اللي جوه الخانة في السلة.
  final TextEditingController controller;

  /// «إدخال»: بيحفظ الرقم في السلة.
  final VoidCallback onCommit;

  /// «قفل»: بيقفل اللوحة من غير ما يغيّر حاجة.
  final VoidCallback onClose;

  /// خانة السعر ممكن تكون بكسر، والكمية كذلك — بس الفاصلة بتتقبل مرة واحدة.
  final bool allowDecimal;

  /// أول ضغطة بعد ما اللوحة تفتح بتبدأ رقم جديد بدل ما تتضاف على القديم:
  /// الخانة بتفتح بـ«12»، والكاشير بيكتب «36» عشان يغيّرها — لو اتضافت
  /// كانت هتبقى 1236.
  bool replaceOnNextKey = true;
}

/// `null` = اللوحة مقفولة ومفيش خانة مختارة.
final StateProvider<PosKeypadTarget?> posKeypadProvider =
    StateProvider<PosKeypadTarget?>((Ref ref) => null);

/// الجهاز بيتلمس دلوقتي ولا بماوس/تراك باد؟
///
/// محمد طلب (٢٩ ديسمبر): لوحة الأرقام تظهر على أجهزة اللمس بس — «لو الشاشة
/// كبيرة وفيها تاتش يظهر، ولو ويندوز بماوس وكيبورد عادي يختفي». المقاس لوحده
/// مش دليل، فالقرار بيتاخد من نوع المؤشر اللي الكاشير بيشتغل بيه فعلاً:
/// لمسة (إصبع/قلم) = تاتش، وماوس/تراك باد = لأ.
///
/// أول لمسة على جهاز تاتش بتتحسب قبل ما الخانة تاخد الفوكس، فاللوحة بتفتح في
/// نفس الضغطة. وعلى جهاز بماوس الحالة بتفضل false ومفيش لوحة.
final StateProvider<bool> posTouchInputProvider = StateProvider<bool>((Ref ref) => false);

/// بيلقط نوع المؤشر على شاشة نقطة البيع الديسكتوب وبيحدّث [posTouchInputProvider]
/// لما النوع يتغيّر بس — مش مع كل حركة.
class PosTouchInputScope extends ConsumerWidget {
  const PosTouchInputScope({super.key, required this.child});

  final Widget child;

  static bool isTouchKind(PointerDeviceKind kind) =>
      kind == PointerDeviceKind.touch ||
      kind == PointerDeviceKind.stylus ||
      kind == PointerDeviceKind.invertedStylus;

  static bool isMouseKind(PointerDeviceKind kind) =>
      kind == PointerDeviceKind.mouse || kind == PointerDeviceKind.trackpad;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (PointerDownEvent event) {
        final bool touch = isTouchKind(event.kind);
        if (!touch && !isMouseKind(event.kind)) return;
        final StateController<bool> notifier = ref.read(posTouchInputProvider.notifier);
        if (notifier.state != touch) notifier.state = touch;
      },
      child: child,
    );
  }
}
