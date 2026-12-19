// الصنف اللي مالوش حد أدنى (null أو صفر) مش «مخزون منخفض»: مفيش حد اتعداه.
// الدالة على السيرفر بترجّعه لأنه رصيده صفر، فالتقرير والعدّاد في اللوحة
// كانوا بيعدّوا كل أصناف الشركة (1114 صف في شركة الاختبار).

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/reports/data/datasources/reports_remote_datasource.dart';
import 'package:hesabi/features/reports/data/repositories/reports_inventory_queries.dart';
import 'package:hesabi/features/reports/data/repositories/reports_queries_base.dart';
import 'package:hesabi/features/reports/domain/entities/inventory_reports.dart';
import 'package:hesabi/features/reports/domain/repositories/reports_repository.dart';

class _FakeRemote extends ReportsRemoteDataSource {
  _FakeRemote(this.rows) : super(null);

  final List<Map<String, dynamic>> rows;

  @override
  Future<List<Map<String, dynamic>>> reportLowStock({
    required String companyId,
    required String? branchId,
  }) async =>
      rows;
}

class _Repo extends ReportsQueriesBase with InventoryReportQueries
    implements ReportsRepository {
  const _Repo(super.remoteDataSource);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> row({
  required String id,
  required double qty,
  Object? minStock,
}) =>
    <String, dynamic>{
      'product_id': id,
      'product_name': 'صنف $id',
      'quantity_on_hand': qty,
      'min_stock': minStock,
    };

void main() {
  test('الحد الأدنى صفر أو null مش بيتحسب مخزون منخفض', () async {
    final _Repo repo = _Repo(_FakeRemote(<Map<String, dynamic>>[
      row(id: 'a', qty: 0, minStock: 0),
      row(id: 'b', qty: 0),
      row(id: 'c', qty: 3, minStock: 5),
      row(id: 'd', qty: 0, minStock: 2),
    ]));

    final List<LowStockItem> items = await repo.getLowStockItems(
      companyId: 'co1',
      productNames: const <String, String>{},
      unitNames: const <String, String>{},
    );

    expect(items.map((LowStockItem i) => i.productId), <String>['c', 'd']);
    expect(items.every((LowStockItem i) => i.minStock > 0), isTrue);
  });

  test('الصنف اللي تحت حده الأدنى لسه ظاهر بكسره', () async {
    final _Repo repo = _Repo(_FakeRemote(<Map<String, dynamic>>[
      row(id: 'x', qty: 4, minStock: 10),
    ]));

    final List<LowStockItem> items = await repo.getLowStockItems(
      companyId: 'co1',
      productNames: const <String, String>{},
      unitNames: const <String, String>{},
    );

    expect(items.single.deficit, 6);
  });
}
