import 'dart:io';
import 'dart:ui' as ui;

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
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/pages/sale_form_page.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';

class _PreviewAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _FakeCustomers extends CustomersNotifier {
  @override
  Future<List<Customer>> build() async => <Customer>[
        Customer(
          id: 'c1',
          companyId: 'co1',
          name: 'أحمد المصري',
          balance: 0,
          isActive: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
        Customer(
          id: 'c2',
          companyId: 'co1',
          name: 'سوبر ماركت الأمانة',
          balance: 0,
          isActive: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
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

const _teal = Color(0xff0f7b6c);

void main() {
  testWidgets('preview sale form desktop', (tester) async {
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
          customersProvider.overrideWith(_FakeCustomers.new),
          productsProvider.overrideWith(_FakeProducts.new),
          unitsProvider.overrideWith(_FakeUnits.new),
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
          home: const SaleFormPage(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final Object? err = tester.takeException();
    if (err != null) {
      // ignore: avoid_print
      print('EXCEPTION: $err');
    }
    await tester.runAsync(() async {
      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage();
      final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/downloads/sale-form-desktop-real.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  });
}
