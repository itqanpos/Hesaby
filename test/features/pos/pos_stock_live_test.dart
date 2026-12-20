// الاشتراك اللحظي على حركات المخزون: كل حدث بيجدّد شارة الكمية، والأحداث
// المتتابعة في نفس اللحظة بتتجمع في تحديث واحد. وده اللي بيغطي فاتورة شراء
// بتتعمل من تاب تاني أو جهاز تاني والشاشة سايبها مفتوحة.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/presentation/providers/pos_stock_live_provider.dart';

void main() {
  testWidgets('حدث واحد بيجدّد الشارة بعد الـdebounce',
      (WidgetTester tester) async {
    int flushes = 0;
    final PosStockLiveSubscription subscription = PosStockLiveSubscription(
      client: null,
      branchId: 'br1',
      onFlush: () => flushes++,
    );

    subscription.onStockChanged();
    await tester.pump(const Duration(milliseconds: 300));
    expect(flushes, 0, reason: 'التحديث بدري عن الـdebounce');

    await tester.pump(const Duration(milliseconds: 400));
    expect(flushes, 1);
    subscription.dispose();
  });

  testWidgets('خمس حركات في نفس الثانية = تحديث واحد',
      (WidgetTester tester) async {
    int flushes = 0;
    final PosStockLiveSubscription subscription = PosStockLiveSubscription(
      client: null,
      branchId: 'br1',
      onFlush: () => flushes++,
    );

    for (int i = 0; i < 5; i++) {
      subscription.onStockChanged();
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 700));

    expect(flushes, 1);
    subscription.dispose();
  });

  testWidgets('بعد الإغلاق مفيش تحديثات', (WidgetTester tester) async {
    int flushes = 0;
    final PosStockLiveSubscription subscription = PosStockLiveSubscription(
      client: null,
      branchId: 'br1',
      onFlush: () => flushes++,
    );

    subscription.onStockChanged();
    subscription.dispose();
    await tester.pump(const Duration(seconds: 5));

    expect(flushes, 0);
  });
}
