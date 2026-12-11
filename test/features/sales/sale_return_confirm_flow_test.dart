// test/features/sales/sale_return_confirm_flow_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/entities/sale_return.dart';
import 'package:hesabi/features/sales/domain/repositories/sales_repository.dart';
import 'package:hesabi/features/sales/presentation/dialogs/sale_return_dialog.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/shared/widgets/app_button.dart';

/// Records what the dialog asks the repository to do, so the test can assert on
/// the quantity the cashier typed rather than on how the dialog is drawn.
class _RecordingReturnsRepository implements ReturnsRepository {
  final List<List<SaleReturnItemDraft>> created = <List<SaleReturnItemDraft>>[];
  final List<String> confirmed = <String>[];

  @override
  Future<List<SaleReturn>> listReturns(
    String companyId, {
    String? branchId,
    String? saleId,
    String? status,
    int? limit,
  }) async =>
      const <SaleReturn>[];

  @override
  Future<List<SaleReturn>> listReturnsForSale(String saleId) async =>
      const <SaleReturn>[];

  @override
  Future<List<SaleReturnItem>> listReturnItems(String returnId) async =>
      const <SaleReturnItem>[];

  @override
  Future<Map<String, double>> returnableQuantities({
    required String companyId,
    required List<String> productIds,
  }) async =>
      <String, double>{};

  @override
  Future<SaleReturn> createReturn({
    required String companyId,
    required String branchId,
    String? saleId,
    String? customerId,
    required DateTime returnDate,
    required List<SaleReturnItemDraft> items,
    String refundMethod = 'credit_note',
    String? notes,
  }) async {
    created.add(items);
    return _draftReturn(saleId: saleId);
  }

  @override
  Future<SaleReturn> confirmReturn(String returnId) async {
    confirmed.add(returnId);
    return _draftReturn(saleId: 'sale-1');
  }

  SaleReturn _draftReturn({String? saleId}) => SaleReturn(
        id: 'return-1',
        companyId: 'company-1',
        branchId: 'branch-1',
        saleId: saleId,
        returnNumber: 'RET-0001',
        returnDate: DateTime(2026, 12, 11),
        status: ReturnStatus.draft,
        subtotal: 0,
        discount: 0,
        taxAmount: 0,
        total: 0,
        refundMethod: 'credit_note',
        createdAt: DateTime(2026, 12, 11),
        updatedAt: DateTime(2026, 12, 11),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  // The dialog formats its date with a locale-specific DateFormat.
  setUpAll(() async {
    await initializeDateFormatting('ar');
  });

  final DateTime now = DateTime(2026, 12, 11, 12);

  final Sale sale = Sale(
    id: 'sale-1',
    companyId: 'company-1',
    branchId: 'branch-1',
    saleDate: now,
    status: SaleStatus.confirmed,
    subtotal: 60,
    discount: 0,
    taxAmount: 0,
    total: 60,
    paidAmount: 60,
    paymentStatus: PaymentStatus.paid,
    customerId: 'customer-1',
    createdAt: now,
    updatedAt: now,
  );

  final Customer customer = Customer(
    id: 'customer-1',
    companyId: 'company-1',
    name: 'أحمد السيد',
    balance: 0,
    isActive: true,
    createdAt: now,
    updatedAt: now,
  );

  final SaleItem item = SaleItem(
    id: 'item-1',
    companyId: 'company-1',
    saleId: 'sale-1',
    productId: 'product-1',
    unitId: 'unit-1',
    quantity: 3,
    unitPrice: 20,
    lineTotal: 60,
    createdAt: now,
    updatedAt: now,
  );

  final Product product = Product(
    id: 'product-1',
    companyId: 'company-1',
    defaultUnitId: 'unit-1',
    name: 'منتج تجريبي',
    costPrice: 10,
    sellingPrice: 20,
    isActive: true,
    createdAt: now,
    updatedAt: now,
  );

  final Unit unit = Unit(
    id: 'unit-1',
    companyId: 'company-1',
    name: 'قطعة',
    isActive: true,
    createdAt: now,
    updatedAt: now,
  );

  testWidgets('typing a quantity and confirming sends both to the server',
      (WidgetTester tester) async {
    final _RecordingReturnsRepository repo = _RecordingReturnsRepository();
    // The dialog is tall; give it a phone-sized-but-tall window so the confirm
    // button is laid out where a real user would see it.
    tester.view.physicalSize = const Size(1100, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final Company company = Company(
      id: 'company-1',
      name: 'شركة اختبار',
      currency: 'EGP',
      timezone: 'Africa/Cairo',
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );

    final Branch branch = Branch(
      id: 'branch-1',
      companyId: 'company-1',
      name: 'الفرع الرئيسي',
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          returnsRepositoryProvider.overrideWithValue(repo),
          companyContextProvider.overrideWith(
            () => _FakeCompanyContext(
              CompanyContextState(
                status: CompanyContextStatus.ready,
                companies: <Company>[company],
                currentCompany: company,
                currentBranch: branch,
              ),
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) => TextButton(
                onPressed: () => showSaleReturnDialog(
                  context: context,
                  sale: sale,
                  saleItems: <SaleItem>[item],
                  customers: <Customer>[customer],
                  products: <Product>[product],
                  units: <Unit>[unit],
                ),
                child: const Text('فتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();

    // The quantity field starts at 0; type 2 into it.
    final Finder qty = find.byType(TextField).first;
    await tester.enterText(qty, '2');
    await tester.pumpAndSettle();
    expect(
      find.text('اختر كمية لإرجاعها من بند واحد على الأقل.'),
      findsNothing,
      reason: 'a typed quantity must clear the "choose a quantity" warning',
    );

    // A cash sale has no customer, so the default «خصم من الرصيد» is refused;
    // pick the method a cashier would use for a cash sale.
    await tester.tap(find.text('بدون استرداد'));
    await tester.pumpAndSettle();

    final Finder confirmLabel = find.text('حفظ وتأكيد');
    await tester.ensureVisible(confirmLabel);
    await tester.pumpAndSettle();
    final Finder confirmButton = find.ancestor(
      of: confirmLabel,
      matching: find.byType(AppButton),
    );
    await tester.tap(confirmButton.first);
    await tester.pumpAndSettle();

    expect(repo.created, hasLength(1), reason: 'createReturn should run once');
    expect(repo.created.single.single.quantity, 2,
        reason: 'the typed quantity must reach the server, not the default 1');
    expect(repo.confirmed, <String>['return-1'],
        reason: 'confirmReturn must run right after the create');
  });
}

class _FakeCompanyContext extends CompanyContextNotifier {
  _FakeCompanyContext(this._state);

  final CompanyContextState _state;

  @override
  CompanyContextState build() => _state;
}
