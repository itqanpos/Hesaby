// test/features/sales/sale_invoice_flow_parity_test.dart
//
// فاتورة واحدة، أربع شاشات: البيع، تفاصيل الفاتورة، طريقة الدفع، وإعادة الطباعة.
// الاختبار بيمشي على نفس المسار اللي الشاشة بتمشي عليه فعلًا (SalesNotifier
// createSale ثم confirmSale على نفس المستودع)، وبيقرا نفس الصف المؤكد اللي
// السيرفر رجّعه — مش بيبني أرقام من دماغه.
//
// اللي بيمنعه: الإيصال اللي بيتطبع وقت البيع كان بيحسب الرصيد من نسخة السلة
// (`customerBalance + total - paid`)، بينما شاشة الفاتورة وإعادة الطباعة
// بيقروا snapshot الفاتورة. لو نسخة السلة أقدم من صف العميل، العميل بياخد
// رصيد على الإيصال ورصيد تاني على نفس الفاتورة.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/utils/formatters.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/notifications/presentation/providers/notifications_live_provider.dart';
import 'package:hesabi/features/pos/domain/receipt_balance.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/entities/sale_payment.dart';
import 'package:hesabi/features/sales/domain/entities/sale_return.dart';
import 'package:hesabi/features/sales/domain/repositories/sales_repository.dart';
import 'package:hesabi/features/sales/presentation/pages/sale_detail_page.dart';
import 'package:hesabi/features/sales/presentation/providers/customers_live_provider.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/features/sales/presentation/services/sale_print_actions.dart';
import 'package:hesabi/features/sales/presentation/seller_names.dart';

final DateTime _at = DateTime(2026, 12, 12, 18);

/// العميل عليه 50 من فاتورة قديمة، والفاتورة دي 100 مدفوعة بالكامل.
/// الداتابيز بتجمّد: السابق 50، المطلوب 150، الجديد 50.
Sale _sale({required bool confirmed}) {
  return Sale(
    id: 'sale-1',
    companyId: 'company-1',
    branchId: 'branch-1',
    saleDate: _at,
    status: confirmed ? SaleStatus.confirmed : SaleStatus.draft,
    subtotal: 100,
    discount: 0,
    taxAmount: 0,
    total: 100,
    paidAmount: confirmed ? 100 : 0,
    paymentStatus: confirmed ? PaymentStatus.paid : PaymentStatus.unpaid,
    createdAt: _at,
    updatedAt: _at,
    customerId: 'customer-1',
    invoiceNumber: confirmed ? 'INV-TEST-1' : null,
    previousBalance: confirmed ? 50 : null,
    totalRequired: confirmed ? 150 : null,
    newBalance: confirmed ? 50 : null,
    balanceSnapshotAt: confirmed ? _at : null,
  );
}

SaleItem _item() => SaleItem(
      id: 'item-1',
      companyId: 'company-1',
      saleId: 'sale-1',
      productId: 'product-1',
      productName: 'أرز',
      unitId: 'unit-1',
      quantity: 1,
      unitPrice: 100,
      lineTotal: 100,
      createdAt: _at,
      updatedAt: _at,
    );

Customer _customer() => Customer(
      id: 'customer-1',
      companyId: 'company-1',
      name: 'عميل',
      // نسخة السلة من الرصيد قديمة: صفر، بينما السيرفر عنده 50.
      balance: 0,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

/// نفس المستودع اللي الشاشة بتستخدمه، بيرجّع الصف المؤكد اللي السيرفر بيعمله:
/// snapshot مجمّد + سطر دفع واحد.
class _FakeSalesRepository implements SalesRepository {
  _FakeSalesRepository();

  int createCalls = 0;

  String? lastClientUuid;
  int confirmCalls = 0;
  double? lastPaidAmount;
  List<SalePayment> lastPayments = const <SalePayment>[];

  @override
  Future<Sale> createSale({
    required String companyId,
    required String branchId,
    String? customerId,
    required DateTime saleDate,
    List<SaleItemDraft> items = const <SaleItemDraft>[],
    String? invoiceNumber,
    double discount = 0,
    double taxAmount = 0,
    double paidAmount = 0,
    String? notes,
    List<SalePayment> payments = const <SalePayment>[],
    String? clientUuid,
  }) async {
    createCalls++;
    lastPaidAmount = paidAmount;
    lastPayments = payments;
    lastClientUuid = clientUuid;
    return _sale(confirmed: false);
  }

  @override
  Future<String?> findIdByClientUuid({
    required String companyId,
    required String clientUuid,
  }) async =>
      null;

  @override
  Future<Sale> confirmSale(String saleId) async {
    confirmCalls++;
    return _sale(confirmed: true);
  }

  @override
  Future<Sale> getSale(String saleId) async => _sale(confirmed: true);

  @override
  Future<List<Sale>> listSales(
    String companyId, {
    String? branchId,
    String? status,
    int? limit,
  }) async =>
      <Sale>[_sale(confirmed: true)];

  @override
  Future<List<Sale>> listSalesPage({
    required String companyId,
    required int offset,
    required int pageSize,
    String? branchId,
    String? status,
    String? paymentStatus,
    String? search,
    DateTime? fromDate,
    DateTime? toDate,
    bool excludeDrafts = false,
  }) async =>
      offset == 0 ? <Sale>[_sale(confirmed: true)] : const <Sale>[];

  @override
  Future<List<SaleItem>> listSaleItems(String saleId) async => <SaleItem>[_item()];

  @override
  Future<List<SalePayment>> listSalePayments(String saleId) async =>
      <SalePayment>[const SalePayment(amount: 100, method: 'cash')];

  @override
  Future<Map<String, double>> paidTotalsBySale(String companyId) async =>
      const <String, double>{};

  @override
  Future<Map<String, double>> confirmedReturnsBySale(String companyId) async =>
      const <String, double>{};

  @override
  Future<Sale> cancelSale(String saleId) async => _sale(confirmed: false);

  int deleteDraftCalls = 0;
  String? lastDeletedDraftId;

  /// لما تكون true، الحذف بيرمي زي القاعدة لما الصف مش مسودة.
  bool failDeleteDraft = false;

  /// المسودة اللي المستودع بيرجّعها لمنع التكرار.
  Sale? draftToReturn;

  @override
  Future<void> deleteDraft(String saleId) async {
    deleteDraftCalls++;
    lastDeletedDraftId = saleId;
    if (failDeleteDraft) {
      throw const SaleException(
        type: SalesFailureType.unauthorized,
        cause: 'المسودة مش موجودة أو مش مسموح تحذفها.',
      );
    }
  }

  @override
  Future<Sale?> findDraftByInvoiceNumber({
    required String companyId,
    required String invoiceNumber,
  }) async =>
      draftToReturn;

  @override
  Future<Sale> updateDraft({
    required String saleId,
    required String companyId,
    required String branchId,
    String? customerId,
    required DateTime saleDate,
    List<SaleItemDraft> items = const <SaleItemDraft>[],
    String? invoiceNumber,
    double discount = 0,
    double taxAmount = 0,
    double paidAmount = 0,
    String? notes,
    List<SalePayment> payments = const <SalePayment>[],
  }) async =>
      _sale(confirmed: false);
}

class _FakeReturnsRepository implements ReturnsRepository {
  @override
  Future<List<SaleReturn>> listReturnsForSale(String saleId) async =>
      const <SaleReturn>[];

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
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _Customers extends CustomersNotifier {  @override
  Future<List<Customer>> build() async => <Customer>[_customer()];
}

class _Products extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => const <Product>[];
}

class _Units extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => const <Unit>[];
}

class _Auth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _CompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[
          Company(
            id: 'company-1',
            name: 'شركة',
            currency: 'EGP',
            timezone: 'Africa/Cairo',
            isActive: true,
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 1),
          ),
        ],
        currentCompany: Company(
          id: 'company-1',
          name: 'شركة',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          isActive: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
        branches: <Branch>[
          Branch(
            id: 'branch-1',
            companyId: 'company-1',
            name: 'فرع',
            isActive: true,
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 1),
          ),
        ],
        currentBranch: Branch(
          id: 'branch-1',
          companyId: 'company-1',
          name: 'فرع',
          isActive: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );
}

List<Override> _overrides(_FakeSalesRepository repo) => <Override>[
      salesRepositoryProvider.overrideWithValue(repo),
      salesCacheServiceProvider.overrideWith((Ref ref) async => null),
      // الصفحة بتسأل عن المرتجعات كمان؛ المستودع الحقيقي محتاج شبكة.
      returnsRepositoryProvider.overrideWithValue(_FakeReturnsRepository()),
      customersProvider.overrideWith(_Customers.new),
      productsProvider.overrideWith(_Products.new),
      unitsProvider.overrideWith(_Units.new),
      authProvider.overrideWith(_Auth.new),
      companyContextProvider.overrideWith(_CompanyContext.new),
      saleSellerNamesProvider.overrideWithValue(const <String, String>{}),
      notificationsLiveProvider.overrideWithValue(null),
      customersLiveProvider.overrideWithValue(null),
    ];

void main() {
  testWidgets('فاتورة واحدة: البيع والتفاصيل والدفع وإعادة الطباعة بأرقام واحدة',
      (WidgetTester tester) async {
    final _FakeSalesRepository repo = _FakeSalesRepository();
    final ProviderContainer container =
        ProviderContainer(overrides: _overrides(repo));
    addTearDown(container.dispose);

    // 1) البيع: نفس الاستدعاءات اللي شاشة الدفع بتعملها.
    await container.read(salesProvider.future);
    final Sale draft = await container.read(salesProvider.notifier).createSale(
          branchId: 'branch-1',
          customerId: 'customer-1',
          saleDate: _at,
          items: <SaleItemDraft>[
            SaleItemDraft(
              productId: 'product-1',
              unitId: 'unit-1',
              quantity: 1,
              unitPrice: 100,
            ),
          ],
          paidAmount: 100,
          payments: <SalePayment>[const SalePayment(amount: 100, method: 'cash')],
        );
    final Sale confirmed =
        await container.read(salesProvider.notifier).confirmSale(draft.id);

    expect(repo.createCalls, 1);
    expect(repo.confirmCalls, 1);
    expect(confirmed.hasBalanceSnapshot, isTrue,
        reason: 'السيرفر بيرجّع الصف المؤكد ومعاه الـsnapshot');

    // 2) إيصال البيع: نفس القاعدة اللي الشاشة بتستخدمها، مع نسخة سلة قديمة
    // (رصيد صفر) — الحساب القديم كان هيطلّع 0 و0.
    final ReceiptBalance checkoutFigures = receiptBalanceFor(
      hasCustomer: true,
      confirmedSale: confirmed,
      cartCustomerBalance: _customer().balance,
      saleTotal: confirmed.total,
      settledAmount: confirmed.paidAmount,
    );
    expect(checkoutFigures.previousBalance, 50,
        reason: 'رصيد السلة القديم مينفعش يغلب snapshot الفاتورة');
    expect(checkoutFigures.newBalance, 50);

    // 3) إعادة الطباعة: نفس الدالة اللي زرار الطباعة بينادي عليها.
    late WidgetRef capturedRef;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              return Consumer(
                builder: (BuildContext context, WidgetRef ref, Widget? child) {
                  capturedRef = ref;
                  return SaleDetailPage(saleId: 'sale-1');
                },
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final Receipt reprint = await buildReprintReceipt(
      ref: capturedRef,
      sale: confirmed,
      items: <SaleItem>[_item()],
      customerName: 'عميل',
      productNames: const <String, String>{},
      unitNames: const <String, String>{},
    );

    expect(reprint.previousBalance, checkoutFigures.previousBalance);
    expect(reprint.newBalance, checkoutFigures.newBalance);
    expect(reprint.total, confirmed.total);
    expect(reprint.paidAmount, confirmed.paidAmount);
    expect(reprint.payments, hasLength(1));
    expect(reprint.payments.first.method, 'cash');

    // 4) الشاشة: نفس الرقمين ظاهرين، ومفيش «آجل» ولا «طريقة الدفع غير مسجّلة»
    // على فاتورة مدفوعة بسطر دفع موجود.
    expect(find.text(AppFormatters.money(150)), findsWidgets,
        reason: 'المطلوب = السابق 50 + الفاتورة 100');
    expect(find.text(AppFormatters.money(50)), findsWidgets,
        reason: 'الرصيد الجديد من نفس الـsnapshot');
    expect(find.text('طريقة الدفع غير مسجّلة'), findsNothing);
    expect(find.text('آجل'), findsNothing);
  });

  test('حذف المسودة بينادي المستودع بالمعرّف الصح', () async {
    final _FakeSalesRepository repo = _FakeSalesRepository();
    final ProviderContainer container =
        ProviderContainer(overrides: _overrides(repo));
    addTearDown(container.dispose);
    await container.read(salesProvider.future);

    await container.read(salesProvider.notifier).deleteDraft('sale-9');

    expect(repo.deleteDraftCalls, 1);
    expect(repo.lastDeletedDraftId, 'sale-9');
  });

  test('لو الحذف اترفض (فاتورة مش مسودة) الخطأ بيوصل للمستخدم', () async {
    final _FakeSalesRepository repo = _FakeSalesRepository()
      ..failDeleteDraft = true;
    final ProviderContainer container =
        ProviderContainer(overrides: _overrides(repo));
    addTearDown(container.dispose);
    await container.read(salesProvider.future);

    await expectLater(
      container.read(salesProvider.notifier).deleteDraft('sale-1'),
      throwsA(isA<SaleException>()),
    );
  });

  test('رقم فاتورة موجود في مسودة: المستودع بيرجّعها عشان تفتح', () async {
    final _FakeSalesRepository repo = _FakeSalesRepository()
      ..draftToReturn = _sale(confirmed: false);
    final ProviderContainer container =
        ProviderContainer(overrides: _overrides(repo));
    addTearDown(container.dispose);
    await container.read(salesProvider.future);

    final Sale? existing = await container
        .read(salesProvider.notifier)
        .findDraftByInvoiceNumber('INV-77');

    expect(existing?.id, 'sale-1');
  });
}
