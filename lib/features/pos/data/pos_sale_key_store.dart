// lib/features/pos/data/pos_sale_key_store.dart
//
// مفتاح البيعة اللي في الطريق، على الجهاز.
//
// المشكلة اللي بيحلها: `client_uuid` كان بيعيش في ذاكرة ديالوج الدفع بس. لو
// السيرفر كمّت البيعة والرد ضاع (شبكة قطعت، أو الأندرويد قتل التطبيق)،
// الكاشير يفتح من جديد ويعيد نفس الأصناف — والمفتاح الجديد معناه فاتورة
// تانية لنفس البيعة. القيد الفريد على `sales(company_id, client_uuid)` مابيمنعش
// ده لأنه بيحمي **المفتاح**، والمفتاح اتغيّر.
//
// الحل: المفتاح بيتحفظ على الجهاز مع **بصمة السلة**. أول ما الكاشير يحاول
// يدفع تاني:
// * نفس البصمة → نفس المفتاح → السيرفر يرجّع الفاتورة اللي اتكتبت أصلاً.
// * بصمة مختلفة (غيّر صنف أو كمية أو عميل) → مفتاح جديد، وده صح: دي بيعة تانية.
//
// بيتشال بعد ما البيعة تنجح (اتأكدت أو دخلت الطابور) عشان ما يتلزقش ببيعة
// تالية.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// مفتاح محفوظ + بصمة السلة اللي اتولد عشانها.
class PosSaleKey {
  const PosSaleKey({required this.clientUuid, required this.fingerprint});

  final String clientUuid;
  final String fingerprint;
}

abstract final class PosSaleKeyStore {
  static const String _key = 'hesabi.pos.sale_key.v1';

  /// المفتاح المحفوظ، أو `null` لو مفيش.
  ///
  /// محتوى تالف بيتمسح ويرجّع `null`: مفتاح مش مقروء مايوقفش بيع، والسيرفر
  /// لسه عنده القيد الفريد على أي مفتاح جديد.
  static Future<PosSaleKey?> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final Object? uuid = decoded['client_uuid'];
      final Object? fingerprint = decoded['fingerprint'];
      if (uuid is! String || uuid.isEmpty) return null;
      if (fingerprint is! String) return null;
      return PosSaleKey(clientUuid: uuid, fingerprint: fingerprint);
    } on Object {
      await prefs.remove(_key);
      return null;
    }
  }

  static Future<void> save(PosSaleKey key) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(<String, Object?>{
        'client_uuid': key.clientUuid,
        'fingerprint': key.fingerprint,
      }),
    );
  }

  /// بيتنادى بعد ما البيعة تنجح أو تدخل الطابور.
  static Future<void> clear() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
