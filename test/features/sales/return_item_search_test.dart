// test/features/sales/return_item_search_test.dart
//
// بحث الأصناف في «مرتجع جديد» لازم يفلتر مع كل حرف: بالاسم، وبالباركود كامل.
// البلاغ: الكتابة مكانتش بتطلّع نتيجة لحد ما المستخدم يدوس Enter.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/sales/presentation/pages/sale_return_form_page.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/l10n/app_localizations.dart';

final DateTime _d = DateTime(2026, 12, 20);

Product _product({
  required String id,
  required String name,
  String? barcode,
}) =>
    Product(
      id: id,
      companyId: 'co1',
      defaultUnitId: 'u1',
      name: name,
      barcode: barcode,
      costPrice: 26,
      sellingPrice: 32,
      isActive: true,
      createdAt: _d,
      updatedAt: _d,
    );

final List<Product> _products = <Product>[
  _product(id: 'p1', name: 'أرز مصري 1 كجم', barcode: '62210001000001'),
  _product(id: 'p2', name: 'زيت عافية 1 لتر', barcode: '62210002000002'),
  _product(id: 'p3', name: 'سكر 1 كجم', barcode: '62210003000003'),
];

final List<Unit> _units = <Unit>[
  Unit(
    id: 'u1',
    companyId: 'co1',
    name: 'قطعة',
    isActive: true,
    createdAt: _d,
    updatedAt: _d,
  ),
];

class _FakeProducts extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => _products;
}

class _FakeCustomers extends CustomersNotifier {
  @override
  Future<List<Customer>> build() async => const <Customer>[];
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => _units;
}

Widget _app() {
  return ProviderScope(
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
  );
}

void main() {
  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    // في overflow معروف في صف «إجمالي المرتجع» على 390 (بلاغ منفصل)؛ بنشيله
    // هنا عشان الاختبار يخص البحث مش التخطيط.
    tester.takeException();
  }

  testWidgets('الكتابة بالاسم بتطلّع الاقتراح من غير Enter',
      (WidgetTester tester) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField).first, 'أرز');
    await tester.pump();
    tester.takeException();
    expect(find.text('أرز مصري 1 كجم'), findsOneWidget);
    expect(find.text('زيت عافية 1 لتر'), findsNothing);
  });

  testWidgets('كتابة جزء من الاسم بدون همزة بتطلّع النتيجة',
      (WidgetTester tester) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField).first, 'ارز');
    await tester.pump();
    tester.takeException();
    expect(find.text('أرز مصري 1 كجم'), findsOneWidget);
  });

  testWidgets('الباركود كامل بيفلتر بالكتابة',
      (WidgetTester tester) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField).first, '62210001000001');
    await tester.pump();
    tester.takeException();
    expect(find.text('أرز مصري 1 كجم'), findsOneWidget);
    expect(find.text('سكر 1 كجم'), findsNothing);
  });
}
