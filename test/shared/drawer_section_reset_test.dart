// الضغط على القسم اللي إنت جوّاه لازم يرجّعك لجذر القسم.
//
// الشكل الحقيقي: AppShell كامل، صفحة فرعية راوت حقيقي، والقايمة بتتفتح من
// جوّه الصفحة الفرعية نفسها — نفس اللي بيحصل في التطبيق.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:hesabi/app/router.dart';
import 'package:hesabi/features/accounting/presentation/pages/accounting_hub_page.dart';
import 'package:hesabi/shared/layouts/app_shell.dart';

import 'nav_test_harness.dart';

/// ميزان المراجعة كصفحة فرعية حقيقية: AppShell كامل بقايمة وزرار رجوع.
class _TrialBalanceStub extends StatelessWidget {
  const _TrialBalanceStub();

  @override
  Widget build(BuildContext context) {
    return AppShell(
      appBar: AppBar(
        title: const Text('ميزان المراجعة'),
        leading: BackButton(onPressed: () => context.go('/accounting')),
      ),
      body: const Center(child: Text('محتوى الميزان')),
    );
  }
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets(
      'الضغط على «المحاسبة» وانت جوّه ميزان المراجعة يرجّعك لجذر القسم', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final GoRouter router = navAccountingRouter(
      subPageBuilder: (BuildContext context) => const _TrialBalanceStub(),
    );
    await tester.pumpWidget(navTestApp(router));
    await _settle(tester);

    // من شاشة المحاسبة الحقيقية: نفتح ميزان المراجعة.
    final Finder tile = find.text('ميزان المراجعة');
    expect(tile, findsWidgets);
    await tester.ensureVisible(tile.first);
    await tester.pumpAndSettle();
    await tester.tap(tile.first);
    await _settle(tester);
    expect(find.byType(_TrialBalanceStub), findsOneWidget);
    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      AppRouter.accountingTrialBalancePath,
    );

    // القايمة بتتفتح من جوّه الصفحة الفرعية نفسها.
    final Iterable<ScaffoldState> withDrawer = tester
        .stateList<ScaffoldState>(find.byType(Scaffold))
        .where((ScaffoldState s) => s.widget.drawer != null);
    expect(withDrawer, isNotEmpty, reason: 'الصفحة الفرعية لازم يكون فيها قايمة');
    withDrawer.last.openDrawer();
    await tester.pumpAndSettle();

    final Finder drawerItem = find.descendant(
      of: find.byType(Drawer),
      matching: find.text('المحاسبة'),
    );
    expect(drawerItem, findsWidgets, reason: 'القايمة لازم تعرض قسم المحاسبة');
    await tester.ensureVisible(drawerItem.first);
    await tester.pump();
    await tester.tap(drawerItem.first);
    await _settle(tester);

    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      AppRouter.accountingPath,
      reason: 'الضغط على القسم لازم يرجّع للجذر',
    );
    expect(find.byType(AccountingHubPage), findsOneWidget);
    expect(
      find.byType(_TrialBalanceStub),
      findsNothing,
      reason: 'القسم لازم يرجّع لجذره — التقرير الفرعي يتشال من الشجرة',
    );
  });
}
