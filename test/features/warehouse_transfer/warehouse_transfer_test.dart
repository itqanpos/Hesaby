
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/warehouse_transfer/domain/entities/warehouse_option.dart';
import 'package:hesabi/features/warehouse_transfer/presentation/dialogs/warehouse_transfer_dialog.dart';

const WarehouseOption _main1 =
    WarehouseOption(id: 'wh-1', name: 'المخزن الرئيسي - المنصورة', kind: 'main');
const WarehouseOption _main2 =
    WarehouseOption(id: 'wh-2', name: 'مخزن طلخا', kind: 'main');
const WarehouseOption _custody =
    WarehouseOption(id: 'wh-3', name: 'عهدة المندوب', kind: 'rep_custody');

void main() {
  group('warehouse options', () {
    test('only main warehouses are selectable, and the other side is excluded',
        () {
      final List<WarehouseOption> options = WarehouseOption.selectable(
        <WarehouseOption>[_main1, _main2, _custody],
        excludeId: 'wh-1',
      );
      expect(options.map((WarehouseOption w) => w.id), <String>['wh-2']);
    });

    test('parses the rpc map', () {
      final WarehouseOption option = WarehouseOption.fromMap(
        <String, dynamic>{
          'id': 'wh-9',
          'name': 'مخزن',
          'kind': 'main',
          'branch_id': 'b-1',
        },
      );
      expect(option.id, 'wh-9');
      expect(option.isMain, isTrue);
      expect(option.branchId, 'b-1');
    });
  });

  group('line validation', () {
    test('a quantity over the available stock names the number', () {
      expect(WarehouseTransferDialog.lineError(5, 3), 'المتاح 3 فقط');
    });

    test('zero is rejected', () {
      expect(
        WarehouseTransferDialog.lineError(0, 3),
        'الكمية لازم تكون أكبر من صفر',
      );
    });

    test('a valid quantity passes', () {
      expect(WarehouseTransferDialog.lineError(2, 3), isNull);
    });
  });
}
