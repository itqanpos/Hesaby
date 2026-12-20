// شارة كمية نقطة البيع بتتجدّد لما الشاشة تظهر: أول فتح بعد زيارة سابقة،
// والرجوع من شاشة كانت فوقها. ده اللي بيغطي شراء اتعمل من جهاز تاني أو من
// تاب تانية، وساعتها مفيش إبطال محلي بيوصل للشاشة.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/navigation/app_route_observer.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_stock_refresh_on_show.dart';
import 'package:hesabi/features/warehouses/presentation/providers/pos_warehouse_provider.dart';

int mapCalls = 0;
int warehouseCalls = 0;

List<Override> _overrides() {
  mapCalls = 0;
  warehouseCalls = 0;
  return <Override>[
    posStockMapProvider.overrideWith((Ref ref, String branchId) async {
      mapCalls++;
      return <String, double>{'p1': 88};
    }),
    warehouseStockProvider.overrideWith((Ref ref, String warehouseId) async {
      warehouseCalls++;
      return <String, double>{'p1': 88};
    }),
  ];
}

Widget _screen() {
  return PosStockRefreshOnShow(
    child: Scaffold(
      body: Consumer(
        builder: (BuildContext context, WidgetRef ref, _) {
          ref.watch(posStockMapProvider('br1'));
          ref.watch(warehouseStockProvider('wh1'));
          return const SizedBox.shrink();
        },
      ),
    ),
  );
}

void main() {
  testWidgets('رجوع لشاشة نقطة البيع بعد زيارة سابقة بيجدّد الشارة',
      (WidgetTester tester) async {
    final ProviderContainer container = ProviderContainer(
      overrides: _overrides(),
    );
    addTearDown(container.dispose);

    // زيارة سابقة: الشارة اتحسبت مرة.
    await container.read(posStockMapProvider('br1').future);
    await container.read(warehouseStockProvider('wh1').future);
    expect(mapCalls, 1);
    expect(warehouseCalls, 1);

    // الكاشير رجع للشاشة تاني.
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: _screen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(mapCalls, 2, reason: 'خريطة كميات نقطة البيع ما اتجدّدتش عند الظهور');
    expect(warehouseCalls, 2, reason: 'رصيد المخزن ما اتجدّدش عند الظهور');
  });

  testWidgets('الرجوع من شاشة كانت فوق نقطة البيع بيجدّد الشارة',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(),
        child: MaterialApp(
          navigatorObservers: <NavigatorObserver>[appRouteObserver],
          home: _screen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(mapCalls, 1);

    // شاشة تانية فوقها (فاتورة شراء مثلًا) وبعدها رجوع.
    final NavigatorState navigator = tester.state<NavigatorState>(
      find.byType(Navigator),
    );
    navigator.push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => const Scaffold(body: Text('شاشة تانية')),
      ),
    );
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pumpAndSettle();

    expect(mapCalls, 2, reason: 'الشارة ما اتجدّدتش بعد الرجوع للشاشة');
  });

  testWidgets('نبضة كل دقيقة بتجدّد الشارة، وبتقف لو شاشة تانية فوقها',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(),
        child: MaterialApp(
          navigatorObservers: <NavigatorObserver>[appRouteObserver],
          home: _screen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(mapCalls, 1);

    // دقيقة عدّت والشاشة ظاهرة.
    await tester.pump(const Duration(seconds: 60));
    await tester.pumpAndSettle();
    expect(mapCalls, 2, reason: 'النبضة ماجدّدتش الشارة');

    // شاشة تانية فوقه: النبضة بتقف.
    final NavigatorState navigator = tester.state<NavigatorState>(
      find.byType(Navigator),
    );
    navigator.push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => const Scaffold(body: Text('شاشة تانية')),
      ),
    );
    await tester.pumpAndSettle();
    final int whileCovered = mapCalls;
    await tester.pump(const Duration(minutes: 2));
    await tester.pumpAndSettle();
    expect(mapCalls, whileCovered,
        reason: 'النبضة شغالة والشاشة متغطية بشاشة تانية');
  });
}
