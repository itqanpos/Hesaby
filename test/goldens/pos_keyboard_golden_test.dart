// test/goldens/pos_keyboard_golden_test.dart
//
// نقطة البيع على 390×844 والكيبور مفتوح (viewInsets 336).
//
// الهارنس هنا بيحاكي الشاشة الحقيقية بالحرف: `Scaffold` بـ
// `resizeToAvoidBottomInset: false` (زي `AppShell` في `PosPage`)، مع شريط
// الحالة (47) ومؤشر الهوم (34) والـAppBar — لأن `Scaffold` الافتراضي
// (resizeToAvoidBottomInset: true) **بياكل viewInsets** فالجولدن بيختبر حالة
// مش موجودة على الجهاز.
//
// السلوك المطلوب (محمد، 2026-12-21): وقت الكتابة بلوك الإجماليات وزراير
// الدفع بيتشال من الـlayout خالص، والمساحة كلها للبحث والنتايج والسلة.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/pages/pos_mobile_layout.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/state/pos_search_notifier.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_bottom_panel.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_line_tile.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_results_list.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/features/settings/presentation/providers/company_settings_providers.dart';

import 'golden_harness.dart';

class _FakeCart extends PosCartNotifier {
  _FakeCart(this._cart);
  final PosCart _cart;
  @override
  PosCart build() => _cart;
}

class _FakeSearch extends PosSearchNotifier {
  _FakeSearch(this._query);
  final String _query;
  @override
  PosSearchState build() => PosSearchState(query: _query);
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => <Unit>[];
}

class _FakeCustomers extends CustomersNotifier {
  @override
  Future<List<Customer>> build() async => <Customer>[];
}

PosCartLine _line(String name, String unit, double qty, double price) =>
    PosCartLine(
      productId: name,
      productName: name,
      unitId: unit,
      unitName: unit,
      conversionFactor: 1,
      quantity: qty,
      unitPrice: price,
    );

Product _product(String id, String name, double price) => Product(
      id: id,
      companyId: 'co-1',
      defaultUnitId: 'u1',
      name: name,
      costPrice: price / 2,
      sellingPrice: price,
      isActive: true,
      createdAt: DateTime(2026, 12, 21),
      updatedAt: DateTime(2026, 12, 21),
    );

final PosCart _oneLine = PosCart(
  lines: <PosCartLine>[_line('أرز بسمتي', 'كيلو', 1, 38.50)],
);

final PosCart _twoLines = PosCart(
  lines: <PosCartLine>[
    _line('أرز بسمتي', 'كيلو', 2, 38.50),
    _line('لبن كامل الدسم 1 لتر', 'علبة', 3, 115.50),
  ],
);

/// الشاشة الحقيقية: AppBar + شرايط الأمان + `resizeToAvoidBottomInset: false`.
Future<void> _pump(
  WidgetTester tester, {
  required String query,
  required double keyboard,
  PosCart? cart,
  List<Product> results = const <Product>[],
  double textScale = 1.0,
}) async {
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
  tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
  addTearDown(tester.view.reset);

  await pumpGolden(
    tester,
    Builder(
      builder: (BuildContext context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          appBar: AppBar(title: const Text('نقطة البيع')),
          body: const PosMobileLayout(),
        ),
      ),
    ),
    overrides: <Override>[
      posCartProvider.overrideWith(() => _FakeCart(cart ?? _twoLines)),
      posSearchProvider.overrideWith(() => _FakeSearch(query)),
      posSearchResultsProvider
          .overrideWithValue(AsyncValue<List<Product>>.data(results)),
      posStockMapProvider
          .overrideWith((ref, branchId) async => <String, double>{}),
      unitsProvider.overrideWith(_FakeUnits.new),
      customersProvider.overrideWith(_FakeCustomers.new),
      maxDiscountPercentProvider.overrideWithValue(100),
      defaultTaxRateProvider.overrideWithValue(0),
    ],
  );
}

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('كيبور مقفول — البلوك السفلي ظاهر', (WidgetTester tester) async {
    await _pump(tester, query: '', keyboard: 0);
    expect(find.byType(PosBottomPanel), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_keyboard_closed_390.png'),
    );
  });

  testWidgets('كيبور مفتوح + صنف واحد في السلة — البلوك اتشال والصف ظاهر',
      (WidgetTester tester) async {
    await _pump(tester, query: 'س', keyboard: 336, cart: _oneLine);

    // البلوك السفلي لسه في الشجرة، بس ملزوق في آخر الشاشة الحقيقية —
    // الكيبورد بيغطيه، فمش باين للمستخدم.
    expect(find.byType(PosBottomPanel), findsOneWidget);
    final Rect layout = tester.getRect(find.byType(PosMobileLayout));
    final double keyboardTop = layout.bottom - 336;
    expect(tester.getRect(find.byType(PosBottomPanel)).top,
        greaterThanOrEqualTo(keyboardTop - 0.5));
    // وصف الصنف لازم يبقى ظاهر بارتفاع كامل فوق الكيبور، مش شرطة.
    // السطر بقى مضغوط زي تطبيق المندوب (خانة 30px + حشو 4+4) = 38.5، والشرطة
    // اللي محمد شافها كانت ~14 — فالحد 36 لسه بيمسك الانحدار ده.
    expect(find.byType(PosCartLineTile), findsOneWidget);
    expect(
      tester.getSize(find.byType(PosCartLineTile)).height,
      greaterThan(36),
    );
    expect(tester.getRect(find.byType(PosCartLineTile)).bottom,
        lessThanOrEqualTo(keyboardTop + 0.5));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_keyboard_one_item_390.png'),
    );
  });

  testWidgets('كيبور مفتوح + صنف + نتايج بحث — الاتنين ظاهرين',
      (WidgetTester tester) async {
    await _pump(
      tester,
      query: 'س',
      keyboard: 336,
      cart: _oneLine,
      results: <Product>[
        _product('p1', 'سكر ناعم 1 كجم', 42),
        _product('p2', 'سمنة بلدي 1 كجم', 190),
      ],
    );

    final Rect layout = tester.getRect(find.byType(PosMobileLayout));
    final double keyboardTop = layout.bottom - 336;
    expect(tester.getRect(find.byType(PosBottomPanel)).top,
        greaterThanOrEqualTo(keyboardTop - 0.5));
    expect(tester.getSize(find.byType(PosCartLineTile)).height,
        greaterThan(36));
    expect(tester.getSize(find.byType(PosResultsList)).height,
        greaterThan(20));
    expect(tester.getRect(find.byType(PosCartLineTile)).bottom,
        lessThanOrEqualTo(keyboardTop + 0.5));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_keyboard_open_results_390.png'),
    );
  });

  testWidgets('كيبور مفتوح + بحث بصفر نتايج', (WidgetTester tester) async {
    await _pump(tester, query: 'س', keyboard: 336);
    final Rect layout = tester.getRect(find.byType(PosMobileLayout));
    expect(tester.getRect(find.byType(PosBottomPanel)).top,
        greaterThanOrEqualTo(layout.bottom - 336 - 0.5));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_keyboard_zero_results_390.png'),
    );
  });

  testWidgets('كيبور مفتوح + خط كبير (1.5) + صنف واحد — الصف مش بيتقص',
      (WidgetTester tester) async {
    // دي الحالة اللي محمد شافها: حجم خط كبير + كيبور + صنف واحد، فالصف كان
    // بيتضغط لشرطة رفيعة.
    await _pump(
      tester,
      query: 'س',
      keyboard: 336,
      cart: _oneLine,
      textScale: 1.5,
    );
    expect(tester.getSize(find.byType(PosCartLineTile)).height,
        greaterThan(36));
  });
}
