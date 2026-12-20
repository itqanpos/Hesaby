// المسار الحقيقي: تأكيد فاتورة شراء من PurchasesNotifier → إبطال المزوّدات →
// شارة الكمية في نقطة البيع.
//
// البلاغ (طارق): أرز 88 في نقطة البيع، فاتورة شراء +24 واعتمادها، والشارة فضلت
// 88 لحد reload (بعدها بقت 112).
//
// السبب: `afterPurchaseFromNotifier` كان بيبطّل `purchasesProvider` الأول —
// والـnotifier اللي بيناديها هو نفسه — فبيرمي «a provider cannot depend on
// itself» ويمنع باقي القايمة (ومنها شارة المخزن وشارة نقطة البيع) من إنها
// تتنفّض.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase.dart';
import 'package:hesabi/features/purchases/domain/repositories/purchase_repository.dart';
import 'package:hesabi/features/purchases/presentation/providers/purchase_providers.dart';
import 'package:hesabi/features/warehouse_transfer/domain/entities/warehouse_option.dart';
import 'package:hesabi/features/warehouses/data/pos_warehouse_repository.dart';
import 'package:hesabi/features/warehouses/presentation/providers/pos_warehouse_provider.dart';

final DateTime _d = DateTime(2026, 12, 20);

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

const WarehouseOption _warehouse = WarehouseOption(
  id: 'wh1',
  name: 'المخزن الرئيسي',
  kind: 'main',
  isDefault: true,
);

final Purchase _purchase = Purchase(
  id: 'pu1',
  companyId: 'co1',
  branchId: 'br1',
  supplierId: 'sup1',
  purchaseDate: _d,
  status: 'confirmed',
  subtotal: 624,
  discount: 0,
  taxAmount: 0,
  total: 624,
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

/// نفس الرقم اللي `warehouse_balances` هترجّعه من القاعدة.
class _FakeStockRepo implements PosWarehouseRepository {
  double quantity = 88;

  @override
  Future<List<WarehouseOption>> listBranchWarehouses({
    required String companyId,
    required String branchId,
  }) async =>
      <WarehouseOption>[_warehouse];

  @override
  Future<Map<String, double>?> stockMap(String warehouseId) async =>
      <String, double>{'p1': quantity};

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _FakePurchaseRepo implements PurchaseRepository {
  @override
  Future<Purchase> confirmPurchase(String purchaseId) async => _purchase;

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
  test('تأكيد الشراء من الـnotifier بيحدّث شارة نقطة البيع', () async {
    final _FakeStockRepo stock = _FakeStockRepo();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        companyContextProvider.overrideWith(_FakeCtx.new),
        posWarehouseRepositoryProvider.overrideWithValue(stock),
        purchaseRepositoryProvider.overrideWithValue(_FakePurchaseRepo()),
      ],
    );
    addTearDown(container.dispose);

    final ProviderSubscription<AsyncValue<Map<String, double>>> sub =
        container.listen<AsyncValue<Map<String, double>>>(
      posStockMapProvider('br1'),
      (_, __) {},
    );
    addTearDown(sub.close);

    expect(
      (await container.read(posStockMapProvider('br1').future))['p1'],
      88,
    );

    // الاعتماد: القاعدة بقت 112، والشاشة بتنادي نفس المسار بتاعها.
    stock.quantity = 112;
    await container.read(purchasesProvider.notifier).confirmPurchase('pu1');

    expect(
      (await container.read(posStockMapProvider('br1').future))['p1'],
      112,
      reason: 'الشارة فضلت على الرقم القديم بعد تأكيد الشراء',
    );
  });
}
