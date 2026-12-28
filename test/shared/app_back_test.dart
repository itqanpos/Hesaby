// test/shared/app_back_test.dart
//
// زرار الرجوع الموحّد.
//
// معظم شاشات التطبيق بتتفتح بـ`go` (بيستبدل الستاك)، فـ`maybePop` بيرجع false
// والزرار بيبان ميت. الهيلبر بيرجع `pop` لو فيه ستاك، وإلا `go` للأب المنطقي.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:hesabi/shared/navigation/app_back.dart';

GoRouter _router(String initial) => GoRouter(
      initialLocation: initial,
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (BuildContext context, GoRouterState state) =>
              const _Screen('الرئيسية'),
          routes: <RouteBase>[
            GoRoute(
              path: 'employees',
              builder: (BuildContext context, GoRouterState state) =>
                  const _Screen('الفريق'),
            ),
            GoRoute(
              path: 'custody',
              builder: (BuildContext context, GoRouterState state) =>
                  const _Screen('العهدة'),
              routes: <RouteBase>[
                GoRoute(
                  path: 'reps/:id',
                  builder: (BuildContext context, GoRouterState state) =>
                      const _Screen('تفاصيل المندوب'),
                ),
              ],
            ),
            GoRoute(
              path: 'settings',
              builder: (BuildContext context, GoRouterState state) =>
                  const _Screen('الإعدادات'),
              routes: <RouteBase>[
                GoRoute(
                  path: 'company',
                  builder: (BuildContext context, GoRouterState state) =>
                      const _Screen('إعدادات الشركة'),
                ),
                GoRoute(
                  path: 'branches',
                  builder: (BuildContext context, GoRouterState state) =>
                      const _Screen('الفروع'),
                ),
              ],
            ),
            GoRoute(
              path: 'reports',
              builder: (BuildContext context, GoRouterState state) =>
                  const _Screen('التقارير'),
              routes: <RouteBase>[
                GoRoute(
                  path: 'sales-summary',
                  builder: (BuildContext context, GoRouterState state) =>
                      const _Screen('ملخص المبيعات'),
                ),
              ],
            ),
          ],
        ),
      ],
    );

class _Screen extends StatelessWidget {
  const _Screen(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), leading: const AppBackButton()),
      body: Center(child: Text(title)),
    );
  }
}

Future<void> _tapBack(WidgetTester tester) async {
  await tester.tap(find.byType(BackButton));
  await tester.pumpAndSettle();
}

void main() {
  group('الأب المنطقي لكل شاشة', () {
    test('تفاصيل المندوب ← العهدة', () {
      expect(parentLocationFor('/custody/reps/rep-1'), '/custody');
    });
    test('العهدة ← الرئيسية', () {
      expect(parentLocationFor('/custody'), '/');
    });
    test('الفريق ← الرئيسية', () {
      expect(parentLocationFor('/employees'), '/');
    });
    test('إعدادات الشركة ← الإعدادات', () {
      expect(parentLocationFor('/settings/company'), '/settings');
    });
    test('الفروع ← الإعدادات', () {
      expect(parentLocationFor('/settings/branches'), '/settings');
    });
    test('ملخص المبيعات ← التقارير', () {
      expect(parentLocationFor('/reports/sales-summary'), '/reports');
    });
    test('مسار غريب ← الرئيسية', () {
      expect(parentLocationFor('/anything/else'), '/');
    });
  });

  group('الضغط بيرجّع فعلًا', () {
    Future<void> check(
        WidgetTester tester, String initial, String expectedPath) async {
      final GoRouter router = _router(initial);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      await _tapBack(tester);
      expect(router.state.uri.path, expectedPath,
          reason: 'الرجوع من $initial ما وصلش لـ$expectedPath');
    }

    testWidgets('تفاصيل المندوب ← العهدة', (WidgetTester tester) async {
      await check(tester, '/custody/reps/rep-1', '/custody');
    });

    testWidgets('إعدادات الشركة ← الإعدادات', (WidgetTester tester) async {
      await check(tester, '/settings/company', '/settings');
    });

    testWidgets('الفروع ← الإعدادات', (WidgetTester tester) async {
      await check(tester, '/settings/branches', '/settings');
    });

    testWidgets('ملخص المبيعات ← التقارير', (WidgetTester tester) async {
      await check(tester, '/reports/sales-summary', '/reports');
    });

    testWidgets('الفريق ← الرئيسية', (WidgetTester tester) async {
      await check(tester, '/employees', '/');
    });

    testWidgets('لو فيه ستاك: بيرجع للصفحة اللي تحته مش للأب',
        (WidgetTester tester) async {
      final GoRouter router = _router('/settings');
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      router.push('/settings/company');
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/settings/company');

      await _tapBack(tester);
      expect(router.state.uri.path, '/settings',
          reason: 'لما فيه ستاك، الرجوع بيرجع للصفحة اللي تحته مش للأب');
    });
  });
}
