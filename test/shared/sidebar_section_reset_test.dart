// نفس السلوك على السايدبار (شاشة عريضة): الضغط على القسم اللي إنت جوّاه
// بيرجّعك لجذره، مش يتجاهل الضغطة.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:hesabi/app/router.dart';
import 'package:hesabi/features/accounting/presentation/pages/accounting_hub_page.dart';
import 'package:hesabi/shared/layouts/app_navigation.dart';
import 'package:hesabi/shared/layouts/app_shell.dart';

import 'nav_test_harness.dart';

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
  testWidgets('السايدبار: الضغط على «المحاسبة» وانت جوّه ميزان المراجعة', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1400, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final GoRouter router = navAccountingRouter(
      subPageBuilder: (BuildContext context) => const _TrialBalanceStub(),
    );
    await tester.pumpWidget(navTestApp(router));
    await _settle(tester);

    final Finder tile = find.text('ميزان المراجعة');
    expect(tile, findsWidgets);
    await tester.tap(tile.first);
    await _settle(tester);
    expect(find.byType(_TrialBalanceStub), findsOneWidget);
    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      AppRouter.accountingTrialBalancePath,
    );

    // السايدبار ظاهر على الشاشة العريضة، وفيه عنصر «المحاسبة».
    expect(find.byType(AppSidebar), findsOneWidget);
    final Finder sidebarItem = find.descendant(
      of: find.byType(AppSidebar),
      matching: find.text('المحاسبة'),
    );
    expect(sidebarItem, findsWidgets);
    await tester.tap(sidebarItem.first);
    await _settle(tester);

    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      AppRouter.accountingPath,
      reason: 'الضغط على القسم في السايدبار لازم يرجّع للجذر',
    );
    expect(find.byType(AccountingHubPage), findsOneWidget);
    expect(find.byType(_TrialBalanceStub), findsNothing);
  });
}
