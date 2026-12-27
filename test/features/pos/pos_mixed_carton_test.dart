// اختبارات «الكرتونة المشكّلة» في نقطة البيع:
//  * كل كرتونة سطر مستقل — مفيش دمج حتى لو نفس الصنف والوحدة.
//  * المكوّنات بتوصل للبند اللي بيتبعت للقاعدة.
//  * تكلفة المكوّنات هي مجموع (تكلفة الوحدة × الكمية).

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';

List<PosCartComponent> _components({double sugar = 2}) => <PosCartComponent>[
      PosCartComponent(
        productId: 'sugar',
        productName: 'سكر بلدي',
        unitId: 'u1',
        unitName: 'كيلو',
        conversionFactor: 1,
        quantity: sugar,
        unitPrice: 24,
        unitCost: 20,
      ),
      const PosCartComponent(
        productId: 'rice',
        productName: 'أرز مصري',
        unitId: 'u1',
        unitName: 'كيس',
        conversionFactor: 1,
        quantity: 1,
        unitPrice: 30,
        unitCost: 24,
      ),
    ];

void main() {
  late ProviderContainer container;
  late PosCartNotifier notifier;

  setUp(() {
    container = ProviderContainer();
    notifier = container.read(posCartProvider.notifier);
  });

  tearDown(() => container.dispose());

  test('كرتونتين بتركيبتين مختلفتين = سطرين مش سطر واحد', () {
    notifier.addLine(
      productId: 'carton',
      productName: 'كرتونة مشكّلة',
      unitId: 'carton-unit',
      unitName: 'كرتونة',
      conversionFactor: 1,
      quantity: 1,
      unitPrice: 150,
      components: _components(),
    );
    notifier.addLine(
      productId: 'carton',
      productName: 'كرتونة مشكّلة',
      unitId: 'carton-unit',
      unitName: 'كرتونة',
      conversionFactor: 1,
      quantity: 1,
      unitPrice: 130,
      components: _components(sugar: 1),
    );

    expect(notifier.state.lines.length, 2);
    expect(notifier.state.lines[0].isMixedCarton, isTrue);
    expect(notifier.state.lines[1].isMixedCarton, isTrue);
    expect(notifier.state.lines[0].unitPrice, 150);
    expect(notifier.state.lines[1].unitPrice, 130);
  });

  test('صنف عادي لسه بيتدمج زي الأول', () {
    notifier.addLine(
      productId: 'p1',
      productName: 'سكر',
      unitId: 'u1',
      unitName: 'كيلو',
      conversionFactor: 1,
      quantity: 1,
      unitPrice: 24,
    );
    notifier.addLine(
      productId: 'p1',
      productName: 'سكر',
      unitId: 'u1',
      unitName: 'كيلو',
      conversionFactor: 1,
      quantity: 2,
      unitPrice: 24,
    );

    expect(notifier.state.lines.length, 1);
    expect(notifier.state.lines.single.quantity, 3);
  });

  test('تكلفة المكوّنات = مجموع (تكلفة الوحدة × الكمية)', () {
    notifier.addLine(
      productId: 'carton',
      productName: 'كرتونة مشكّلة',
      unitId: 'carton-unit',
      unitName: 'كرتونة',
      conversionFactor: 1,
      quantity: 1,
      unitPrice: 150,
      components: _components(),
    );

    // سكر 20×2 = 40، أرز 24×1 = 24 → 64
    expect(notifier.state.lines.single.componentsCost, 64);
  });

  test('البند اللي بيتبعت للقاعدة بيحمل المكوّنات', () {
    final SaleItemDraft draft = SaleItemDraft(
      productId: 'carton',
      unitId: 'carton-unit',
      quantity: 1,
      unitPrice: 150,
      components: <SaleItemComponentDraft>[
        for (final PosCartComponent c in _components())
          SaleItemComponentDraft(
            productId: c.productId,
            unitId: c.unitId,
            quantity: c.quantity,
            unitPrice: c.unitPrice,
          ),
      ],
    );

    expect(draft.isMixedCarton, isTrue);
    expect(draft.components.length, 2);
    expect(draft.components.first.quantity, 2);
  });
}
