// lib/features/pos/data/held_cart_store.dart

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/entities/pos_cart.dart';
import '../domain/entities/pos_cart_line.dart';

/// السلة المعلّقة («تعليق الفاتورة») محفوظة على الجهاز.
///
/// قبل كده كانت في الذاكرة بس، فقفل التطبيق أو ريستارت التابلت كان بيضيّع
/// السلة اللي الكاشير علّقها وهو بيخدم عميل تاني. هنا بتتكتب JSON في
/// SharedPreferences، وبتترجع أول ما شاشة الكاشير تفتح.
///
/// مش مسودة بيع في القاعدة: مفيش صف ولا `client_uuid` ولا مخزون محجوز.
/// دي سلة محلية للكاشير، ولو اتلغت من الجهاز مفيش حاجة على السيرفر تتأثر.
abstract final class HeldCartStore {
  static const String _key = 'hesabi.pos.held_cart.v1';

  /// بترجّع السلة المعلّقة، أو `null` لو مفيش.
  ///
  /// أي محتوى تالف بيتمسح ويرجع `null`: السلة المعلّقة مش بيانات مالية،
  /// ورفض فتح الشاشة بسببها أسوأ من ضياعها.
  static Future<PosCart?> load() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) return null;
      final PosCart cart = _cartFromMap(decoded);
      return cart.isEmpty ? null : cart;
    } on Object {
      await prefs.remove(_key);
      return null;
    }
  }

  /// بتحفظ [cart]، أو بتمسح المحفوظ لو `null` أو سلة فاضية.
  static Future<void> save(PosCart? cart) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (cart == null || cart.isEmpty) {
      await prefs.remove(_key);
      return;
    }
    await prefs.setString(_key, jsonEncode(_cartToMap(cart)));
  }

  static Map<String, Object?> _cartToMap(PosCart cart) => <String, Object?>{
        'lines': <Object?>[
          for (final PosCartLine line in cart.lines) _lineToMap(line),
        ],
        'customer_id': cart.customerId,
        'customer_name': cart.customerName,
        'customer_balance': cart.customerBalance,
        'discount': cart.discount,
        'tax_amount': cart.taxAmount,
      };

  static Map<String, Object?> _lineToMap(PosCartLine line) => <String, Object?>{
        'product_id': line.productId,
        'product_name': line.productName,
        'unit_id': line.unitId,
        'unit_name': line.unitName,
        'conversion_factor': line.conversionFactor,
        'quantity': line.quantity,
        'unit_price': line.unitPrice,
        'min_selling_price': line.minSellingPrice,
        'max_selling_price': line.maxSellingPrice,
        'available_stock': line.availableStock,
        'notes': line.notes,
      };

  static PosCart _cartFromMap(Map<String, Object?> map) {
    final Object? rawLines = map['lines'];
    return PosCart(
      lines: <PosCartLine>[
        if (rawLines is List)
          for (final Object? row in rawLines)
            if (row is Map) _lineFromMap(row.cast<String, Object?>()),
      ],
      customerId: map['customer_id'] as String?,
      customerName: map['customer_name'] as String?,
      customerBalance: _num(map['customer_balance']),
      discount: _num(map['discount']),
      taxAmount: _num(map['tax_amount']),
    );
  }

  static PosCartLine _lineFromMap(Map<String, Object?> map) => PosCartLine(
        productId: map['product_id'] as String? ?? '',
        productName: map['product_name'] as String? ?? '',
        unitId: map['unit_id'] as String? ?? '',
        unitName: map['unit_name'] as String? ?? '',
        // معامل التحويل لو ضاع بيبقى 1، مش صفر: صفر بيخلي أي حساب كمية غلط.
        conversionFactor: _num(map['conversion_factor'], fallback: 1),
        quantity: _num(map['quantity']),
        unitPrice: _num(map['unit_price']),
        minSellingPrice: _numOrNull(map['min_selling_price']),
        maxSellingPrice: _numOrNull(map['max_selling_price']),
        availableStock: _numOrNull(map['available_stock']),
        notes: map['notes'] as String?,
      );

  static double _num(Object? value, {double fallback = 0}) =>
      value is num ? value.toDouble() : fallback;

  static double? _numOrNull(Object? value) =>
      value is num ? value.toDouble() : null;
}
