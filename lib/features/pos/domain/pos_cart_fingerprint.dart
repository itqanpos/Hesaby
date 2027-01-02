// lib/features/pos/domain/pos_cart_fingerprint.dart

import 'entities/pos_cart.dart';
import 'entities/pos_cart_line.dart';

/// بصمة السلة: نص ثابت بيميّز سلة عن التانية.
///
/// ليه: مفتاح تكرار البيعة (`client_uuid`) لازم يفضل هو هو لو الكاشير أعاد
/// **نفس** السلة بعد فشل — حتى لو التطبيق اتقفل والسلة ضاعت من الذاكرة.
/// البصمة هي اللي بتقول «دي نفس السلة» من غير ما نحتاج نحفظ السلة نفسها.
///
/// بتتغيّر لو أي حاجة مؤثرة في الفاتورة اتغيّرت: صنف، وحدة، كمية، سعر، عميل،
/// خصم، أو ضريبة. وساعتها مفتاح جديد **صح**: دي بيعة تانية.
String posCartFingerprint(PosCart cart) {
  final List<String> parts = <String>[
    for (final PosCartLine line in cart.lines) _linePart(line),
  ];
  // الترتيب مش جزء من البيعة: نفس الأصناف بترتيب مختلف = نفس السلة.
  parts.sort();
  return <String>[
    parts.join('|'),
    'c=${cart.customerId ?? ''}',
    'd=${_money(cart.discount)}',
    't=${_money(cart.taxAmount)}',
  ].join(';');
}

String _linePart(PosCartLine line) => <String>[
      line.productId,
      line.unitId,
      _qty(line.quantity),
      _money(line.unitPrice),
    ].join('::');

/// الكمية والسعر بأرقام ثابتة الشكل: `2` و`2.0` نفس الحاجة، و`100.50`
/// و`100.5` كمان — وإلا نفس السلة تطلع ببصمتين.
String _qty(double value) => value.toStringAsFixed(4);

String _money(double value) => value.toStringAsFixed(4);
