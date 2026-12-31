// lib/shared/printing/paper_size_resolver.dart

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/pos/data/services/pdf_receipt_builder.dart';
import '../../features/pos/data/services/pos_preferences.dart';

/// مقاس الورق اللي الجهاز مضبوط عليه، من مكان واحد.
///
/// إعدادات الطباعة بتكتب في `pos.paper_size`، ونقطة البيع والتقارير بتقرا منه.
/// باقي الشاشات (إيصال الشراء، مرتجع الشراء، مرتجع البيع، تقرير الوردية، كشف
/// الحساب) كانت بتفتح على 80 مم مكتوبة بالإيد أو بتسأل كل مرة، فالورق بيطلع
/// مش اللي المستخدم مختاره في الإعدادات.
///
/// الـfallback هو نفس fallback نقطة البيع: 80 مم.
/// خيارات مقاس الطباعة بترتيب يبدأ بالمقاس اللي المستخدم ضابطه في الإعدادات.
List<ReceiptPaperSize> paperSizeChoices(ReceiptPaperSize preferred) {
  return preferred == ReceiptPaperSize.a4
      ? const <ReceiptPaperSize>[ReceiptPaperSize.a4, ReceiptPaperSize.mm80]
      : const <ReceiptPaperSize>[ReceiptPaperSize.mm80, ReceiptPaperSize.a4];
}

/// نص خيار المقاس، وعليه علامة لو ده المقاس اللي في الإعدادات.
String paperSizeOptionLabel(ReceiptPaperSize size, ReceiptPaperSize preferred) {
  final String name = size == ReceiptPaperSize.a4
      ? 'A4 (تفصيلي)'
      : 'إيصال حراري 80 مم (ملخص)';
  return size == preferred ? '$name — الإعدادات' : name;
}

final Provider<ReceiptPaperSize> resolvedPaperSizeProvider =
    Provider<ReceiptPaperSize>((Ref ref) {
  return ref.watch(posPaperSizeProvider).valueOrNull ??
      PosPreferences.defaultPaperSize;
});

/// مقاس الإيصال اللي بيتطبع فعلاً على الجهاز ده.
///
/// على الويب مفيش طابعة مربوطة بالتطبيق، والإيصال بيتسلّم مستند ٨٠ مم
/// للمتصفح (يطبعه أو ينزّله). فجهاز متسجّل عليه A4 مايخلّيش طباعة الإيصال
/// تطلع A4 من غير ما حد يطلب: A4 بيفضل اختيار صريح من ديالوج الطباعة.
ReceiptPaperSize resolvedReceiptSize(WidgetRef ref) {
  final ReceiptPaperSize stored = ref.read(resolvedPaperSizeProvider);
  if (kIsWeb && stored == ReceiptPaperSize.a4) {
    return ReceiptPaperSize.mm80;
  }
  return stored;
}
