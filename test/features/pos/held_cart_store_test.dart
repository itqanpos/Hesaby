// test/features/pos/held_cart_store_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/data/held_cart_store.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// «تعليق الفاتورة» بقى على الجهاز: السلة لازم ترجع زي ما هي بعد قفل
/// التطبيق، وإلا الكاشير بيفقد الشغل اللي علّقه.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const PosCartLine line = PosCartLine(
    productId: 'p1',
    productName: 'أرز مصري 1 كجم',
    unitId: 'u1',
    unitName: 'كجم',
    conversionFactor: 1,
    quantity: 2,
    unitPrice: 50,
    minSellingPrice: 40,
    maxSellingPrice: 60,
    availableStock: 49,
    notes: 'بدون كيس',
  );

  test('السلة المعلّقة ترجع بكل تفاصيلها', () async {
    await HeldCartStore.save(
      const PosCart(
        lines: <PosCartLine>[line],
        customerId: 'c1',
        customerName: 'أحمد',
        customerBalance: 120,
        discount: 5,
        taxAmount: 3,
      ),
    );

    final PosCart? cart = await HeldCartStore.load();

    expect(cart, isNotNull);
    expect(cart!.customerId, 'c1');
    expect(cart.customerName, 'أحمد');
    expect(cart.customerBalance, 120);
    expect(cart.discount, 5);
    expect(cart.taxAmount, 3);
    expect(cart.lines, hasLength(1));

    final PosCartLine restored = cart.lines.single;
    expect(restored.productId, 'p1');
    expect(restored.productName, 'أرز مصري 1 كجم');
    expect(restored.unitName, 'كجم');
    expect(restored.conversionFactor, 1);
    expect(restored.quantity, 2);
    expect(restored.unitPrice, 50);
    expect(restored.minSellingPrice, 40);
    expect(restored.maxSellingPrice, 60);
    expect(restored.availableStock, 49);
    expect(restored.notes, 'بدون كيس');
  });

  test('مفيش سلة معلّقة = null', () async {
    expect(await HeldCartStore.load(), isNull);
  });

  test('حفظ null بيمسح السلة المعلّقة', () async {
    await HeldCartStore.save(const PosCart(lines: <PosCartLine>[line]));
    expect(await HeldCartStore.load(), isNotNull);

    await HeldCartStore.save(null);

    expect(await HeldCartStore.load(), isNull);
  });

  test('سلة فاضية متتحفظش', () async {
    await HeldCartStore.save(const PosCart());

    expect(await HeldCartStore.load(), isNull);
  });

  test('محتوى تالف بيتمسح ويرجع null بدل ما يوقف الشاشة', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'hesabi.pos.held_cart.v1': 'not json at all',
    });

    expect(await HeldCartStore.load(), isNull);
  });
}
