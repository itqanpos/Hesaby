// lib/features/purchases/presentation/state/scan_draft_apply.dart
//
// تحويل مسودة القراءة لسلة فاتورة شراء.
//
// منطق نقي ومفصول عن الواجهة عشان يتستر: مطابقة المورد بالاسم، وتحويل كل
// سطر لسطر سلة بوحدته الأساسية. أي سطر منتجه مش موجود في الكتالوج بيتعدّ
// ويتخطى — مش بنخترع منتج ولا بنسقط السطر في صمت.

import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../../../suppliers/domain/entities/supplier.dart';
import 'purchase_cart_notifier.dart';
import '../pages/purchase_scan_draft_page.dart';

/// نتيجة التطبيق — للعرض بس، الحقيقة في السلة.
class ScanDraftApplyResult {
  const ScanDraftApplyResult({
    required this.addedLines,
    required this.skippedLines,
    required this.supplierMatched,
  });

  final int addedLines;
  final int skippedLines;
  final bool supplierMatched;
}

/// تطبيع اسم للمقارنة: همزات/تاء مربوطة/تشكيل/مسافات.
String _normalize(String value) {
  final StringBuffer out = StringBuffer();
  for (final int rune in value.runes) {
    final String ch = String.fromCharCode(rune);
    if (ch == 'أ' || ch == 'إ' || ch == 'آ' || ch == 'ٱ') {
      out.write('ا');
    } else if (ch == 'ى') {
      out.write('ي');
    } else if (ch == 'ة') {
      out.write('ه');
    } else if (ch == 'ـ') {
      // تطويل — بيتشال.
    } else if (rune >= 0x064B && rune <= 0x0652) {
      // تشكيل — بيتشال.
    } else {
      out.write(ch.toLowerCase());
    }
  }
  return out.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// أقرب مورد لاسم مقروء من الفاتورة.
///
/// الترتيب: تطابق كامل بعد التطبيع، وبعده احتواء في أي اتجاه. الاحتواء
/// مقصود: الفواتير المطبوعة بتكتب «النيل للتجارة» والمورد مسجّل
/// «شركة النيل للتجارة». لو مفيش ولا واحد بنرجع `null` ونسيب الخانة للمستخدم.
Supplier? matchSupplierByName(List<Supplier> suppliers, String scannedName) {
  final String needle = _normalize(scannedName);
  if (needle.isEmpty) return null;

  for (final Supplier supplier in suppliers) {
    if (_normalize(supplier.name) == needle) return supplier;
  }
  for (final Supplier supplier in suppliers) {
    final String name = _normalize(supplier.name);
    if (name.isEmpty) continue;
    if (name.contains(needle) || needle.contains(name)) return supplier;
  }
  return null;
}

/// يملّي السلة من المسودة. بيرجّع اللي اتضاف واللي اتخطى.
ScanDraftApplyResult applyScanDraftToCart({
  required PurchaseCartNotifier cart,
  required ScannedPurchaseDraft draft,
  required List<Product> catalog,
  required List<Unit> units,
  required List<Supplier> suppliers,
}) {
  final Supplier? supplier = matchSupplierByName(suppliers, draft.supplierName);
  if (supplier != null) {
    cart.setSupplier(id: supplier.id, name: supplier.name);
  }

  final String? invoiceNumber = draft.invoiceNumber;
  if (invoiceNumber != null && invoiceNumber.trim().isNotEmpty) {
    cart.setInvoiceNumber(invoiceNumber.trim());
  }

  cart.setPurchaseDate(draft.date);

  final Map<String, Product> byId = <String, Product>{
    for (final Product product in catalog) product.id: product,
  };
  final Map<String, Unit> unitById = <String, Unit>{
    for (final Unit unit in units) unit.id: unit,
  };

  int added = 0;
  int skipped = 0;

  for (final ScannedDraftLine line in draft.lines) {
    final Product? product = byId[line.productId];
    final Unit? unit = product == null ? null : unitById[product.defaultUnitId];
    if (product == null || unit == null || line.quantity <= 0) {
      skipped++;
      continue;
    }
    cart.addProduct(
      product: product,
      unit: unit,
      quantity: line.quantity,
      unitCost: line.unitCost,
      conversionFactor: 1,
    );
    added++;
  }

  return ScanDraftApplyResult(
    addedLines: added,
    skippedLines: skipped,
    supplierMatched: supplier != null,
  );
}
