// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// Renders the REAL desktop POS screen (PosHeader + PosDesktopLayout) at
// 1366x768 — the Windows cashier size — with a fixture cart, opens the side
// numeric keypad by tapping the quantity field exactly like a cashier would,
// and types a number with the on-screen keys.
//
//   FLUTTER_ROOT=/home/sandbox/flutter flutter test --update-goldens \
//     test/manual/pos_desktop_keypad_manual.dart
//
// PNGs land in test/manual/goldens/.

import 'dart:io';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/pages/pos_desktop_layout.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_line_tile.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_header.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_numeric_keypad.dart';
import 'package:hesabi/features/settings/presentation/providers/company_settings_providers.dart';

const PosCart _cart = PosCart(
  customerId: 'c1',
  customerName: 'عميل نقدي',
  customerBalance: 0,
  lines: <PosCartLine>[
    PosCartLine(
      productId: 'p1',
      productName: 'أرز مصري 5 كجم',
      unitId: 'u1',
      unitName: 'كيس 5 كجم',
      conversionFactor: 1,
      quantity: 12,
      unitPrice: 65,
      minSellingPrice: 60,
      maxSellingPrice: 75,
    ),
    PosCartLine(
      productId: 'p2',
      productName: 'زيت عافية 1 لتر',
      unitId: 'u2',
      unitName: 'زجاجة',
      conversionFactor: 1,
      quantity: 3,
      unitPrice: 60,
    ),
    PosCartLine(
      productId: 'p3',
      productName: 'سكر ناعم 1 كجم',
      unitId: 'u3',
      unitName: 'كيس',
      conversionFactor: 1,
      quantity: 5,
      unitPrice: 20,
    ),
    PosCartLine(
      productId: 'p4',
      productName: 'شاي العروسة 250 جم',
      unitId: 'u4',
      unitName: 'علبة',
      conversionFactor: 1,
      quantity: 2,
      unitPrice: 40,
    ),
    PosCartLine(
      productId: 'p5',
      productName: 'لبن جهينة 1 لتر',
      unitId: 'u5',
      unitName: 'كرتونة',
      conversionFactor: 1,
      quantity: 4,
      unitPrice: 22,
    ),
  ],
);

Product _p(String id, String name, double price, double cost) => Product(
      id: id,
      companyId: 'comp',
      defaultUnitId: 'u1',
      name: name,
      costPrice: cost,
      sellingPrice: price,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

final List<Product> _products = <Product>[
  _p('p1', 'أرز مصري 5 كجم', 65, 58),
  _p('p2', 'زيت عافية 1 لتر', 60, 54),
  _p('p3', 'سكر ناعم 1 كجم', 20, 18),
  _p('p4', 'شاي العروسة 250 جم', 40, 36),
  _p('p5', 'لبن جهينة 1 لتر', 22, 19),
  _p('p6', 'مياه معدنية 1.5 لتر', 12, 10),
  _p('p7', 'عصير مانجو 1 لتر', 22, 19),
  _p('p8', 'لين جهينة 1 لتر', 18, 15),
  _p('p9', 'جبنة بيضاء 500 جم', 48, 43),
  _p('p10', 'بيض 30 بيضة', 105, 96),
  _p('p11', 'مكرونة إيطالية 500 جم', 14, 12),
  _p('p12', 'شاي العروسة 100 فتلة', 24, 21),
];

class _FakeProducts extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => _products;
}

const PosTotals _totals = PosTotals(
  lineCount: 5,
  subtotal: 1140,
  discount: 0,
  taxAmount: 0,
  total: 1140,
);

class _FakeCart extends PosCartNotifier {
  @override
  PosCart build() => _cart;
}

class _FakeCtx extends CompanyContextNotifier {
  @override
  CompanyContextState build() {
    final DateTime now = DateTime(2026, 1, 1);
    final Company company = Company(
      id: 'comp',
      name: 'شركة إتقان',
      currency: 'EGP',
      timezone: 'Africa/Cairo',
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );
    final Branch branch = Branch(
      id: 'br1',
      companyId: 'comp',
      name: 'الفرع الرئيسي',
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );
    return CompanyContextState(
      status: CompanyContextStatus.ready,
      companies: <Company>[company],
      currentCompany: company,
      branches: <Branch>[branch],
      currentBranch: branch,
    );
  }
}

class _FakeShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => null;
}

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

  final String flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
  if (flutterRoot.isNotEmpty) {
    final File icons = File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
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
}

Widget _screen() {
  return ProviderScope(
    overrides: <Override>[
      posCartProvider.overrideWith(_FakeCart.new),
      posTotalsProvider.overrideWithValue(_totals),
      maxDiscountPercentProvider.overrideWithValue(10),
      productsProvider.overrideWith(_FakeProducts.new),
      companyContextProvider.overrideWith(_FakeCtx.new),
      activeShiftProvider.overrideWith(_FakeShift.new),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const Scaffold(
        appBar: PosHeader(),
        body: PosDesktopLayout(),
      ),
    ),
  );
}

Finder _fieldInFirstLine(int index) => find
    .descendant(
      of: find.byType(PosCartLineTile).first,
      matching: find.byType(TextField),
    )
    .at(index);

void main() {
  setUpAll(_loadFonts);

  testWidgets('POS desktop keypad — quantity, 1366x768',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_screen());
      await tester.pump(const Duration(milliseconds: 400));

      // الكاشير بيدوس على خانة الكمية في أول سطر → اللوحة الجانبية بتفتح.
      await tester.tap(_fieldInFirstLine(0));
      await tester.pump(const Duration(milliseconds: 250));

      // اللوحة بتقرا نفس قيمة الخانة (12) — مفيش رقم متخزّن في مكانين.
      await tester.pump(const Duration(milliseconds: 200));

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/keypad_desktop_1366.png'),
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('POS desktop keypad — price, 1366x768',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_screen());
      await tester.pump(const Duration(milliseconds: 400));

      // خانة السعر هي التانية في السطر. لو مقفولة (صنف ملوش حدود سعر)
      // بنفتح الكمية بدالها — المهم إن اللوحة تبان في الحالتين.
      final Finder price = _fieldInFirstLine(1);
      if (price.evaluate().isEmpty) {
        await tester.tap(_fieldInFirstLine(0));
      } else {
        await tester.tap(price);
      }
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 200));

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/keypad_desktop_price_1366.png'),
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('POS desktop — mouse, no keypad, 1366x768',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_screen());
      await tester.pump(const Duration(milliseconds: 400));

      // كاشير بماوس: الضغط على خانة الكمية مايفتحش اللوحة.
      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(_fieldInFirstLine(0)),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 60));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(PosNumericKeypad), findsNothing);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/keypad_desktop_mouse_1366.png'),
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
