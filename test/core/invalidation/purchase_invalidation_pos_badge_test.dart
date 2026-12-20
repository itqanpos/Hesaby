import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/invalidation/data_invalidation.dart';
import 'package:hesabi/features/inventory/domain/entities/inventory_balance.dart';
import 'package:hesabi/features/inventory/presentation/providers/inventory_providers.dart';
import 'package:hesabi/features/warehouses/presentation/providers/pos_warehouse_provider.dart';

/// كمية الصنف في نقطة البيع كانت بتفضل على رقم قبل الشراء لحد reload كامل.
/// الشارة بتقرا `warehouse_balances` (رصيد المخزن المختار) مش رصيد الفرع،
/// ومسار الشراء كان بينفّض رصيد الفرع بس. الاختبار ده بيقفل الحالتين.
/// رصيد واحد بيرجّع الكمية اللي بنقراها من المتغيّر في الاختبار.
class _FakeBalances extends InventoryBalancesNotifier {
  _FakeBalances(this.quantity, this.date);

  final double Function() quantity;
  final DateTime date;

  @override
  Future<List<InventoryBalance>> build(String branchId) async =>
      <InventoryBalance>[
        InventoryBalance(
          id: 'b1',
          companyId: 'co1',
          branchId: branchId,
          productId: 'p1',
          quantityOnHand: quantity(),
          averageCost: 26,
          createdAt: date,
          updatedAt: date,
        ),
      ];
}

void main() {
  testWidgets('بعد تأكيد الشراء شارة المخزن في نقطة البيع بتتنفّض',
      (WidgetTester tester) async {
    late WidgetRef capturedRef;
    int stockCalls = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          warehouseStockProvider.overrideWith(
            (Ref ref, String warehouseId) async {
              stockCalls++;
              return <String, double>{'p1': 40};
            },
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (BuildContext context, WidgetRef ref, _) {
                capturedRef = ref;
                ref.watch(warehouseStockProvider('w1'));
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(stockCalls, 1);

    // ده اللي شاشة الشراء بتعمله بعد ما التأكيد ينجح.
    DataInvalidation.afterPurchase(capturedRef);
    await tester.pumpAndSettle();

    expect(stockCalls, 2, reason: 'شارة المخزن ما اتحدثتش بعد الشراء');
  });

  test('خريطة كميات نقطة البيع بتتبع الأرصدة بعد invalidate', () async {
    final DateTime d = DateTime(2026, 12, 20);
    double quantity = 40;

    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        inventoryBalancesProvider.overrideWith(
          () => _FakeBalances(() => quantity, d),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect((await container.read(posStockMapProvider('br1').future))['p1'], 40);

    quantity = 64;
    container.invalidate(inventoryBalancesProvider('br1'));

    expect((await container.read(posStockMapProvider('br1').future))['p1'], 64);
  });
}
