// رندر شاشة «مرتجع شراء» على الويندوز — للفحص البصري فقط.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase_item.dart';
import 'package:hesabi/features/purchases/presentation/pages/purchase_return_form_page.dart';
import 'package:hesabi/features/purchases/presentation/providers/purchase_providers.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier.dart';
import 'package:hesabi/features/suppliers/presentation/providers/supplier_providers.dart';

class _PreviewAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

final Purchase _purchase = Purchase(
  id: 'p1',
  companyId: 'co1',
  branchId: 'b1',
  supplierId: 's1',
  purchaseDate: DateTime(2026, 12, 14),
  status: 'confirmed',
  subtotal: 4250,
  discount: 0,
  taxAmount: 0,
  total: 4250,
  invoiceNumber: 'PUR-1042',
  confirmedAt: DateTime(2026, 12, 14, 11, 20),
  createdAt: DateTime(2026, 12, 14, 11, 0),
  updatedAt: DateTime(2026, 12, 14, 11, 20),
);

class _FakePurchases extends PurchasesNotifier {
  @override
  Future<List<Purchase>> build() async => <Purchase>[_purchase];
}

class _FakeItems extends PurchaseItemsNotifier {
  @override
  Future<List<PurchaseItem>> build(String purchaseId) async => <PurchaseItem>[
        PurchaseItem(
          id: 'i1',
          companyId: 'co1',
          purchaseId: 'p1',
          productId: 'pr1',
          unitId: 'u1',
          quantity: 20,
          unitCost: 125,
          lineTotal: 2500,
          createdAt: DateTime(2026, 12, 14),
          updatedAt: DateTime(2026, 12, 14),
        ),
        PurchaseItem(
          id: 'i2',
          companyId: 'co1',
          purchaseId: 'p1',
          productId: 'pr2',
          unitId: 'u1',
          quantity: 25,
          unitCost: 70,
          lineTotal: 1750,
          createdAt: DateTime(2026, 12, 14),
          updatedAt: DateTime(2026, 12, 14),
        ),
      ];
}

class _FakeProducts extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => const <Product>[];
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => const <Unit>[];
}

class _FakeSuppliers extends SuppliersNotifier {
  @override
  Future<List<Supplier>> build() async => <Supplier>[
        Supplier(
          id: 's1',
          companyId: 'co1',
          name: 'شركة النور للتوزيع',
          isActive: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      ];
}

const _teal = Color(0xff0f7b6c);

void main() {
  testWidgets('preview purchase return form desktop', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 768);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await (FontLoader('Cairo')
            ..addFont(File('assets/fonts/Cairo-Regular.ttf')
                .readAsBytes()
                .then(ByteData.sublistView))
            ..addFont(File('assets/fonts/Cairo-Bold.ttf')
                .readAsBytes()
                .then(ByteData.sublistView)))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf')
                .readAsBytes()
                .then(ByteData.sublistView)))
          .load();
    });

    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: <Override>[
          authProvider.overrideWith(_PreviewAuth.new),
          networkStatusStreamProvider
              .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
          purchasesProvider.overrideWith(_FakePurchases.new),
          purchaseItemsProvider.overrideWith(_FakeItems.new),
          purchaseReturnedQuantitiesProvider.overrideWith(
              (Ref ref, String purchaseId) async => const <String, double>{}),
          productsProvider.overrideWith(_FakeProducts.new),
          unitsProvider.overrideWith(_FakeUnits.new),
          suppliersProvider.overrideWith(_FakeSuppliers.new),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            fontFamily: 'Cairo',
            colorScheme: ColorScheme.fromSeed(seedColor: _teal)
                .copyWith(surface: Colors.white),
            scaffoldBackgroundColor: const Color(0xfff5f7f7),
          ),
          home: const PurchaseReturnFormPage(purchaseId: 'p1'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // إدخال فعلي: ٤ وحدات من البند الأول و٢ من التاني = ٤ × ١٢٥ + ٢ × ٧٠
    // = ٦٤٠ من إجمالي فاتورة ٤٢٥٠ — الصورة لازم تبيّن الشاشة شغالة مش أصفار.
    final Finder quantityFields = find.byType(TextField);
    expect(quantityFields, findsAtLeastNWidgets(2));
    await tester.enterText(quantityFields.at(0), '4');
    await tester.enterText(quantityFields.at(1), '2');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage();
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/downloads/purchase-return-desktop-real.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    debugDefaultTargetPlatformOverride = null;
  });
}
