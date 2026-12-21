// نقطة البيع: خانة بحث المنتجات لازم تاخد فوكس لما الكاشير يدوس عليها.
//
// الباج اللي محمد لقاه على الآيفون: الدوس على خانة البحث مابيفتحش الكيبورد
// أصلاً (الخانة مابتاخدش فوكس)، بينما خانة البحث في «اختيار العميل» بتفتحه.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/pages/pos_mobile_layout.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_focus_providers.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/state/pos_search_notifier.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_results_list.dart' show posStockMapProvider;
import 'package:hesabi/features/pos/presentation/widgets/pos_search_field.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/features/settings/presentation/providers/company_settings_providers.dart';

import '../../goldens/golden_harness.dart';

class _FakeCart extends PosCartNotifier {
  @override
  PosCart build() => const PosCart(lines: <PosCartLine>[]);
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

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  required double keyboard,
}) async {
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
  tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
  addTearDown(tester.view.reset);

  await pumpGolden(
    tester,
    // نفس ترتيب `PosPage`: `Focus(autofocus: true)` حوالين جسم الشاشة.
    Focus(
      autofocus: true,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: AppBar(title: const Text('نقطة البيع')),
        body: const PosMobileLayout(),
      ),
    ),
    overrides: <Override>[
      posCartProvider.overrideWith(_FakeCart.new),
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

  return ProviderScope.containerOf(
    tester.element(find.byType(PosMobileLayout)),
  );
}

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('الفوكس بيفضل لما الكيبورد يفتح (viewInsets بيتغيّر)', (WidgetTester tester) async {
    final ProviderContainer container = await _pump(tester, keyboard: 0);
    final FocusNode node = container.read(posSearchFocusNodeProvider);

    await tester.tap(find.byType(PosSearchField));
    await tester.pumpAndSettle();
    expect(node.hasFocus, isTrue);

    // الكيبورد فتح: viewInsets.bottom بقى 336.
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    await tester.pumpAndSettle();

    expect(
      node.hasFocus,
      isTrue,
      reason: 'الفوكس ضاع لما الكيبورد فتح — الكيبورد هيتقفل فورًا',
    );
  });

  for (final double keyboard in <double>[0, 336]) {
    testWidgets('الدوس على خانة البحث بيديها فوكس (keyboard=$keyboard)',
        (WidgetTester tester) async {
      final ProviderContainer container =
          await _pump(tester, keyboard: keyboard);
      final FocusNode node = container.read(posSearchFocusNodeProvider);

      expect(node.hasFocus, isFalse, reason: 'مش المفروض تبقى فوكس من الأول');

      await tester.tap(find.byType(PosSearchField));
      await tester.pumpAndSettle();

      expect(
        node.hasFocus,
        isTrue,
        reason: 'خانة بحث المنتجات مابتاخدش فوكس — الكيبورد مش هيفتح',
      );
    });
  }

  testWidgets('فتح الكيبورد مابيعيدش تركيب خانة البحث (شكل الشجرة ثابت)',
      (WidgetTester tester) async {
    await _pump(tester, keyboard: 0);
    final Element before = tester.element(find.byType(PosSearchField));

    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    await tester.pumpAndSettle();
    expect(
      identical(before, tester.element(find.byType(PosSearchField))),
      isTrue,
      reason: 'خانة البحث اتعملت من جديد لحظة فتح الكيبورد — ده اللي بيقفل الكيبورد على iOS',
    );

    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(
      identical(before, tester.element(find.byType(PosSearchField))),
      isTrue,
      reason: 'خانة البحث اتعملت من جديد لحظة قفل الكيبورد',
    );
  });
}
