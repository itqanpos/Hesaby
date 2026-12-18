// شاشة المحاسبة لازم تفتح التقارير الفرعية بـgo (راوت في المسار)، مش push.
// مع push الراوتر بيسيب المسار على /accounting، فالقايمة بتفتكر إنك لسه في
// الجذر والرجوع بيبقى على المكدس مش على شجرة المسارات.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:hesabi/app/router.dart';
import 'package:hesabi/features/accounting/presentation/pages/accounting_hub_page.dart';
import 'package:hesabi/shared/layouts/app_shell.dart';

import '../../shared/nav_test_harness.dart';

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('المحاسبة بتفتح التقرير الفرعي كراوت في المسار (go مش push)', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // الصفحة الفرعية بنفس شكل الشاشة الحقيقية: AppShell بقايمة وزرار رجوع.
    final GoRouter router = navAccountingRouter(
      subPageBuilder: (BuildContext context) => AppShell(
        appBar: AppBar(
          title: const Text('ميزان المراجعة'),
          leading: BackButton(onPressed: () => context.go('/accounting')),
        ),
        body: const Center(child: Text('ميزان المراجعة')),
      ),
    );
    await tester.pumpWidget(navTestApp(router));
    await _settle(tester);

    expect(find.byType(AccountingHubPage), findsOneWidget);

    final Finder tile = find.text('ميزان المراجعة');
    expect(tile, findsWidgets, reason: 'شاشة المحاسبة لازم يكون فيها ميزان المراجعة');
    await tester.ensureVisible(tile.first);
    await tester.pump();
    await tester.tap(tile.first);
    await _settle(tester);

    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      AppRouter.accountingTrialBalancePath,
      reason: 'الراوتر لازم يعلن المسار الفرعي — push بيسيب المسار على /accounting',
    );
    expect(find.byType(AccountingHubPage), findsNothing);

    // جوّه الصفحة الفرعية: القايمة موجودة (يعني الصفحة راوت، مش متدفّعة).
    final Iterable<ScaffoldState> withDrawer = tester
        .stateList<ScaffoldState>(find.byType(Scaffold))
        .where((ScaffoldState s) => s.widget.drawer != null);
    expect(
      withDrawer,
      isNotEmpty,
      reason: 'الصفحة الفرعية لازم يكون فيها قايمة — push بيشيلها',
    );

    router.go(AppRouter.accountingPath);
    await _settle(tester);
    expect(find.byType(AccountingHubPage), findsOneWidget);
  });
}
