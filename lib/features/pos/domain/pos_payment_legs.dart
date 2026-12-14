// lib/features/pos/domain/pos_payment_legs.dart

/// رجل دفع كما كتبها الكاشير في الشاشة.
class PosPaymentInput {
  const PosPaymentInput({required this.method, required this.amount});

  final String method;
  final double amount;
}

/// بيوزّع المبلغ اللي بيتحصل على طرق الدفع بالترتيب اللي الكاشير كتبه.
///
/// القاعدة: كل رجل بتاخد اللي مكتوب فيها، وآخر رجل بتاخد الباقي لحد
/// [appliedToSale] — نفس اللي الشاشة بتعرضه. النتيجة بالشكل اللي الـRPC
/// بياخده في `p_payments` / `p_payload->'payments'`:
/// `[{amount, payment_method, shift_id?}]`.
///
/// الرجل اللي مبلغها صفر أو أقل بتتشال: `sale_payments` بيرفض `amount <= 0`،
/// ورجل بصفر معناها «مفيش دفع» مش طريقة دفع.
List<Map<String, Object?>> buildPosPaymentLegs({
  required List<PosPaymentInput> entries,
  required double appliedToSale,
  String? cashShiftId,
}) {
  final List<Map<String, Object?>> legs = <Map<String, Object?>>[];
  double remaining = appliedToSale;
  for (final PosPaymentInput entry in entries) {
    if (remaining <= 0) break;
    final double amount = entry.amount < remaining ? entry.amount : remaining;
    if (amount <= 0) continue;
    legs.add(<String, Object?>{
      'amount': amount,
      'payment_method': entry.method,
      if (entry.method == 'cash' && cashShiftId != null)
        'shift_id': cashShiftId,
    });
    remaining -= amount;
  }
  return legs;
}
