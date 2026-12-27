import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/esc_pos_receipt_builder.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';
import 'package:hesabi/features/pos/presentation/services/receipt_contents_by_line.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';

/// «داخل الكرتونة» على إيصال ما بعد البيع.
///
/// الريبريس كان بيطبع السطر ده من `sale_item_components`، وإيصال الكاشير بعد
/// البيع كان بيبني السطور من السلة من غير `contentsLabel` — فالسطر كان بيختفي
/// من الورق. الاختبارات دي بتقفل المصدر: خريطة المحتويات بتتبني من صفوف
/// الفاتورة المحفوظة، والسطر العادي مالوش مدخل فيها.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  SaleItem item({
    required String id,
    required String productId,
    required String unitId,
    List<SaleItemComponent> components = const <SaleItemComponent>[],
  }) =>
      SaleItem(
        id: id,
        companyId: 'c1',
        saleId: 's1',
        productId: productId,
        unitId: unitId,
        quantity: 1,
        unitPrice: 300,
        lineTotal: 300,
        createdAt: DateTime(2026, 12, 27),
        updatedAt: DateTime(2026, 12, 27),
        components: components,
      );

  const Map<String, String> productNames = <String, String>{
    'p-rice': 'أرز مصري',
    'p-tea': 'شاي العروسة',
    'p-carton': 'كرتونة مشكل',
    'p-sugar': 'سكر بلدي',
  };
  const Map<String, String> unitNames = <String, String>{
    'u-bag': 'كيس',
    'u-box': 'علبة',
    'u-carton': 'كرتونة',
  };

  test('فاتورة فيها بند كرتونة وبند عادي: سطر المحتويات للكرتونة بس', () {
    final Map<String, String> map = contentsByLineFromSaleItems(
      items: <SaleItem>[
        item(
          id: 'i1',
          productId: 'p-carton',
          unitId: 'u-carton',
          components: const <SaleItemComponent>[
            SaleItemComponent(productId: 'p-rice', unitId: 'u-bag', quantity: 1),
            SaleItemComponent(productId: 'p-tea', unitId: 'u-box', quantity: 2),
          ],
        ),
        item(id: 'i2', productId: 'p-sugar', unitId: 'u-bag'),
      ],
      productNames: productNames,
      unitNames: unitNames,
    );

    expect(map, hasLength(1));
    expect(
      map[receiptLineKey('p-carton', 'u-carton')],
      '1 كيس أرز مصري · 2 علبة شاي العروسة',
    );
    expect(map.containsKey(receiptLineKey('p-sugar', 'u-bag')), isFalse,
        reason: 'البند العادي مالوش سطر محتويات');
  });

  test('فاتورة من غير كرتونة: الخريطة فاضية', () {
    final Map<String, String> map = contentsByLineFromSaleItems(
      items: <SaleItem>[
        item(id: 'i1', productId: 'p-sugar', unitId: 'u-bag'),
        item(id: 'i2', productId: 'p-rice', unitId: 'u-bag'),
      ],
      productNames: productNames,
      unitNames: unitNames,
    );

    expect(map, isEmpty);
  });

  test('البيع الأوفلاين: المحتويات من مكوّنات السلة بنفس النص', () {
    final List<PosCartLine> lines = <PosCartLine>[
      PosCartLine(
        productId: 'p-carton',
        productName: 'كرتونة مشكل',
        unitId: 'u-carton',
        unitName: 'كرتونة',
        conversionFactor: 1,
        quantity: 1,
        unitPrice: 300,
        components: const <PosCartComponent>[
          PosCartComponent(
            productId: 'p-rice',
            productName: 'أرز مصري',
            unitId: 'u-bag',
            unitName: 'كيس',
            conversionFactor: 1,
            quantity: 1,
            unitPrice: 100,
          ),
          PosCartComponent(
            productId: 'p-tea',
            productName: 'شاي العروسة',
            unitId: 'u-box',
            unitName: 'علبة',
            conversionFactor: 1,
            quantity: 2,
            unitPrice: 100,
          ),
        ],
      ),
      PosCartLine(
        productId: 'p-sugar',
        productName: 'سكر بلدي',
        unitId: 'u-bag',
        unitName: 'كيس',
        conversionFactor: 1,
        quantity: 3,
        unitPrice: 20,
      ),
    ];

    final Map<String, String> map = contentsByLineFromCart(lines);

    expect(map, hasLength(1));
    expect(
      map[receiptLineKey('p-carton', 'u-carton')],
      '1 كيس أرز مصري · 2 علبة شاي العروسة',
    );
  });

  test('الإيصال الحراري بيطبع سطر الكرتونة ويسيب البند العادي من غيره', () async {
    Receipt build(Map<String, String> contents) => Receipt(
          saleId: 's1',
          invoiceNumber: 'INV-1',
          dateTime: DateTime(2026, 12, 27, 10, 30),
          companyName: 'شركة محمد',
          branchName: 'الفرع الرئيسي',
          lines: <ReceiptLine>[
            ReceiptLine(
              productName: 'كرتونة مشكل',
              unitName: 'كرتونة',
              quantity: 1,
              unitPrice: 300,
              lineTotal: 300,
              contentsLabel: contents[receiptLineKey('p-carton', 'u-carton')],
            ),
            ReceiptLine(
              productName: 'سكر بلدي',
              unitName: 'كيس',
              quantity: 3,
              unitPrice: 20,
              lineTotal: 60,
              contentsLabel: contents[receiptLineKey('p-sugar', 'u-bag')],
            ),
          ],
          subtotal: 360,
          discount: 0,
          taxAmount: 0,
          total: 360,
          paidAmount: 360,
          payments: const <ReceiptPayment>[
            ReceiptPayment(method: 'cash', amount: 360),
          ],
          showCurrencySymbol: false,
          showQrOnPrint: false,
        );

    final Map<String, String> withContents = contentsByLineFromSaleItems(
      items: <SaleItem>[
        item(
          id: 'i1',
          productId: 'p-carton',
          unitId: 'u-carton',
          components: const <SaleItemComponent>[
            SaleItemComponent(productId: 'p-rice', unitId: 'u-bag', quantity: 1),
            SaleItemComponent(productId: 'p-tea', unitId: 'u-box', quantity: 2),
          ],
        ),
        item(id: 'i2', productId: 'p-sugar', unitId: 'u-bag'),
      ],
      productNames: productNames,
      unitNames: unitNames,
    );

    Future<int> height(Map<String, String> contents) async {
      final ui.Image image = await EscPosReceiptBuilder.renderToImage(
        receipt: build(contents),
        paperWidthDots: EscPosReceiptBuilder.widthMm80,
        fontScale: 1.3,
      );
      final int value = image.height;
      image.dispose();
      return value;
    }

    final int bare = await height(const <String, String>{});
    final int printed = await height(withContents);

    expect(printed, greaterThan(bare), reason: 'سطر المحتويات مش بيترسم');
  });
}
