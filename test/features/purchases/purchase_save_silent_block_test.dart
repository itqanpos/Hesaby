// «حفظ وتأكيد» على شركة جديدة: لازم يقول السبب، وميعدّيش للـRPC.
//
// طارق (25 ديسمبر): فاتورة شراء كاملة (مورد، صنف × 5، إجمالي 500، نقدي،
// مدفوع 500) والزرار «حفظ وتأكيد» 7 مرات = صفر نداءات شبكة وصفر رسائل.
//
// التست ده بيثبّت الحالة اللي بتوقف الحفظ على شركة جديدة: الخزنة رصيدها صفر
// (مفيش رصيد افتتاحي)، والفاتورة بتدفع 500 نقدي — فالحارس بيرجع قبل أي نداء
// شبكة. المطلوب منه: (1) يرجّع قبل النداء — وده صح، (2) يقول للمستخدم السبب
// والخطوة اللي بعدها بدل ما يسكت.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase.dart';
import 'package:hesabi/features/purchases/domain/repositories/purchase_repository.dart';
import 'package:hesabi/features/purchases/presentation/pages/purchase_form_page.dart';
import 'package:hesabi/features/purchases/presentation/providers/purchase_providers.dart';
import 'package:hesabi/features/purchases/presentation/state/purchase_providers.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier.dart';
import 'package:hesabi/features/suppliers/presentation/providers/supplier_providers.dart';

final DateTime _d = DateTime(2026, 12, 25);

final Company _company = Company(
  id: 'co1',
  name: 'شركة جديدة',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: _d,
  updatedAt: _d,
);

final Branch _branch = Branch(
  id: 'br1',
  companyId: 'co1',
  name: 'الفرع الرئيسي',
  isActive: true,
  createdAt: _d,
  updatedAt: _d,
);

final Unit _unit = Unit(
  id: 'u1',
  companyId: 'co1',
  name: 'قطعة',
  symbol: 'قطعة',
  isActive: true,
  createdAt: _d,
  updatedAt: _d,
);

final Product _product = Product(
  id: 'p1',
  companyId: 'co1',
  name: 'صنف',
  sku: 'SKU1',
  barcode: null,
  categoryId: null,
  defaultUnitId: 'u1',
  costPrice: 100,
  sellingPrice: 120,
  minStock: 0,
  isActive: true,
  createdAt: _d,
  updatedAt: _d,
);

final Supplier _supplier = Supplier(
  id: 's1',
  companyId: 'co1',
  name: 'مورد',
  isActive: true,
  createdAt: _d,
  updatedAt: _d,
);

class _FakeCtx extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
        branches: <Branch>[_branch],
        currentBranch: _branch,
      );
}

class _FakeSuppliers extends SuppliersNotifier {
  @override
  Future<List<Supplier>> build() async => <Supplier>[_supplier];
}

class _FakeProducts extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => <Product>[_product];
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => <Unit>[_unit];
}

/// شركة جديدة: مفيش رصيد افتتاحي، فالخزنة صفر.
class _EmptyCash extends CashOverviewNotifier {
  @override
  Future<CashOverview> build() async => const CashOverview.empty();
}

class _NoShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => null;
}

/// وردية مفتوحة على نفس الدرج — الحالة التانية اللي بيوقف فيها نفس الحارس.
class _OpenShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => Shift(
        id: 'sh1',
        companyId: 'co1',
        branchId: 'br1',
        cashierId: 'u1',
        openedAt: DateTime.now().subtract(const Duration(hours: 2)),
        openingBalance: 1000,
        openingFloat: 1000,
        status: 'open',
      );
}

/// الخزنة فيها 600 من الدفتر (الافتتاحي مش حركة نقدية لحد ما (ج) تتنفذ).
class _ShortCash extends CashOverviewNotifier {
  @override
  Future<CashOverview> build() async => CashOverview(
        balances: <CashAccountBalance>[
          CashAccountBalance(
            account: CashAccount(
              id: 'acc1',
              companyId: 'co1',
              name: 'الخزنة الرئيسية',
              type: CashAccountType.cash,
              isActive: true,
              createdAt: _d,
            ),
            balance: 600,
          ),
        ],
        totalBalance: 600,
      );
}

class _FakePurchases extends PurchasesNotifier {
  int createCalls = 0;

  @override
  Future<List<Purchase>> build() async => const <Purchase>[];

  @override
  Future<Purchase> createPurchase({
    required String branchId,
    required String supplierId,
    required DateTime purchaseDate,
    List<PurchaseItemDraft> items = const <PurchaseItemDraft>[],
    String? invoiceNumber,
    double discount = 0,
    double taxAmount = 0,
    double paidAmount = 0,
    String paymentMethod = 'cash',
    String? notes,
    String? warehouseId,
    String status = 'confirmed',
  }) async {
    createCalls++;
    throw StateError('النداء مش المفروض يوصل هنا في التست ده');
  }
}

/// بينضّف استثناءات الـlayout (overflow) عشان ما توقفش التست —
/// الـoverflow نفسه مسجّل كملاحظة على الشاشة، مش موضوع التست ده.
Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  while (tester.takeException() != null) {}
}

void main() {
  testWidgets(
    'شركة جديدة بخزنة صفر: «حفظ وتأكيد» بيقول السبب ومش بينادي السيرفر',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1700, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final _FakePurchases fakePurchases = _FakePurchases();

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            companyContextProvider.overrideWith(_FakeCtx.new),
            suppliersProvider.overrideWith(_FakeSuppliers.new),
            productsProvider.overrideWith(_FakeProducts.new),
            unitsProvider.overrideWith(_FakeUnits.new),
            cashOverviewProvider.overrideWith(_EmptyCash.new),
            activeShiftProvider.overrideWith(_NoShift.new),
            purchasesProvider.overrideWith(() => fakePurchases),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const PurchaseFormPage(),
          ),
        ),
      );

      await _settle(tester);

      // السلة زي ما طارق عملها: مورد + صنف × 5 = 500، مدفوع 500 نقدي.
      final ProviderContainer container = ProviderScope.containerOf(
        tester.element(find.byType(PurchaseFormPage)),
      );
      container.read(purchaseCartProvider.notifier)
        ..addProduct(product: _product, unit: _unit, quantity: 5, unitCost: 100)
        ..setSupplier(id: 's1', name: 'مورد')
        ..setPaidAmount(500);
      await _settle(tester);

      // رصيد الخزنة لازم يكون محمّل قبل الدوس، زي ما هو محمّل في التطبيق
      // الحقيقي (شاشة الخزنة/الداشبورد بيقرّوه). لو لسه بيحمّل الفحص بيتخطى.
      await container.read(cashOverviewProvider.future);
      await _settle(tester);

      expect(container.read(purchaseCartProvider).total, 500);

      final Finder saveButton = find.widgetWithText(FilledButton, 'حفظ وتأكيد');
      expect(saveButton, findsOneWidget);

      await tester.tap(saveButton);
      await _settle(tester);

      // مفيش نداء للسيرفر — الحارس رجع قبله.
      expect(fakePurchases.createCalls, 0);

      // ولازم يقول السبب، مش يسكت.
      expect(
        find.textContaining('مش هينفع ندفع من الخزنة'),
        findsWidgets,
        reason: 'الحفظ اتوقف بسبب رصيد الخزنة — لازم تظهر رسالة بالسبب',
      );
      expect(find.textContaining('افتح وردية بالمبلغ'), findsWidgets);
      // والرسالة بتفضل لحد ما تتقفل — مش 3 ثواني وتختفي زي الأول.
      await tester.pump(const Duration(seconds: 5));
      expect(
        find.textContaining('مش هينفع ندفع من الخزنة'),
        findsWidgets,
        reason: 'رسالة البلوك لازم تفضل لحد ما المستخدم يقفلها',
      );

      // نقفل البانر عشان مؤقت الإخفاء يخلص قبل نهاية التست.
      await tester.tap(find.text('إغلاق').last);
      await _settle(tester);
    },
  );

  testWidgets(
    'وردية مفتوحة والرصيد مش كافي: الرسالة بتقول قلّل المدفوع مش افتح وردية',
    (WidgetTester tester) async {
      // طارق (٢٥ ديسمبر): وردية مفتوحة بـ1,000، الكاش المتاح 600، والفاتورة
      // 900. الرسالة كانت بتقول «افتح وردية» وهو ورديته مفتوحة.
      tester.view.physicalSize = const Size(1700, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final _FakePurchases fakePurchases = _FakePurchases();

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            companyContextProvider.overrideWith(_FakeCtx.new),
            suppliersProvider.overrideWith(_FakeSuppliers.new),
            productsProvider.overrideWith(_FakeProducts.new),
            unitsProvider.overrideWith(_FakeUnits.new),
            cashOverviewProvider.overrideWith(_ShortCash.new),
            activeShiftProvider.overrideWith(_OpenShift.new),
            purchasesProvider.overrideWith(() => fakePurchases),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const PurchaseFormPage(),
          ),
        ),
      );

      await _settle(tester);

      final ProviderContainer container = ProviderScope.containerOf(
        tester.element(find.byType(PurchaseFormPage)),
      );
      container.read(purchaseCartProvider.notifier)
        ..addProduct(product: _product, unit: _unit, quantity: 9, unitCost: 100)
        ..setSupplier(id: 's1', name: 'مورد')
        ..setPaidAmount(900);
      await _settle(tester);

      await container.read(cashOverviewProvider.future);
      await container.read(activeShiftProvider.future);
      await _settle(tester);

      final Finder saveButton = find.widgetWithText(FilledButton, 'حفظ وتأكيد');
      expect(saveButton, findsOneWidget);

      await tester.tap(saveButton);
      await _settle(tester);

      expect(fakePurchases.createCalls, 0);

      // الرسالة الصح: الوردية مفتوحة، فالحل مش «افتح وردية».
      expect(find.textContaining('الخزنة مش فيها المبلغ'), findsWidgets);
      expect(find.textContaining('الوردية مفتوحة'), findsWidgets);
      expect(find.textContaining('قلّل المدفوع'), findsWidgets);
      expect(
        find.textContaining('افتح وردية بالمبلغ'),
        findsNothing,
        reason: 'الوردية مفتوحة — نصحه يفتح وردية تانية غلط',
      );

      await tester.tap(find.text('إغلاق').last);
      await _settle(tester);
    },
  );
}
