// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// Renders the real purchase-invoice bottom panel (PurchaseBottomPanel — the
// widget that carries «المبلغ المدفوع» + «طريقة الدفع» + الإجماليات + أزرار
// الحفظ) with a cart, so «آجل» can be eyeballed before the patch goes out:
//
//   flutter test --update-goldens test/manual/purchase_credit_option_render_manual.dart
//
// PNGs land in test/manual/goldens/.
//
// ليه البانل بس ومش الشاشة كلها: كومبايل الشاشة الكاملة (PurchaseFormPage)
// بيسحب كل جراف التطبيق، والـfrontend compiler بيقع في البيئة دي (نفس السبب
// اللي خلّى الهارنس ده على الويدجت). البانل هو نفس الويدجت اللي في التطبيق.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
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

Future<void> _loadFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;

  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final File file = File(path);
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
    );
  }
  await cairo.load();

  final File icons = File(
    '${Platform.environment['HOME']}/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
    );
    await materialIcons.load();
  }
}

Widget _app(Widget child) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F7F7),
        body: child,
      ),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  while (tester.takeException() != null) {}
}

/// بيفتح البانل بسلة فيها صنف واحد: 10 شيكارة × 312 = 3,120.
Future<ProviderContainer> _pumpPanel(
  WidgetTester tester, {
  required Size size,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      child: _app(
        Column(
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
  container.read(purchaseCartProvider.notifier).setPurchaseDate(
        DateTime(2027, 1, 2),
      );
  container.read(purchaseCartProvider.notifier).setPaymentMethod('cash');
  await _settle(tester);

  return container;
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('شراء — قبل: نقدي والمدفوع = الإجمالي',
      (WidgetTester tester) async {
    await _pumpPanel(tester, size: const Size(390, 844));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_purchase_credit_before.png'),
    );
  });

  testWidgets('شراء — بعد: طريقة الدفع «آجل» والمدفوع صفر',
      (WidgetTester tester) async {
    final ProviderContainer container =
        await _pumpPanel(tester, size: const Size(390, 844));

    container.read(purchaseCartProvider.notifier).setPaymentMethod('credit');
    await _settle(tester);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_purchase_credit_after.png'),
    );
  });

  testWidgets('شراء — قائمة طريقة الدفع مفتوحة وفيها «آجل»',
      (WidgetTester tester) async {
    final ProviderContainer container =
        await _pumpPanel(tester, size: const Size(390, 844));

    container.read(purchaseCartProvider.notifier).setPaymentMethod('credit');
    await _settle(tester);

    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await _settle(tester);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_purchase_credit_menu.png'),
    );
  });
}
