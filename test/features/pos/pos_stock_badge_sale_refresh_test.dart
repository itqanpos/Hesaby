// شارة المخزون في نقطة البيع بعد إتمام البيع.
//
// باج 815 (طارق): بعد بيع، رصيد المخزن في القاعدة نزل 26960 → 26959 والشارة
// فضلت على الرقم القديم لحد reload. السبب: البيع كان بينفّض رصيد الفرع
// (`inventoryBalancesProvider`) بس، والشارة بقت بتقرا رصيد المخزن المختار
// (`warehouseStockProvider` ← `warehouse_balances`)، والـprovider ده مكانش
// بيتنفّض خالص من مسار البيع.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/invalidation/data_invalidation.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/warehouse_transfer/domain/entities/warehouse_option.dart';
import 'package:hesabi/features/warehouses/presentation/providers/pos_warehouse_provider.dart';

final DateTime _fixedDate = DateTime.utc(2026, 12, 19);

const WarehouseOption _warehouse = WarehouseOption(
  id: 'w1',
  name: 'مخزن تجربة QA',
  kind: 'main',
  branchId: 'b1',
  isDefault: true,
);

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
          createdAt: _fixedDate,
          updatedAt: _fixedDate,
        ),
        currentBranch: Branch(
          id: 'b1',
          companyId: 'co1',
          name: 'الفرع',
          isActive: true,
          createdAt: _fixedDate,
          updatedAt: _fixedDate,
        ),
      );
}

class _FakeWarehouse extends PosWarehouseController {
  @override
  Future<PosWarehouseState> build(PosWarehouseScope arg) async =>
      const PosWarehouseState(
        warehouses: <WarehouseOption>[_warehouse],
        selected: _warehouse,
      );
}

/// بيلعب دور أي notifier بيعمل البيع أو تأكيد المرتجع.
class _Probe extends Notifier<int> {
  @override
  int build() => 0;

  void afterSale() => DataInvalidation.afterSaleFromNotifier(ref);

  void afterStockMovement() =>
      DataInvalidation.afterStockMovementFromNotifier(ref);
}

final NotifierProvider<_Probe, int> _probeProvider =
    NotifierProvider<_Probe, int>(_Probe.new);

void main() {
  late double quantity;

  ProviderContainer makeContainer() {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        companyContextProvider.overrideWith(_FakeCompanyContext.new),
        posWarehouseProvider.overrideWith(_FakeWarehouse.new),
        warehouseStockProvider.overrideWith(
          (Ref ref, String warehouseId) async => <String, double>{
            'p1': quantity,
          },
        ),
      ],
    );
    // الشارة على الشاشة بتفضل ماسكة الـprovider، فالتست بيمسكه برضه.
    container.listen<AsyncValue<Map<String, double>?>>(
      warehouseStockProvider('w1'),
      (AsyncValue<Map<String, double>?>? previous,
          AsyncValue<Map<String, double>?> next) {},
      fireImmediately: true,
    );
    return container;
  }

  test('البيع بينفّض رصيد المخزن المختار — الشارة بتتحدث فورًا', () async {
    quantity = 26960;
    final ProviderContainer container = makeContainer();
    addTearDown(container.dispose);

    expect(
      (await container.read(warehouseStockProvider('w1').future))!['p1'],
      26960,
    );
    expect(
      (await container.read(posStockMapProvider('b1').future))['p1'],
      26960,
    );

    // البيع كتب حركة مخزون: القاعدة بقت 26959.
    quantity = 26959;
    container.read(_probeProvider.notifier).afterSale();

    expect(
      (await container.read(warehouseStockProvider('w1').future))!['p1'],
      26959,
      reason: 'البيع لازم ينفّض رصيد المخزن المختار مش رصيد الفرع بس',
    );
    expect(
      (await container.read(posStockMapProvider('b1').future))['p1'],
      26959,
      reason: 'الشارة على كارت الصنف لازم تبقى على الكمية الجديدة',
    );
  });

  test('أي حركة مخزون (مرتجع/تحويل/جرد) بتنفّض رصيد المخزن برضه', () async {
    quantity = 40;
    final ProviderContainer container = makeContainer();
    addTearDown(container.dispose);

    expect(
      (await container.read(warehouseStockProvider('w1').future))!['p1'],
      40,
    );

    quantity = 42;
    container.read(_probeProvider.notifier).afterStockMovement();

    expect(
      (await container.read(warehouseStockProvider('w1').future))!['p1'],
      42,
    );
  });
}
