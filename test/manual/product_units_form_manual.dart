// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/product_units_form_manual.dart
//
// ريندر شاشة «إضافة منتج» كاملة على ٣٩٠ والقسم في مكانه الحقيقي، وبعدين
// حالة فشل حفظ الوحدات بالشريط. البيانات مصطنعة — الغرض الشكل والترتيب.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/app_config/app_config_provider.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/companies/presentation/providers/members_providers.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';
import 'package:hesabi/features/notifications/presentation/providers/notifications_live_provider.dart';
import 'package:hesabi/features/products/domain/entities/category.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/product_unit.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/domain/repositories/product_repository.dart';
import 'package:hesabi/features/products/presentation/pages/product_form_page.dart';
import 'package:hesabi/features/products/presentation/providers/category_providers.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/sales/presentation/providers/customers_live_provider.dart';
import 'package:hesabi/l10n/app_localizations.dart';



Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String name in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final ByteData data = await rootBundle.load(name);
    cairo.addFont(Future<ByteData>.value(data));
  }
  await cairo.load();

  final String home = Platform.environment['HOME'] ?? '/home/sandbox';
  final File icons = File(
    '$home/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      Future<ByteData>.value(ByteData.view(icons.readAsBytesSync().buffer)),
    );
    await materialIcons.load();
  }
}

ThemeData _cairoTheme() {
  final ThemeData base = AppTheme.light();
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Cairo'),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Cairo'),
  );
}

final DateTime _now = DateTime(2026, 12, 17);
const String _companyId = 'company-1';

final Company _company = Company(
  id: _companyId,
  name: 'شركة اختبار',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
);

final Branch _branch = Branch(
  id: 'branch-1',
  companyId: _companyId,
  name: 'الرئيسي',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
);

final CompanyMember _member = CompanyMember(
  id: 'member-1',
  companyId: _companyId,
  userId: 'user-1',
  role: 'owner',
  isActive: true,
  deniedPermissions: const <String>[],
  createdAt: _now,
  updatedAt: _now,
  displayName: 'أحمد',
  email: 'ahmed@example.com',
);

final Shift _shift = Shift(
  id: 'shift-1',
  companyId: _companyId,
  cashierId: 'user-1',
  openedAt: _now,
  openingBalance: 0,
  status: 'open',
  branchId: 'branch-1',
  userId: 'user-1',
);

final Unit _piece = Unit(
  id: 'u-piece',
  companyId: _companyId,
  name: 'قطعة',
  symbol: 'قطعة',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
);

final Unit _carton = Unit(
  id: 'u-carton',
  companyId: _companyId,
  name: 'كرتونة',
  symbol: 'كرتونة',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
);

class _FakeCompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
        branches: <Branch>[_branch],
        currentBranch: _branch,
      );
}

class _FakeCurrentMember extends CurrentMemberNotifier {
  @override
  Future<CompanyMember?> build() async => _member;
}

class _FakeAppConfig extends AppConfigNotifier {
  @override
  Future<AdminAppConfig> build() async => AdminAppConfig.defaults();
}

class _FakeAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _FakeActiveShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => _shift;
}

class _FakeCategories extends CategoriesNotifier {
  @override
  Future<List<ProductCategory>> build() async => const <ProductCategory>[];
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => <Unit>[_piece, _carton];
}

/// المنتج بيتعمل بنجاح — بنسجّل النداء عشان نتأكد إنه حصل.
class _RecordingProducts extends ProductsNotifier {
  final List<String> createdNames = <String>[];

  @override
  Future<List<Product>> build() async => const <Product>[];

  @override
  Future<Product> createProduct({
    required String name,
    required String defaultUnitId,
    required double costPrice,
    required double sellingPrice,
    String? categoryId,
    String? sku,
    String? barcode,
    String? description,
    double? minSellingPrice,
    double? taxRate,
  }) async {
    createdNames.add(name);
    return Product(
      id: 'product-new',
      companyId: _companyId,
      name: name,
      defaultUnitId: defaultUnitId,
      costPrice: costPrice,
      sellingPrice: sellingPrice,
      categoryId: categoryId,
      sku: sku,
      barcode: barcode,
      description: description,
      minSellingPrice: minSellingPrice,
      taxRate: taxRate,
      isActive: true,
      createdAt: _now,
      updatedAt: _now,
    );
  }
}

/// حفظ الوحدات بيفشل دايمًا — ده اللي بنختبره.
class _FailingProductUnits extends ProductUnitsNotifier {
  int attempts = 0;

  @override
  Future<List<ProductUnit>> build(String productId) async =>
      const <ProductUnit>[];

  @override
  Future<ProductUnit> addProductUnit({
    required String unitId,
    required double conversionFactor,
  }) async {
    attempts++;
    throw const ProductException(
      type: ProductFailureType.network,
      cause: 'offline',
    );
  }
}

Widget _app({required _RecordingProducts products, required _FailingProductUnits units}) {
  return ProviderScope(
    overrides: <Override>[
      companyContextProvider.overrideWith(_FakeCompanyContext.new),
      currentMemberProvider.overrideWith(_FakeCurrentMember.new),
      appConfigProvider.overrideWith(_FakeAppConfig.new),
      authProvider.overrideWith(_FakeAuth.new),
      activeShiftProvider.overrideWith(_FakeActiveShift.new),
      pendingStockRequestsCountProvider.overrideWith((Ref ref) => 0),
      isOnlineProvider.overrideWith((Ref ref) => true),
      notificationsLiveProvider.overrideWithValue(null),
      customersLiveProvider.overrideWithValue(null),
      categoriesProvider.overrideWith(_FakeCategories.new),
      unitsProvider.overrideWith(_FakeUnits.new),
      productsProvider.overrideWith(() => products),
      productUnitsProvider.overrideWith(() => units),
    ],
    child: MaterialApp(
      theme: _cairoTheme(),
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const ProductFormPage(),
    ),
  );
}

Future<void> _scrollToUnits(WidgetTester tester) async {
  for (int i = 0;
      i < 5 && find.byKey(const Key('product-units-add')).evaluate().isEmpty;
      i++) {
    await tester.drag(find.byType(ListView).first, const Offset(0, -320));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('product form with units — 390', (WidgetTester tester) async {
    await _loadFonts();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final _RecordingProducts products = _RecordingProducts();
    final _FailingProductUnits units = _FailingProductUnits();

    await tester.pumpWidget(_app(products: products, units: units));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.widgetWithText(TextFormField, 'اسم المنتج *'), 'أرز مصري ٥ كيلو');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'سعر التكلفة *'), '120');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'سعر البيع *'), '160');
    await tester.pumpAndSettle();

    await tester.tap(find.text('اختر الوحدة').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('قطعة').last);
    await tester.pumpAndSettle();

    await _scrollToUnits(tester);
    await tester.tap(find.byKey(const Key('product-units-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اختر الوحدة').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('كرتونة').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'معامل التحويل (عدد الوحدات الأساسية)'),
      '12',
    );
    await tester.tap(find.text('إضافة').last);
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/product-form-units-390.png'),
    );

    // الحفظ: الوحدات بتفشل
    await tester.tap(find.byTooltip('حفظ'));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/product-form-units-failed-390.png'),
    );
  });
}
