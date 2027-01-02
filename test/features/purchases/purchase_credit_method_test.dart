// «آجل» في فاتورة الشراء: الخيار موجود، واختياره بيصفّر المدفوع ويقفل خانته،
// والفاتورة بتتحفظ بمدفوع صفر وبتزوّد رصيد المورد (المسار ده كان موجود في
// القاعدة والكود، اللي كان ناقص هو الخيار في الشاشة).
//
// محمد (٢ يناير ٢٠٢٧): «المشتريات مفيش فيها خيار الاجل» و«لو تركت المدفوع
// صفر مش بيقبل».

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/purchases/presentation/state/purchase_cart_notifier.dart';
import 'package:hesabi/features/purchases/presentation/state/purchase_providers.dart';
import 'package:hesabi/features/purchases/presentation/widgets/purchase_bottom_panel.dart';

final DateTime _d = DateTime(2027, 1, 2);

final Unit _unit = Unit(
  id: 'u1',
  companyId: 'co1',
  name: 'شيكارة',
  symbol: 'شيكارة',
  isActive: true,
  createdAt: _d,
  updatedAt: _d,
);

final Product _product = Product(
  id: 'p1',
  companyId: 'co1',
  name: 'أرز مصري',
  sku: 'SKU1',
  barcode: null,
  categoryId: null,
  defaultUnitId: 'u1',
  costPrice: 312,
  sellingPrice: 350,
  minStock: 0,
  isActive: true,
  createdAt: _d,
  updatedAt: _d,
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  while (tester.takeException() != null) {}
}

Future<ProviderContainer> _pumpPanel(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Column(
              children: <Widget>[
                const Spacer(),
                PurchaseBottomPanel(
                  onSaveDraft: () {},
                  onSaveAndConfirm: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await _settle(tester);

  final ProviderContainer container = ProviderScope.containerOf(
    tester.element(find.byType(PurchaseBottomPanel)),
  );

  container.read(purchaseCartProvider.notifier).setSupplier(
        id: 's1',
        name: 'مورد الألبان',
      );
  container.read(purchaseCartProvider.notifier).addProduct(
        product: _product,
        unit: _unit,
        quantity: 10,
        unitCost: 312,
      );
  container.read(purchaseCartProvider.notifier).setPurchaseDate(_d);
  await _settle(tester);

  return container;
}

TextField _paidField(WidgetTester tester) {
  return tester
      .widgetList<TextField>(find.byType(TextField))
      .firstWhere(
        (TextField field) => field.decoration?.labelText == 'المبلغ المدفوع',
      );
}

void main() {
  test('اختيار «آجل» بيصفّر المدفوع، والرجوع لطريقة فعلية بيرجّعه للإجمالي',
      () {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);

    final PurchaseCartNotifier cart =
        container.read(purchaseCartProvider.notifier);
    cart.setSupplier(id: 's1', name: 'مورد الألبان');
    cart.addProduct(product: _product, unit: _unit, quantity: 10, unitCost: 312);

    cart.setPaymentMethod('cash');
    expect(container.read(purchaseCartProvider).paidAmount, 3120);

    cart.setPaymentMethod('credit');
    expect(container.read(purchaseCartProvider).paymentMethod, 'credit');
    expect(
      container.read(purchaseCartProvider).paidAmount,
      0,
      reason: 'آجل = الفاتورة كلها على حساب المورد، مفيش دفع دلوقتي',
    );

    cart.setPaymentMethod('card');
    expect(
      container.read(purchaseCartProvider).paidAmount,
      3120,
      reason: 'طريقة فعلية مع مدفوع صفر معناها مدفوعة بالكامل',
    );
  });

  testWidgets('قائمة طريقة الدفع فيها «آجل»، واختيارها بيقفل خانة المدفوع',
      (WidgetTester tester) async {
    final ProviderContainer container = await _pumpPanel(tester);

    // قبل الاختيار: نقدي، والخانة فاضية (المدفوع بيتحسب عند الحفظ)، ومفتوحة.
    expect(container.read(purchaseCartProvider).paymentMethod, 'cash');
    expect(container.read(purchaseCartProvider).paidAmount, 0);
    expect(_paidField(tester).enabled, isTrue);
    expect(find.textContaining('فاتورة آجلة'), findsNothing);

    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await _settle(tester);
    expect(find.text('آجل'), findsOneWidget);

    await tester.tap(find.text('آجل').last);
    await _settle(tester);

    expect(container.read(purchaseCartProvider).paymentMethod, 'credit');
    expect(container.read(purchaseCartProvider).paidAmount, 0);
    expect(
      _paidField(tester).enabled,
      isFalse,
      reason: 'المدفوع في فاتورة آجلة بيتسجل كدفعة مورد، مش من الفورم',
    );
    expect(
      find.textContaining('فاتورة آجلة'),
      findsOneWidget,
      reason: 'لازم يقول للمستخدم رصيد المورد هيزيد والدفع يتسجل بعدين',
    );

    // الرجوع لطريقة فعلية بيرجّع المدفوع = الإجمالي ويفتح الخانة تاني.
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await _settle(tester);
    await tester.tap(find.text('بطاقة').last);
    await _settle(tester);

    expect(container.read(purchaseCartProvider).paymentMethod, 'card');
    expect(container.read(purchaseCartProvider).paidAmount, 3120);
    expect(_paidField(tester).enabled, isTrue);
    expect(find.textContaining('فاتورة آجلة'), findsNothing);
  });
}
