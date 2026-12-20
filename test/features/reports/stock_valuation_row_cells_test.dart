// صف تقييم المخزون لازم يضرب صح: الكمية المعروضة × المتوسط المعروض =
// القيمة المعروضة.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/reports/presentation/widgets/stock_valuation_row_cells.dart';

double _parse(String text) => double.parse(text.replaceAll(',', ''));

void _expectFoots({
  required double qty,
  required double avg,
  required double value,
}) {
  final StockValuationRowCells cells = StockValuationRowCells.build(
    quantityOnHand: qty,
    averageCost: avg,
    totalValue: value,
  );
  final double shownQty = _parse(cells.quantityText);
  final double shownAvg = _parse(cells.unitCostText);
  final double shownValue = (value * 100).roundToDouble() / 100;
  expect(
    (shownQty * shownAvg - shownValue).abs() < 0.005,
    isTrue,
    reason: '${cells.quantityText} × ${cells.unitCostText} = '
        '${shownQty * shownAvg} ≠ $shownValue',
  );
}

void main() {
  test('كمية صحيحة ومتوسط 4 خانات زي الأول', () {
    final StockValuationRowCells cells = StockValuationRowCells.build(
      quantityOnHand: 26981,
      averageCost: 10.005,
      totalValue: 26981 * 10.005,
    );
    expect(cells.quantityText, '26,981');
    expect(cells.unitCostText, '10.0050');
    _expectFoots(qty: 26981, avg: 10.005, value: 26981 * 10.005);
  });

  test('كمية بكسر كيلو (4 خانات) بتظهر بدقتها والصف بيضرب صح', () {
    final StockValuationRowCells cells = StockValuationRowCells.build(
      quantityOnHand: 1.2345,
      averageCost: 100,
      totalValue: 123.45,
    );
    expect(cells.quantityText, '1.2345');
    expect(cells.unitCostText, '100.0000');
    _expectFoots(qty: 1.2345, avg: 100, value: 123.45);
  });

  test('متوسط مرجّح بين فرعين بكسر أطول من 4 خانات: الصف بيضرب صح', () {
    const double qty = 3000;
    const double value = 30015.37;
    _expectFoots(qty: qty, avg: 10.005123, value: value);
  });

  test('كمية كسرية كبيرة: الصف بيضرب صح', () {
    const double qty = 1000000;
    const double value = 30015.37;
    _expectFoots(qty: qty, avg: 0.03, value: value);
  });

  test('كمية صفر: المتوسط بيتعرض زي ما هو ومفيش قسمة', () {
    final StockValuationRowCells cells = StockValuationRowCells.build(
      quantityOnHand: 0,
      averageCost: 12.5,
      totalValue: 0,
    );
    expect(cells.quantityText, '0');
    expect(cells.unitCostText, '12.5000');
  });

  test('كسر عشري بسيط (2.5 كجم) زي ما هو', () {
    final StockValuationRowCells cells = StockValuationRowCells.build(
      quantityOnHand: 2.5,
      averageCost: 40,
      totalValue: 100,
    );
    expect(cells.quantityText, '2.5');
    expect(cells.unitCostText, '40.0000');
  });
}
