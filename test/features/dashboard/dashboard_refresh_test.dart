// test/features/dashboard/dashboard_refresh_test.dart
//
// الباج اللي محمد شافه: مرتجع نقدي 15.00 اتسجل في القاعدة (حركة out مربوطة
// بالوردية)، وصفحة المرتجعات بتقول 15.00، والداشبورد لسه بيقول «مرتجعات نقدية
// 0.00» و«المتوقع في الدرج 15.00» — حتى بعد «تحديث».
//
// السبب: `dashboardDataProvider` (طبقة التجميع) كان بيتبطل لوحده، والمزوّد
// اللي فيه الشبكة (`dashboardSalesProvider`) بيفضل محتفظ بالنتيجة القديمة.
// الاختبارات دي بتثبت إن الإبطال بيوصل للمزوّد الصح من التلات مسارات.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/invalidation/data_invalidation.dart';
import 'package:hesabi/features/dashboard/presentation/providers/dashboard_providers.dart';

class _Invoker extends Notifier<int> {
  @override
  int build() => 0;

  void sale() => DataInvalidation.afterSaleFromNotifier(ref);

  void cash() => DataInvalidation.afterCashMovementFromNotifier(ref);
}

final NotifierProvider<_Invoker, int> _invokerProvider =
    NotifierProvider<_Invoker, int>(_Invoker.new);

/// عدّاد على `dashboardSalesProvider` بيستقر بعد أول تحميل.
///
/// المزوّد FutureProvider: أول تحميل بيعمل build للعدّاد مرة، فالعدّاد بيتصفّر
/// بعد ما الشجرة تستقر — وإلا الاختبار بينجح حتى من غير أي إبطال.
Future<Future<int> Function()> _settleCounter(ProviderContainer container) async {
  int builds = 0;
  final Provider<int> probe = Provider<int>((Ref ref) {
    ref.watch(dashboardSalesProvider);
    builds++;
    return builds;
  });
  container.read(probe);
  await container.read(dashboardSalesProvider.future);
  await Future<void>.delayed(Duration.zero);
  container.read(probe);
  builds = 0;

  return () async {
    await Future<void>.delayed(Duration.zero);
    await container.read(dashboardSalesProvider.future);
    container.read(probe);
    return builds;
  };
}

void main() {
  test('بيع/مرتجع من notifier بيبطّل مزوّد الداشبورد اللي فيه الشبكة', () async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    final Future<int> Function() count = await _settleCounter(container);

    container.read(_invokerProvider.notifier).sale();

    expect(
      await count(),
      greaterThanOrEqualTo(1),
      reason: 'dashboardSalesProvider مابطلش — الداشبورد هيفضل بأرقام الدرج '
          'والمرتجعات القديمة بعد أي بيع أو مرتجع',
    );
  });

  test('حركة كاش (مصروف/استرداد) بتبطّل نفس المزوّد', () async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    final Future<int> Function() count = await _settleCounter(container);

    container.read(_invokerProvider.notifier).cash();

    expect(
      await count(),
      greaterThanOrEqualTo(1),
      reason: 'كارت ملخص الوردية بيقرا حركات الكاش، فلازم يتبطل معاها',
    );
  });

  testWidgets('بيع من الشاشة (WidgetRef) بيبطّل نفس المزوّد',
      (WidgetTester tester) async {
    int builds = 0;
    final Provider<int> probe = Provider<int>((Ref ref) {
      ref.watch(dashboardSalesProvider);
      builds++;
      return builds;
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Consumer(
            builder: (BuildContext context, WidgetRef ref, Widget? _) {
              ref.watch(probe);
              return TextButton(
                onPressed: () => DataInvalidation.afterSale(ref),
                child: const Text('afterSale'),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final int before = builds;

    await tester.tap(find.text('afterSale'));
    await tester.pumpAndSettle();

    expect(builds, greaterThan(before),
        reason: 'إبطال الشاشة مالمسش مزوّد الداشبورد');
  });
}
