// باج طارق على 804: بادج الكمية على كارت الصنف في نقطة البيع كان بيفضل
// برقم قبل فاتورة الشراء لحد ما التطبيق يتعمل له reload كامل.
//
// السبب: `posStockMapProvider` كان بيقرا `inventoryBalancesProvider` بـ`read`،
// فمفيش ارتباط بينهم — إبطال المخزون بعد الفاتورة مكانش بيوصل للخريطة اللي
// البادج بيقرا منها. التست ده بيثبت إن الخريطة بقت **مشتقة**: أول ما المخزون
// يتغيّر ويتلغى، الخريطة (والبادج) بتتحدّث من غير reload.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/inventory/domain/entities/inventory_balance.dart';
import 'package:hesabi/features/inventory/presentation/providers/inventory_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_results_list.dart';

const String _branchId = 'branch-1';
const String _productId = 'product-1';

InventoryBalance _balance(double qty) => InventoryBalance(
      id: 'b1',
      companyId: 'c1',
      branchId: _branchId,
      productId: _productId,
      quantityOnHand: qty,
      averageCost: 20,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 19),
    );

/// مخزون قابل للتغيير من التست — بيلعب دور القاعدة بعد فاتورة الشراء.
class _MutableBalances extends InventoryBalancesNotifier {
  _MutableBalances(this._qty);

  double _qty;

  void setQty(double qty) => _qty = qty;

  @override
  Future<List<InventoryBalance>> build(String branchId) async =>
      <InventoryBalance>[_balance(_qty)];
}

void main() {
  test('البادج بيقرا المخزون الجديد بعد الإبطال — من غير reload', () async {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        inventoryBalancesProvider.overrideWith(() => _MutableBalances(26962)),
      ],
    );
    addTearDown(container.dispose);

    // الحالة اللي طارق بدأ بيها: 26,962.
    final Map<String, double> before =
        await container.read(posStockMapProvider(_branchId).future);
    expect(before[_productId], 26962);

    // فاتورة شراء 5 × 20.00 مؤكدة → المخزون بقى 26,967 + إبطال المخزون
    // (اللي `DataInvalidation.afterPurchase` بيعمله فعلًا).
    final _MutableBalances notifier =
        container.read(inventoryBalancesProvider(_branchId).notifier)
            as _MutableBalances;
    notifier.setQty(26967);
    container.invalidate(inventoryBalancesProvider(_branchId));

    // البادج بقى 26,967 — من غير أي reload للتطبيق.
    final Map<String, double> after =
        await container.read(posStockMapProvider(_branchId).future);
    expect(after[_productId], 26967,
        reason: 'خريطة مخزون نقطة البيع لازم تتبع إبطال المخزون');
  });
}
