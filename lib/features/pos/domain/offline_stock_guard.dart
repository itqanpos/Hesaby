// lib/features/pos/domain/offline_stock_guard.dart
//
// ممنوع البيع أكتر من الموجود — أوفلاين كمان.
//
// قرار محمد (١ يناير): التطبيق يبيع الموجود بس، و«المتاح» = الرصيد المخزّن
// على الجهاز **ناقص** الكميات اللي في فواتير لسه في الطابور. من غير الطرح ده،
// بيعتين ورا بعض والنت مقطوع بيعدّوا الرصيد، وواحدة منهم بتترفض على السيرفر
// بعد ما الفلوس اتقبضت والورق طلع.
//
// الرصيد اللي على الجهاز بالوحدة الأساسية (قطعة)، وسطر السلة ممكن يكون
// بالكرتونة، فالمحجوز بيتحسب بالوحدة الأساسية: `base_quantity` في حمولة
// الطابور. العمليات القديمة اللي اتحفظت قبل ما الحقل ده يتضاف بترجع لـ
// `quantity` (معامل ١) — تقدير متحفظ مش تقدير خطأ.

import '../../../core/network/pending_operation.dart';
import 'pos_available_label.dart';

/// الكميات المحجوزة في طابور البيع لكل منتج، بالوحدة الأساسية.
///
/// بتقرا البيع بس (المرتجعات والتحصيل مش بيمسكوا مخزون)، ولنفس الشركة.
Map<String, double> reservedByProduct(
  List<PendingOperation> operations, {
  required String companyId,
}) {
  final Map<String, double> reserved = <String, double>{};
  for (final PendingOperation op in operations) {
    if (op.type != PendingOperationType.sale) continue;
    if (op.companyId != companyId) continue;

    final Object? items = op.payload['items'];
    if (items is! List) continue;
    for (final Object? raw in items) {
      if (raw is! Map) continue;
      final String? productId = _text(raw['product_id']);
      if (productId == null) continue;

      // الكمية بالوحدة الأساسية لو الحقل موجود، وإلا الكمية زي ما هي.
      final double base = _num(raw['base_quantity']);
      final double quantity =
          base > 0 ? base : _num(raw['quantity']);
      if (quantity <= 0) continue;

      reserved[productId] = (reserved[productId] ?? 0) + quantity;
    }
  }
  return reserved;
}

/// المتاح للبيع: رصيد الجهاز ناقص المحجوز، وما ينزلش تحت الصفر.
///
/// `null` معناها الرصيد مش معروف (مش متزامن ولا متكاش) — وده **مش** صفر:
/// الشاشة بتتعامل مع الحالتين مختلف.
double? availableForSale({
  required double? onHand,
  required double reserved,
}) {
  if (onHand == null) return null;
  final double left = onHand - reserved;
  return left > 0 ? left : 0;
}

/// جملة الكاشير: المتاح قد إيه، وفيه كام محجوز في الطابور.
///
/// مثال: «المتاح 2 كرتونة (24 من الوحدة الأساسية) — فيه فاتورة معلّقة بـ12».
/// من غير الجزء التاني، الرقم بيبان ناقص من غير سبب والكاشير يفتكر المخزون
/// غلط.
String availableWithQueueLabel({
  required double available,
  required double reserved,
  required double conversionFactor,
  required String unitName,
}) {
  final String amount = availableLabel(
    available: available,
    conversionFactor: conversionFactor,
    unitName: unitName,
  );
  if (reserved <= 0) return 'المتاح $amount';
  return 'المتاح $amount — فيه فاتورة معلّقة بـ${_qty(reserved)}';
}

double _num(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

String? _text(Object? value) {
  if (value is String) {
    final String clean = value.trim();
    return clean.isEmpty ? null : clean;
  }
  return null;
}

String _qty(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toStringAsFixed(2);
}

/// الكمية بالوحدة الأساسية من سطر سلة: كمية السطر × معامل التحويل.
///
/// المعامل الصفر أو السالب بيتعامل كـ1: سطر مش متعرّف وحدته أحسن ما يتحول
/// لصفر ويحجزش حاجة (الحجز بيبقى ناقص، والحارس على السيرفر بيمسك الباقي).
double baseQuantityOf({required double quantity, required double factor}) =>
    quantity * (factor <= 0 ? 1 : factor);
