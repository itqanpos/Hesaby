// التغييرين اللي طارق طلبهم في نقطة البيع:
//  ١) التركيز بيرجع لخانة البحث بعد إضافة صنف — إلا لو الكاشير بيكتب في
//     خانة في السلة.
//  ٢) الإضافة بقت بالوحدة الأساسية على طول؛ شيت الوحدات بيتفتح بس لما
//     الأساسية مش متاحة أو سعرها صفر، وتغيير الوحدة بقى من سطر السلة.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/services/pos_product_add_flow.dart';
import 'package:hesabi/features/pos/presentation/state/pos_focus_providers.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';

Product _product({
  double sellingPrice = 45,
  String defaultUnitId = 'unit-piece',
}) {
  return Product(
    id: 'p1',
    companyId: 'c1',
    name: 'نور غسول',
    defaultUnitId: defaultUnitId,
    sellingPrice: sellingPrice,
    costPrice: 0,
    isActive: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

Unit _unit(String id, String name) => Unit(
      id: id,
      companyId: 'c1',
      name: name,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

void main() {
  group('posBaseUnitUsable — الشيت بيتفتح ولا لأ', () {
    final List<Unit> units = <Unit>[
      _unit('unit-piece', 'قطعة'),
      _unit('unit-box', 'كرتونة'),
    ];

    test('وحدة أساسية موجودة وسعرها أكبر من صفر → إضافة مباشرة', () {
      expect(posBaseUnitUsable(_product(), units), isTrue);
    });

    test('سعر الوحدة الأساسية صفر → الشيت يفتح', () {
      expect(posBaseUnitUsable(_product(sellingPrice: 0), units), isFalse);
    });

    test('مفيش وحدة أساسية → الشيت يفتح', () {
      expect(posBaseUnitUsable(_product(defaultUnitId: ''), units), isFalse);
    });

    test('الوحدة الأساسية مش في قايمة الوحدات → الشيت يفتح', () {
      expect(
        posBaseUnitUsable(_product(defaultUnitId: 'unit-gone'), units),
        isFalse,
      );
    });

    test('الوحدات لسه ما اتحملتش → بنجرّب الإضافة المباشرة', () {
      expect(posBaseUnitUsable(_product(), null), isTrue);
      expect(posBaseUnitUsable(_product(), const <Unit>[]), isTrue);
    });
  });

  group('isTypingInCartInput — التركيز مايتخطفش', () {
    test('خانة كمية أو سعر في السلة → بلاش نرجّع التركيز', () {
      final FocusNode quantity = FocusNode(debugLabel: 'pos-cart-input-quantity');
      final FocusNode price = FocusNode(debugLabel: 'pos-cart-input-price');
      addTearDown(quantity.dispose);
      addTearDown(price.dispose);

      expect(isTypingInCartInput(quantity), isTrue);
      expect(isTypingInCartInput(price), isTrue);
    });

    test('خانة البحث نفسها أو مفيش تركيز → نرجّعه', () {
      final FocusNode search = FocusNode(debugLabel: 'pos-search-field');
      addTearDown(search.dispose);

      expect(isTypingInCartInput(search), isFalse);
      expect(isTypingInCartInput(null), isFalse);
    });
  });

  group('changeLineUnit — تغيير الوحدة من سطر السلة', () {
    late ProviderContainer container;

    setUp(() => container = ProviderContainer());
    tearDown(() => container.dispose());

    void addPiece() {
      container.read(posCartProvider.notifier).addLine(
            productId: 'p1',
            productName: 'نور غسول',
            unitId: 'unit-piece',
            unitName: 'قطعة',
            conversionFactor: 1,
            quantity: 3,
            unitPrice: 45,
            availableStock: 100,
          );
    }

    test('بيغيّر الوحدة والسعر وبيسيب الكمية زي ما هي', () {
      addPiece();
      final PosCartLine line = container.read(posCartProvider).lines.single;

      final bool ok = container.read(posCartProvider.notifier).changeLineUnit(
            lineKey: line.key,
            unitId: 'unit-box',
            unitName: 'كرتونة',
            conversionFactor: 12,
            unitPrice: 540,
            availableStock: 100,
          );

      expect(ok, isTrue);
      final PosCartLine after = container.read(posCartProvider).lines.single;
      expect(after.unitId, 'unit-box');
      expect(after.unitName, 'كرتونة');
      expect(after.unitPrice, 540);
      expect(after.quantity, 3, reason: 'الكمية بتفضل زي ما هي');
      expect(after.key, 'p1::unit-box', reason: 'مفتاح السطر بيتغيّر مع الوحدة');
    });

    test('نفس الوحدة → مفيش تغيير', () {
      addPiece();
      final PosCartLine line = container.read(posCartProvider).lines.single;

      final bool ok = container.read(posCartProvider.notifier).changeLineUnit(
            lineKey: line.key,
            unitId: 'unit-piece',
            unitName: 'قطعة',
            conversionFactor: 1,
            unitPrice: 45,
          );

      expect(ok, isFalse);
    });

    test('سطر مش موجود → false', () {
      final bool ok = container.read(posCartProvider.notifier).changeLineUnit(
            lineKey: 'p9::unit-piece',
            unitId: 'unit-box',
            unitName: 'كرتونة',
            conversionFactor: 12,
            unitPrice: 540,
          );
      expect(ok, isFalse);
    });

    test('الصنف عنده سطر تاني بنفس الوحدة الجديدة → مفيش تجميع صامت', () {
      addPiece();
      container.read(posCartProvider.notifier).addLine(
            productId: 'p1',
            productName: 'نور غسول',
            unitId: 'unit-box',
            unitName: 'كرتونة',
            conversionFactor: 12,
            quantity: 1,
            unitPrice: 540,
            availableStock: 100,
          );

      final PosCartLine piece = container
          .read(posCartProvider)
          .lines
          .firstWhere((PosCartLine l) => l.unitId == 'unit-piece');

      final bool ok = container.read(posCartProvider.notifier).changeLineUnit(
            lineKey: piece.key,
            unitId: 'unit-box',
            unitName: 'كرتونة',
            conversionFactor: 12,
            unitPrice: 540,
          );

      expect(ok, isFalse);
      expect(container.read(posCartProvider).lines.length, 2);
    });

    test('الكمية بالوحدة الجديدة بتعدّي المتاح → مرفوض', () {
      addPiece(); // 3 قطع، متاح 100
      final PosCartLine line = container.read(posCartProvider).lines.single;

      final bool ok = container.read(posCartProvider.notifier).changeLineUnit(
            lineKey: line.key,
            unitId: 'unit-box',
            unitName: 'كرتونة',
            conversionFactor: 12,
            unitPrice: 540,
            availableStock: 24, // 3 كراتين = 36 قطعة > 24
          );

      expect(ok, isFalse);
      expect(container.read(posCartProvider).lines.single.unitId, 'unit-piece');
    });
  });
}
