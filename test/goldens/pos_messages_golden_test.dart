// test/goldens/pos_messages_golden_test.dart
//
// رسايل نقطة البيع بقت بانر مدمج فوق الشاشة (تحت الأب بار) بدل السنيك بار اللي
// كان بيغطي بلوك الإجماليات وزراير الدفع.
//
// التلاتة على 390×844، وضع غامق، بنفس هارنس الشاشة الحقيقي:
//   1. رسالة نجاح (أخضر) — بتختفي لوحدها.
//   2. رسالة خطأ (أحمر) — بتفضل لحد «إغلاق».
//   3. تنبيه «الصنف موجود في السلة» — عنوان + نص + أيقونة، بدون أزرار.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_duplicate_line_dialog.dart';
import 'package:hesabi/features/pos/presentation/pages/pos_mobile_layout.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/state/pos_search_notifier.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/features/settings/presentation/providers/company_settings_providers.dart';
import 'package:hesabi/features/warehouses/presentation/providers/pos_warehouse_provider.dart';
import 'package:hesabi/shared/widgets/app_feedback.dart';

import 'golden_harness.dart';

class _FakeCart extends PosCartNotifier {
  _FakeCart(this._cart);
  final PosCart _cart;
  @override
  PosCart build() => _cart;
}

class _FakeSearch extends PosSearchNotifier {
  @override
  PosSearchState build() => const PosSearchState(query: '');
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => <Unit>[];
}

class _FakeCustomers extends CustomersNotifier {
  @override
  Future<List<Customer>> build() async => <Customer>[];
}

final PosCart _cart = PosCart(
  lines: <PosCartLine>[
    PosCartLine(
      productId: 'p1',
      productName: 'أرز بسمتي',
      unitId: 'u1',
      unitName: 'كيلو',
      conversionFactor: 1,
      quantity: 1,
      unitPrice: 62,
    ),
  ],
);

Future<void> _pump(WidgetTester tester) async {
  tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
  addTearDown(tester.view.reset);

  await pumpGolden(
    tester,
    Builder(
      builder: (BuildContext context) => Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: AppBar(title: const Text('نقطة البيع')),
        body: const PosMobileLayout(),
      ),
    ),
    brightness: Brightness.dark,
    overrides: <Override>[
      posCartProvider.overrideWith(() => _FakeCart(_cart)),
      posSearchProvider.overrideWith(_FakeSearch.new),
      posSearchResultsProvider
          .overrideWithValue(const AsyncValue<List<Product>>.data(<Product>[])),
      posStockMapProvider
          .overrideWith((ref, branchId) async => <String, double>{}),
      unitsProvider.overrideWith(_FakeUnits.new),
      customersProvider.overrideWith(_FakeCustomers.new),
      maxDiscountPercentProvider.overrideWithValue(100),
      defaultTaxRateProvider.overrideWithValue(0),
    ],
  );
}

/// البانر بيدخل بحركة، فبنستنى الحركة تخلص قبل الصورة.
Future<void> _settleBanner(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('رسالة نجاح فوق — أخضر وبتختفي لوحدها',
      (WidgetTester tester) async {
    await _pump(tester);
    showAppMessage(
      tester.element(find.byType(PosMobileLayout)),
      'تم تعليق الفاتورة.',
      kind: AppMessageKind.success,
    );
    await _settleBanner(tester);

    final Rect banner = tester.getRect(find.byType(MaterialBanner));
    expect(banner.top, greaterThanOrEqualTo(103),
        reason: 'البانر لازم يبقى تحت الأب بار مش فوقه');

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_message_success_390.png'),
    );

    // المؤقت بتاع الإخفاء مايفضلش معلّق بعد التيست.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('رسالة خطأ فوق — حمراء وبيفضل لحد «إغلاق»',
      (WidgetTester tester) async {
    await _pump(tester);
    showAppMessage(
      tester.element(find.byType(PosMobileLayout)),
      'الكمية المتاحة من «أرز بسمتي» هي 1 كيلو فقط.',
      kind: AppMessageKind.error,
    );
    await _settleBanner(tester);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_message_error_390.png'),
    );

    // بعد 5 ثواني لسه موجود: الأخطاء مابتختفيش لوحدها.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(MaterialBanner), findsOneWidget);
  });

  testWidgets('تكرار الصنف — عنوان + نص + أيقونة، بدون أزرار',
      (WidgetTester tester) async {
    await _pump(tester);
    posShowDuplicateNotice(
      tester.element(find.byType(PosMobileLayout)),
      productName: 'أرز بسمتي',
      newQuantity: 2,
      unitName: 'كيلو',
    );
    await _settleBanner(tester);

    expect(find.text('الصنف موجود في السلة'), findsOneWidget);
    expect(find.text('«أرز بسمتي» — الكمية بقت 2 كيلو'), findsOneWidget);
    expect(find.text('رجوع'), findsNothing);
    expect(find.text('إغلاق'), findsNothing);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_duplicate_notice_390.png'),
    );

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });
}
