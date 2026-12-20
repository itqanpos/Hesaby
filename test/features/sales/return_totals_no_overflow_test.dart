// test/features/sales/return_totals_no_overflow_test.dart
//
// صف «إجمالي المرتجع» كان بيعمل RenderFlex overflow 46 بكسل على عرض 390.
// الاختبار بيتأكد إن الشاشة بتترسم على 390 من غير أي استثناء تخطيط.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/pages/sale_return_form_page.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/l10n/app_localizations.dart';

final DateTime _d = DateTime(2026, 12, 20);

class _FakeProducts extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => <Product>[
        Product(
          id: 'p1',
          companyId: 'co1',
          defaultUnitId: 'u1',
          name: 'أرز مصري 1 كجم',
          barcode: '62210001000001',
          costPrice: 26,
          sellingPrice: 32,
          isActive: true,
          createdAt: _d,
          updatedAt: _d,
        ),
      ];
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => <Unit>[
        Unit(
          id: 'u1',
          companyId: 'co1',
          name: 'قطعة',
          isActive: true,
          createdAt: _d,
          updatedAt: _d,
        ),
      ];
}

class _FakeCustomers extends CustomersNotifier {
  @override
  Future<List<Customer>> build() async => const <Customer>[];
}

void main() {
  testWidgets('شاشة المرتجع بتترسم على 390 من غير overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          productsProvider.overrideWith(_FakeProducts.new),
          unitsProvider.overrideWith(_FakeUnits.new),
          customersProvider.overrideWith(_FakeCustomers.new),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<Object>>[
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const SaleReturnFormPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('إجمالي المرتجع'), findsOneWidget);
  });
}
