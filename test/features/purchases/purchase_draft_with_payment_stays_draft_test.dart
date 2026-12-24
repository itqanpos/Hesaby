// «حفظ كمسودة» لازم يفضل مسودة — حتى لو فيه مبلغ مدفوع.
//
// الباج (24 ديسمبر): زرار مكتوب عليه «حفظ كمسودة» كان بيبعت الشراء لمسار
// الدفع، والدالة في القاعدة كانت بتختم بـ status = 'confirmed' لكل نداء،
// فالمسودة تتحول مؤكدة وتطلع فلوس من الدرج قبل التأكيد.
//
// التست ده بيقفل عقد العميل: المسودة بتتبعت بـ'draft' والمبلغ المدفوع بيتحفظ
// زي ما هو، والتأكيد بيتبعت بـ'confirmed'.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase.dart';
import 'package:hesabi/features/purchases/domain/repositories/purchase_repository.dart';
import 'package:hesabi/features/purchases/presentation/providers/purchase_providers.dart';

final DateTime _d = DateTime(2026, 12, 24);

final Company _company = Company(
  id: 'co1',
  name: 'شركة',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: _d,
  updatedAt: _d,
);

final Branch _branch = Branch(
  id: 'br1',
  companyId: 'co1',
  name: 'فرع',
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

/// بيسجّل اللي العميل بعته، ويرجّع فاتورة بنفس الحالة.
class _RecordingPurchaseRepo implements PurchaseRepository {
  String? status;
  double? paidAmount;
  int confirmCalls = 0;

  @override
  Future<Purchase> createPurchase({
    required String companyId,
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
    this.status = status;
    this.paidAmount = paidAmount;
    return Purchase(
      id: 'pu1',
      companyId: companyId,
      branchId: branchId,
      supplierId: supplierId,
      purchaseDate: purchaseDate,
      status: status,
      subtotal: 1000,
      discount: 0,
      taxAmount: 0,
      total: 1000,
      createdAt: _d,
      updatedAt: _d,
    );
  }

  @override
  Future<Purchase> confirmPurchase(String purchaseId) async {
    confirmCalls++;
    return Purchase(
      id: purchaseId,
      companyId: 'co1',
      branchId: 'br1',
      supplierId: 'sup1',
      purchaseDate: _d,
      status: 'confirmed',
      subtotal: 1000,
      discount: 0,
      taxAmount: 0,
      total: 1000,
      createdAt: _d,
      updatedAt: _d,
    );
  }

  @override
  Future<List<Purchase>> listPurchases(
    String companyId, {
    String? branchId,
    String? status,
    int? limit,
  }) async =>
      <Purchase>[];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

void main() {
  late _RecordingPurchaseRepo repo;
  late ProviderContainer container;

  setUp(() {
    repo = _RecordingPurchaseRepo();
    container = ProviderContainer(
      overrides: <Override>[
        companyContextProvider.overrideWith(_FakeCtx.new),
        purchaseRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);
  });

  test('مسودة بمبلغ مدفوع بتتبعت draft وتفضل draft', () async {
    final Purchase saved =
        await container.read(purchasesProvider.notifier).createPurchase(
              branchId: 'br1',
              supplierId: 'sup1',
              purchaseDate: _d,
              paidAmount: 250,
              status: 'draft',
            );

    expect(repo.status, 'draft', reason: 'المسودة اتبعتت بحالة غلط');
    expect(repo.paidAmount, 250, reason: 'المبلغ المدفوع مشي مع المسودة');
    expect(saved.status, 'draft', reason: 'المسودة رجعت مؤكدة');
    expect(repo.confirmCalls, 0, reason: 'مفيش تأكيد في مسار المسودة');
  });

  test('«حفظ وتأكيد» بيتبعت confirmed', () async {
    final Purchase saved =
        await container.read(purchasesProvider.notifier).createPurchase(
              branchId: 'br1',
              supplierId: 'sup1',
              purchaseDate: _d,
              paidAmount: 250,
              status: 'confirmed',
            );

    expect(repo.status, 'confirmed');
    expect(saved.status, 'confirmed');
  });
}
