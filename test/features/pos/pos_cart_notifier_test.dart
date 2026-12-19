// test/pos_cart_notifier_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_line_tile.dart';

void main() {
  late ProviderContainer container;
  late PosCartNotifier notifier;

  setUp(() {
    container = ProviderContainer();
    notifier = container.read(posCartProvider.notifier);
  });

  tearDown(() {
    container.dispose();
  });

  group('PosCartNotifier', () {
    test('initial state is empty', () {
      expect(notifier.state.isEmpty, isTrue);
      expect(notifier.state.lines.length, 0);
    });

    test('addLine adds a new line', () {
      notifier.addLine(
        productId: 'p1',
        productName: 'Test Product',
        unitId: 'u1',
        unitName: 'Piece',
        conversionFactor: 1,
        quantity: 2,
        unitPrice: 50,
      );
      
      expect(notifier.state.lines.length, 1);
      expect(notifier.state.lines.first.productId, 'p1');
      expect(notifier.state.lines.first.quantity, 2);
    });

    test('addLine merges existing line', () {
      notifier.addLine(
        productId: 'p1', productName: 'Test', unitId: 'u1', unitName: 'Piece',
        conversionFactor: 1, quantity: 1, unitPrice: 50,
      );
      notifier.addLine(
        productId: 'p1', productName: 'Test', unitId: 'u1', unitName: 'Piece',
        conversionFactor: 1, quantity: 2, unitPrice: 50,
      );

      expect(notifier.state.lines.length, 1);
      expect(notifier.state.lines.first.quantity, 3);
    });

    test('restore replaces the entire state', () {
      final newCart = PosCart(
        lines: [
          const PosCartLine(
            productId: 'p2', productName: 'Restored', unitId: 'u2',
            unitName: 'Box', conversionFactor: 1, quantity: 5, unitPrice: 100,
          ),
        ],
        customerName: 'John',
        customerBalance: 200,
        discount: 10,
        taxAmount: 5,
      );

      notifier.restore(newCart);
      
      expect(notifier.state.lines.length, 1);
      expect(notifier.state.lines.first.productName, 'Restored');
      expect(notifier.state.customerName, 'John');
    });

    test('setLineQuantity rejects quantity above available stock', () {
      notifier.addLine(
        productId: 'p1', productName: 'Test', unitId: 'u1', unitName: 'Piece',
        conversionFactor: 1, quantity: 1, unitPrice: 50, availableStock: 5,
      );

      final accepted = notifier.setLineQuantity(
        productId: 'p1', unitId: 'u1', quantity: 10,
      );

      expect(accepted, isFalse);
      expect(notifier.state.lines.first.quantity, 1); // لم يتغير
    });
  });

  group('المتاح بالوحدة الأساسية', () {
    // كرتونة = 12 قطعة، والمتاح 30 قطعة.
    bool addCartons(double cartons) => notifier.addLine(
          productId: 'p1',
          productName: 'أرز',
          unitId: 'carton',
          unitName: 'كرتونة',
          conversionFactor: 12,
          quantity: cartons,
          unitPrice: 120,
          availableStock: 30,
        );

    test('3 كراتين = 36 قطعة على متاح 30 → مرفوضة', () {
      expect(addCartons(3), isFalse);
      expect(notifier.state.isEmpty, isTrue);
    });

    test('2 كرتونة = 24 قطعة → مقبولة', () {
      expect(addCartons(2), isTrue);
      expect(notifier.state.lines.single.quantity, 2);
    });

    test('تعديل الكمية لرقم يعدّي المتاح بعد التحويل → مرفوض', () {
      expect(addCartons(2), isTrue);
      final bool accepted = notifier.setLineQuantity(
        productId: 'p1',
        unitId: 'carton',
        quantity: 3,
      );
      expect(accepted, isFalse);
      expect(notifier.state.lines.single.quantity, 2);
    });

    test('الزيادة خطوة بخطوة بتقف عند المتاح', () {
      expect(addCartons(2), isTrue);
      // 2 كرتونة = 24 قطعة؛ كرتونة تالتة = 36 > 30.
      expect(notifier.incrementLine(productId: 'p1', unitId: 'carton'), isFalse);
      expect(notifier.state.lines.single.quantity, 2);
    });

    test('setLineNote بيسجّل تأكيد السعر صفر وبيشيله لما السعر يرجع', () {
      notifier.addLine(
        productId: 'p1',
        productName: 'زيت',
        unitId: 'u1',
        unitName: 'زجاجة',
        conversionFactor: 1,
        quantity: 1,
        unitPrice: 32,
      );

      notifier.setLineNote(
        productId: 'p1',
        unitId: 'u1',
        note: kZeroPriceConfirmedNote,
      );
      expect(notifier.state.lines.single.notes, kZeroPriceConfirmedNote);

      // سطر تاني مايتأثرش
      notifier.addLine(
        productId: 'p2',
        productName: 'أرز',
        unitId: 'u1',
        unitName: 'كيس',
        conversionFactor: 1,
        quantity: 1,
        unitPrice: 10,
      );
      notifier.setLineNote(productId: 'p1', unitId: 'u1', note: null);
      expect(notifier.state.lines.first.notes, isNull);
      expect(notifier.state.lines.length, 2);
    });

    test('الوحدة الأساسية بتتقارن بالرقم الخام', () {
      final bool added = notifier.addLine(
        productId: 'p2',
        productName: 'أرز',
        unitId: 'piece',
        unitName: 'قطعة',
        conversionFactor: 1,
        quantity: 31,
        unitPrice: 10,
        availableStock: 30,
      );
      expect(added, isFalse);
    });
  });
}
