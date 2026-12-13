import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/invalidation/data_invalidation.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';

/// كروت شاشة فواتير البيع («اليوم»، «هذا الشهر»، «غير محصل») بتقرا من RPCs
/// مش من قايمة الفواتير، فكانت بتفضل بأرقام قبل البيع لحد ما المستخدم يعمل
/// ريفريش بنفسه. الاختبار ده بيثبت إن بعد البيع الاتنين بيتعملهم invalidate.
void main() {
  const SalesDayMonthArgs dayArgs =
      SalesDayMonthArgs(companyId: 'c1', branchId: 'b1');
  const SalesUncollectedArgs uncollectedArgs =
      SalesUncollectedArgs(companyId: 'c1', branchId: 'b1');

  late int dayCalls;
  late int uncollectedCalls;

  List<Override> overrides() {
    dayCalls = 0;
    uncollectedCalls = 0;
    return <Override>[
      salesDayMonthTotalsProvider.overrideWith((ref, args) async {
        dayCalls++;
        return const SalesDayMonthTotals(
          todayTotal: 100,
          todayCount: 1,
          monthTotal: 200,
          monthCount: 2,
        );
      }),
      salesUncollectedTotalsProvider.overrideWith((ref, args) async {
        uncollectedCalls++;
        return const SalesUncollectedTotals(total: 50, count: 1);
      }),
    ];
  }

  testWidgets('بعد البيع كروت اليوم والشهر وغير محصل بتتحدث',
      (WidgetTester tester) async {
    late WidgetRef capturedRef;

    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (BuildContext context, WidgetRef ref, _) {
                capturedRef = ref;
                ref.watch(salesDayMonthTotalsProvider(dayArgs));
                ref.watch(salesUncollectedTotalsProvider(uncollectedArgs));
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(dayCalls, 1);
    expect(uncollectedCalls, 1);

    // ده اللي POS بيعمله بعد ما البيع ينجح.
    DataInvalidation.afterSale(capturedRef);
    await tester.pumpAndSettle();

    expect(dayCalls, 2, reason: 'كارت اليوم/الشهر ما اتحدثش بعد البيع');
    expect(uncollectedCalls, 2, reason: 'كارت غير محصل ما اتحدثش بعد البيع');
  });

  test('نفس الحاجة من notifier (تأكيد/إلغاء فاتورة من شاشة الفواتير)', () {
    final ProviderContainer container = ProviderContainer(
      overrides: overrides(),
    );
    addTearDown(container.dispose);

    Ref? captured;
    final Provider<void> capture = Provider<void>((Ref ref) {
      captured = ref;
    });
    container.read(capture);

    container.read(salesDayMonthTotalsProvider(dayArgs));
    container.read(salesUncollectedTotalsProvider(uncollectedArgs));
    expect(dayCalls, 1);
    expect(uncollectedCalls, 1);

    DataInvalidation.afterSaleFromNotifier(captured!);
    container.read(salesDayMonthTotalsProvider(dayArgs));
    container.read(salesUncollectedTotalsProvider(uncollectedArgs));

    expect(dayCalls, 2);
    expect(uncollectedCalls, 2);
  });
}
