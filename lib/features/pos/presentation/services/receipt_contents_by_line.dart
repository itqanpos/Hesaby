// lib/features/pos/presentation/services/receipt_contents_by_line.dart
//
// سطر «داخل الكرتونة» على إيصال ما بعد البيع.
//
// المصدر هو صفوف `sale_item_components` المحفوظة مع الفاتورة، مش سطر السلة:
// السلة ممكن تكون اتغيّرت بعد الحفظ، والورق لازم يطابق اللي اتخصم من المخزون.
// التنسيق نفسه اللي إعادة الطباعة بتستخدمه ([receiptContentsEntry])، فالإيصال
// والريبريس بيطلعوا بنفس النص بالحرف.

import '../../../sales/domain/entities/sale_entities.dart';
import '../../../sales/presentation/services/sale_print_actions.dart';
import '../../domain/entities/pos_cart_line.dart';

/// مفتاح السطر في خريطة المحتويات: نفس (الصنف، الوحدة) اللي بيتباع بيه.
String receiptLineKey(String productId, String unitId) => '$productId::$unitId';

/// محتويات كل سطر كرتونة على فاتورة محفوظة.
///
/// سطر مش كرتونة مالوش مدخل في الخريطة، فمفيش سطر فاضي يطلع تحته.
Map<String, String> contentsByLineFromSaleItems({
  required List<SaleItem> items,
  required Map<String, String> productNames,
  required Map<String, String> unitNames,
}) {
  final Map<String, String> out = <String, String>{};
  for (final SaleItem item in items) {
    if (item.components.isEmpty) continue;
    final String text = item.components
        .map((SaleItemComponent component) =>
            receiptContentsEntry(component, productNames, unitNames))
        .join(' · ');
    if (text.trim().isEmpty) continue;
    out[receiptLineKey(item.productId, item.unitId)] = text;
  }
  return out;
}

/// نفس النص لسلة لسه ما اتحفظتش (البيع الأوفلاين): المكوّنات في السلة نفسها،
/// وفيها الاسم والوحدة، فمفيش داعي نقرا من السيرفر.
Map<String, String> contentsByLineFromCart(List<PosCartLine> lines) {
  final Map<String, String> out = <String, String>{};
  for (final PosCartLine line in lines) {
    if (line.components.isEmpty) continue;
    final String text = line.components
        .map((PosCartComponent component) => receiptContentsEntry(
              SaleItemComponent(
                productId: component.productId,
                unitId: component.unitId,
                quantity: component.quantity,
              ),
              <String, String>{component.productId: component.productName},
              <String, String>{component.unitId: component.unitName},
            ))
        .join(' · ');
    if (text.trim().isEmpty) continue;
    out[receiptLineKey(line.productId, line.unitId)] = text;
  }
  return out;
}
