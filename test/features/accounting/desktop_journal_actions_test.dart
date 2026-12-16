import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hesabi/app/router.dart';
import 'package:hesabi/core/money/money.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/accounting/domain/entities/journal_entry.dart';
import 'package:hesabi/features/accounting/presentation/pages/journal_page.dart';
import 'package:hesabi/features/accounting/presentation/providers/accounting_providers.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/domain/entities/member_permission.dart';
import 'package:hesabi/features/companies/presentation/providers/members_providers.dart';
import 'package:hesabi/shared/widgets/role_gate.dart';

const _manualForm = 'وجهة القيد اليدوي للاختبار';
const _memoFirst = 'قيد ألف';
const _memoSecond = 'قيد باء';
const _renderPrefix = String.fromEnvironment('JOURNAL_ACTIONS_RENDER');

class _FixtureAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _FixtureMember extends CurrentMemberNotifier {
  _FixtureMember(this.load);

  final FutureOr<CompanyMember?> Function() load;

  @override
  Future<CompanyMember?> build() async => load();
}

CompanyMember _member({bool manage = true, bool active = true}) =>
    CompanyMember(
      id: 'test-member',
      companyId: 'test-company',
      userId: 'test-user',
      role: MemberRole.manager,
      isActive: active,
      deniedPermissions:
          manage ? const [] : const [MemberPermission.accountingManage],
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

Future<GlobalKey> _mount(
  WidgetTester tester,
  FutureOr<CompanyMember?> Function() loadMember, {
  bool desktop = true,
  bool empty = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(desktop ? 1400 : 390, 860);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  if (_renderPrefix.isNotEmpty) {
    await tester.runAsync(() async {
      final cairo = FontLoader('Cairo');
      for (final file in ['Cairo-Regular.ttf', 'Cairo-Bold.ttf']) {
        cairo.addFont(File('assets/fonts/$file')
            .readAsBytes()
            .then(ByteData.sublistView));
      }
      await cairo.load();
      const materialIconPath = String.fromEnvironment('JOURNAL_MATERIAL_ICONS');
      if (materialIconPath.isNotEmpty) {
        await (FontLoader('MaterialIcons')
              ..addFont(File(materialIconPath)
                  .readAsBytes()
                  .then(ByteData.sublistView)))
            .load();
      }
    });
  }
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => const JournalPage()),
    GoRoute(
      path: AppRouter.accountingManualEntryPath,
      name: AppRouter.accountingManualEntryName,
      builder: (_, __) => const PermissionGate(
        permission: MemberPermission.accountingManage,
        child: Scaffold(body: Center(child: Text(_manualForm))),
      ),
    ),
  ]);
  addTearDown(router.dispose);
  final key = GlobalKey();
  await tester.pumpWidget(RepaintBoundary(
    key: key,
    child: ProviderScope(
      overrides: [
        authProvider.overrideWith(_FixtureAuth.new),
        currentMemberProvider.overrideWith(() => _FixtureMember(loadMember)),
        networkStatusStreamProvider
            .overrideWith((_) => const Stream<NetworkStatus>.empty()),
        journalProvider.overrideWith((_, __) async => empty
            ? []
            : [
                JournalEntryRow(
                    id: 'a',
                    entryNo: 1,
                    entryDate: DateTime(2026, 12, 15),
                    sourceType: 'sale',
                    status: 'posted',
                    memo: _memoFirst,
                    debitTotal: Money.fromDouble(100)),
                JournalEntryRow(
                    id: 'b',
                    entryNo: 2,
                    entryDate: DateTime(2026, 12, 15),
                    sourceType: 'purchase',
                    status: 'posted',
                    memo: _memoSecond,
                    debitTotal: Money.fromDouble(40)),
              ]),
        entryLinesProvider.overrideWith((_, id) async => [
              JournalEntryLine(
                  entryId: id,
                  accountCode: '1100',
                  accountName: 'حساب اختبار $id',
                  debit: Money.fromDouble(id == 'a' ? 100 : 40)),
              JournalEntryLine(
                  entryId: id,
                  accountCode: '2100',
                  accountName: 'الحساب المقابل للاختبار',
                  credit: Money.fromDouble(id == 'a' ? 100 : 40)),
            ]),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff08736b)),
          fontFamily: _renderPrefix.isEmpty ? null : 'Cairo',
        ),
        debugShowCheckedModeBanner: false,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return key;
}

Future<void> _render(WidgetTester tester, GlobalKey key, String name) async {
  if (_renderPrefix.isEmpty) return;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    await File('$_renderPrefix-$name.png')
        .writeAsBytes(bytes.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  testWidgets('authorized desktop member can start a manual entry',
      (tester) async {
    final key = await _mount(tester, _member);
    await _render(tester, key, 'journal');
    await tester.tap(find.text('قيد يدوي'));
    await tester.pumpAndSettle();
    expect(find.text(_manualForm), findsOneWidget);
  });

  testWidgets(
      'desktop detail uses the actual selected entry after sorting and search',
      (tester) async {
    final key = await _mount(tester, _member);
    await tester.tap(find.text('#'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'باء');
    await tester.pumpAndSettle();
    expect(find.text(_memoFirst), findsNothing);
    await tester.tap(find.text(_memoSecond));
    await tester.pumpAndSettle();
    await _render(tester, key, 'detail');
    expect(find.text('1100 حساب اختبار b'), findsOneWidget);
    expect(find.text('عكس القيد'), findsOneWidget);
  });

  testWidgets(
      'read-only member gets details without either accounting write action',
      (tester) async {
    final key = await _mount(tester, () => _member(manage: false));
    expect(find.text('قيد يدوي'), findsNothing);
    expect(find.byTooltip('قيد يدوي'), findsNothing);
    await tester.tap(find.text(_memoFirst));
    await tester.pumpAndSettle();
    expect(find.text('1100 حساب اختبار a'), findsOneWidget);
    expect(find.text('عكس القيد'), findsNothing);
    await _render(tester, key, 'read-only');
  });

  testWidgets('loading and inactive members never see the desktop button',
      (tester) async {
    final pending = Completer<CompanyMember?>();
    await _mount(tester, () => pending.future);
    expect(find.text('قيد يدوي'), findsNothing);
    pending.complete(_member(active: false));
    await tester.pumpAndSettle();
    expect(find.text('قيد يدوي'), findsNothing);
  });

  testWidgets('desktop manual-entry button works when there are no entries',
      (tester) async {
    await _mount(tester, _member, empty: true);
    await tester.tap(find.text('قيد يدوي'));
    await tester.pumpAndSettle();
    expect(find.text(_manualForm), findsOneWidget);
  });

  testWidgets(
      'phone keeps existing manual-entry route and opens the same details',
      (tester) async {
    await _mount(tester, _member, desktop: false);
    await tester.tap(find.text(_memoFirst));
    await tester.pumpAndSettle();
    expect(find.text('1100 حساب اختبار a'), findsOneWidget);
    Navigator.of(tester.element(find.text('1100 حساب اختبار a'))).pop();
    await tester.pumpAndSettle();
    // على الموبايل «قيد يدوي» بقى بند جوه قائمة ⋮ زي أي إجراء صفحة.
    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();
    await tester.tap(find.text('قيد يدوي'));
    await tester.pumpAndSettle();
    expect(find.text(_manualForm), findsOneWidget);
  });
}
