// تشخيص مؤقت: ارتفاع كل قسم في نقطة البيع على 390×844 والكيبور مفتوح،
// بنفس هيكل الشاشة الحقيقي (AppBar + شرايط الأمان + حجم خط المستخدم).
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
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_list.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_line_tile.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_customer_bar.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_search_field.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/features/settings/presentation/providers/company_settings_providers.dart';
import 'package:hesabi/features/warehouses/presentation/providers/pos_warehouse_provider.dart';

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

void main() {
  setUpAll(loadGoldenFonts);

  for (final double scale in <double>[1.0, 1.2, 1.3, 1.5]) {
    testWidgets('قياس الارتفاعات scale=$scale', (WidgetTester tester) async {
      tester.view.viewInsets = const FakeViewPadding(bottom: 336);
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      addTearDown(tester.view.reset);

      final PosCart cart = PosCart(
        lines: <PosCartLine>[_line('أرز بسمتي', 'كيلو', 1, 38.50)],
      );

      await pumpGolden(
        tester,
        Builder(
          builder: (BuildContext context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
            ),
            child: Scaffold(
              resizeToAvoidBottomInset: false,
              appBar: AppBar(title: const Text('نقطة البيع')),
              body: const PosMobileLayout(),
            ),
          ),
        ),
        overrides: <Override>[
          posCartProvider.overrideWith(() => _FakeCart(cart)),
          posSearchProvider.overrideWith(() => _FakeSearch('س')),
          posSearchResultsProvider.overrideWithValue(
              const AsyncValue<List<Product>>.data(<Product>[])),
          posStockMapProvider
              .overrideWith((ref, branchId) async => <String, double>{}),
          unitsProvider.overrideWith(_FakeUnits.new),
          customersProvider.overrideWith(_FakeCustomers.new),
          maxDiscountPercentProvider.overrideWithValue(100),
          defaultTaxRateProvider.overrideWithValue(0),
        ],
      );

      void show(String label, Finder f) {
        if (f.evaluate().isEmpty) {
          debugPrint('DIAG[$scale] $label = (not found)');
          return;
        }
        debugPrint(
            'DIAG[$scale] $label = ${tester.getSize(f.first).height}');
      }

      show('customerBar', find.byType(PosCustomerBar));
      show('searchField', find.byType(PosSearchField));
      show('cartList', find.byType(PosCartList));
      show('bottomPanel', find.byType(PosBottomPanel));
      show('cartTile', find.byType(PosCartLineTile));
      show('layout', find.byType(PosMobileLayout));
    });
  }
}
