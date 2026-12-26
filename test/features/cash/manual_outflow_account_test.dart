// الحركة اليدوية الصادرة: الافتراضي 1299 «حركات خزنة غير مصنفة» مش رأس المال،
// والواردة زي ما هي على 3101. اختيار المستخدم مايتلغيش لما يغيّر الاتجاه.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/widgets/add_cash_transaction_sheet.dart';

void main() {
  group('defaultCashCounterpartFor', () {
    test('الصادر → 5201 مصروفات عمومية (مش رأس المال)', () {
      expect(defaultCashCounterpartFor(CashDirection.outFlow), '5201');
    });

    test('الوارد → 3101 رأس المال زي قبل كده', () {
      expect(defaultCashCounterpartFor(CashDirection.inFlow), '3101');
    });
  });

  group('cashCounterpartAfterDirectionChange', () {
    test('من صادر لوارد وهو لسه على الافتراضي → 3101', () {
      expect(
        cashCounterpartAfterDirectionChange(
          current: '5201',
          next: CashDirection.inFlow,
        ),
        '3101',
      );
    });

    test('من وارد لصادر وهو لسه على الافتراضي → 5201', () {
      expect(
        cashCounterpartAfterDirectionChange(
          current: '3101',
          next: CashDirection.outFlow,
        ),
        '5201',
      );
    });

    test('المستخدم اختار حساب بنفسه (الرواتب 5301) → اختياره بيفضل', () {
      expect(
        cashCounterpartAfterDirectionChange(
          current: '5301',
          next: CashDirection.outFlow,
        ),
        '5301',
      );
      expect(
        cashCounterpartAfterDirectionChange(
          current: '5301',
          next: CashDirection.inFlow,
        ),
        '5301',
      );
    });
  });
}
