// عقد البيانات بين دالتي العهدة الجديدتين والشاشة.
//
// الأسماء هنا هي نفس أسماء الأعمدة اللي الدالتين بيرجّعوها في
// `supabase/migrations/202612272330_admin_rep_custody_stock_ledger.sql`.
// لو العمود اتغيّر في SQL وما اتغيّرش هنا، الشاشة هتقرا null بصمت — الاختبار
// ده بيمسكها قبل النشر.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/custody/domain/entities/custody_ledger_entry.dart';

void main() {
  test('حركة عهدة بضاعة: أعمدة الدالة تتقرا كلها', () {
    final CustodyStockMovement m = CustodyStockMovement.fromMap(
      <String, dynamic>{
        'movement_id': 'mv-1',
        'moved_at': '2026-12-27T12:10:00+02:00',
        'movement_type': 'transfer_in',
        'quantity': 4,
        'unit_cost': 85,
        'value': 340,
        'balance_after': 4318,
        'reference_type': 'custody_delivery',
        'notes': null,
      },
    );

    expect(m.id, 'mv-1');
    expect(m.movementType, 'transfer_in');
    expect(m.typeLabel, 'تحويل عهدة');
    expect(m.quantity, 4);
    expect(m.unitCost, 85);
    expect(m.value, 340);
    expect(m.balanceAfter, 4318);
    expect(m.isIncoming, isTrue);
  });

  test('حركة صادرة: الإشارة من الكمية', () {
    final CustodyStockMovement m = CustodyStockMovement.fromMap(
      <String, dynamic>{
        'movement_id': 'mv-2',
        'moved_at': '2026-12-27T21:15:00+02:00',
        'movement_type': 'return_out',
        'quantity': -2,
        'unit_cost': 20,
        'value': -40,
        'balance_after': 2778,
      },
    );

    expect(m.isIncoming, isFalse);
    expect(m.typeLabel, 'استرجاع بضاعة');
  });

  test('ملخص التحصيل: عدد العملاء والإجمالي', () {
    final CustodyCollectionSummary s = CustodyCollectionSummary.fromMap(
      <String, dynamic>{'customers_count': 3, 'collections_total': 1240},
    );

    expect(s.customersCount, 3);
    expect(s.collectionsTotal, 1240);
  });
}
