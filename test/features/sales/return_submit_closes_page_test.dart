// بعد «حفظ وتأكيد» بنجاح: الصفحة لازم تقفل والزرار مايفضلش في اللودنج.
//
// الباج اللي محمد لقاه: العملية بتنجح والمرتجع بيتحفظ مرة واحدة، بس الزرار
// بيفضل سبينر والفورم مفتوح — المستخدم بيدوس تاني ويفتكر إنه ما اتحفظش.
// السبب كان إن نداء القفل (`Navigator.pop`) ضاع وقت تحويل الرسايل لبانر.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/entities/sale_return.dart';
import 'package:hesabi/features/sales/domain/repositories/sales_repository.dart';
import 'package:hesabi/features/sales/presentation/pages/sale_return_form_page.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/l10n/app_localizations.dart';

final DateTime _d = DateTime(2026, 12, 20);

class _FakeCompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        currentCompany: Company(
          id: 'co1',
          name: 'شركة اختبار',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          subscriptionStatus: 'active',
          subscribedUntil: DateTime(2027, 6, 1),
          createdAt: _d,
          updatedAt: _d,
        ),
        currentBranch: Branch(
          id: 'br1',
          companyId: 'co1',
          name: 'الفرع الرئيسي',
          isActive: true,
          createdAt: _d,
          updatedAt: _d,
        ),
      );
}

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
  Future<List<Customer>> build() async => <Customer>[
        Customer(
          id: 'c1',
          companyId: 'co1',
          name: 'سوبر ماركت الوفاء',
          balance: 120,
          isActive: true,
          createdAt: _d,
          updatedAt: _d,
        ),
      ];
}

/// مستودع بيرد: بيسجّل عدد مرات الإنشاء وبيرجّع مرتجع جاهز.
class _FakeReturns implements ReturnsRepository {
  int creates = 0;
  int confirms = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  SaleReturn _ret() => SaleReturn(
        id: 'r1',
        companyId: 'co1',
        branchId: 'br1',
        returnDate: _d,
        status: 'draft',
        subtotal: 32,
        discount: 0,
        taxAmount: 0,
        total: 32,
        refundMethod: RefundMethod.creditNote,
        createdAt: _d,
        updatedAt: _d,
        returnNumber: 'RET-0001',
      );

  @override
  Future<SaleReturn> createReturn({
    required String companyId,
    required String branchId,
    String? saleId,
    String? customerId,
    required DateTime returnDate,
    required List<SaleReturnItemDraft> items,
    String refundMethod = RefundMethod.creditNote,
    String? notes,
  }) async {
    creates++;
    return _ret();
  }

  @override
  Future<Map<String, double>> returnableQuantities({
    required String companyId,
    required List<String> productIds,
  }) async => <String, double>{
        for (final String id in productIds) id: 100,
      };

  @override
  Future<SaleReturn> confirmReturn(String returnId) async {
    confirms++;
    return _ret();
  }
}

void main() {
  testWidgets('نجاح الحفظ بيقفل الصفحة والزرار مايفضلش لودنج',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final _FakeReturns repo = _FakeReturns();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          productsProvider.overrideWith(_FakeProducts.new),
          unitsProvider.overrideWith(_FakeUnits.new),
          customersProvider.overrideWith(_FakeCustomers.new),
          companyContextProvider.overrideWith(_FakeCompanyContext.new),
          returnsRepositoryProvider.overrideWithValue(repo),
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
          home: Builder(
            builder: (BuildContext ctx) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(ctx).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SaleReturnFormPage(),
                    ),
                  ),
                  child: const Text('افتح'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    tester.takeException();

    // صنف في السلة.
    await tester.enterText(find.byType(TextField).first, 'أرز');
    await tester.pump();
    await tester.tap(find.text('أرز مصري 1 كجم').first);
    await tester.pumpAndSettle();
    tester.takeException();

    // عميل (الاسترداد بالرصيد محتاج عميل).
    await tester.tap(find.text('بدون عميل').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('سوبر ماركت الوفاء').last);
    await tester.pumpAndSettle();
    tester.takeException();

    await tester.tap(find.text('حفظ وتأكيد'));
    await tester.pumpAndSettle();
    tester.takeException();

    expect(repo.creates, 1, reason: 'المرتجع ما اتحفظش');
    expect(repo.confirms, 1, reason: 'التأكيد ما اتنفذش');
    expect(find.byType(SaleReturnFormPage), findsNothing,
        reason: 'الصفحة فضلت مفتوحة بعد الحفظ — الزرار هيبقى لودنج للأبد');

    // بانر النجاح بيسيب مؤقت 3 ثواني.
    await tester.pump(const Duration(seconds: 4));
  });
}
