// متوسط تكلفة الوحدة بيتخزن بـ4 خانات عشرية. عرضه بخانتين كان بيخلي
// العملية الحسابية المرئية غلط: الكمية × المتوسط المعروض ≠ القيمة المعروضة.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/utils/formatters.dart';

void main() {
  test('متوسط التكلفة بيتعرض بدقة التخزين', () {
    expect(AppFormatters.unitCost(10.005), '10.0050');
    expect(AppFormatters.unitCost(12.5), '12.5000');
    expect(AppFormatters.unitCost(0), '0.0000');
    expect(AppFormatters.unitCost(1234.5678), '1,234.5678');
  });

  test('الضرب في المعروض بيطابق القيمة المعروضة', () {
    const double qty = 26981;
    const double avg = 10.005;
    final String shownCost = AppFormatters.unitCost(avg);
    final double shownAvg = double.parse(shownCost.replaceAll(',', ''));
    // القيمة اللي التقرير بيعرضها = الكمية × المتوسط الحقيقي.
    final double total = qty * avg;
    expect((qty * shownAvg - total).abs() < 0.01, isTrue,
        reason: '$shownCost × $qty = ${qty * shownAvg} ≠ $total');
  });
}
