// test/features/companies/company_picker_first_row_test.dart
//
// شيت اختيار الشركة أول حاجة المستخدم بيدوس عليها. لازم:
//   • الصف الأول يتضغط زي أي صف (مش بيتأثر بمقبض السحب ولا بحساب الارتفاع)،
//   • الشيت يتقفل بالدوسة برّه وبزرار القفل،
//   • القايمة الطويلة ما تاخدش الشاشة كلها.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/companies/presentation/widgets/company_selector.dart';

const Size _screen = Size(390, 844);

Company _company(String id, String name) => Company(
      id: id,
      name: name,
      currency: 'EGP',
      timezone: 'Africa/Cairo',
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

class _FakeContext extends CompanyContextNotifier {
  _FakeContext(this.count);

  final int count;
  final List<String> selected = <String>[];

  @override
  CompanyContextState build() {
    final List<Company> list = <Company>[
      for (int i = 1; i <= count; i++) _company('co-$i', 'شركة رقم $i'),
    ];
    return CompanyContextState(
      status: CompanyContextStatus.ready,
      companies: list,
      currentCompany: list.first,
    );
  }

  @override
  Future<Company> selectCompany(Company company) async {
    selected.add(company.id);
    state = state.copyWith(currentCompany: company);
    return company;
  }
}

Future<_FakeContext> _open(WidgetTester tester, int count) async {
  final _FakeContext fake = _FakeContext(count);
  tester.view.physicalSize = _screen;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        companyContextProvider.overrideWith(() => fake),
      ],
      child: const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: Center(child: CompanySelector())),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('شركة رقم 1').first);
  await tester.pumpAndSettle();
  return fake;
}

void main() {
  testWidgets('الصف الأول بيتضغط من نصه', (WidgetTester tester) async {
    await _open(tester, 2);
    final Rect row1 = tester.getRect(find.text('شركة رقم 1').last);

    await tester.tapAt(row1.center);
    await tester.pumpAndSettle();
    expect(find.text('اختر الشركة'), findsNothing);
  });

  testWidgets('الصف الأول بيتضغط من حرفه العلوي', (WidgetTester tester) async {
    await _open(tester, 2);
    final Rect row1 = tester.getRect(find.text('شركة رقم 1').last);

    await tester.tapAt(Offset(row1.center.dx, row1.top + 2));
    await tester.pumpAndSettle();
    expect(find.text('اختر الشركة'), findsNothing);
  });

  testWidgets('الصف التاني بيختار الشركة التانية', (WidgetTester tester) async {
    final _FakeContext fake = await _open(tester, 3);
    await tester.tap(find.text('شركة رقم 2'));
    await tester.pumpAndSettle();

    expect(find.text('اختر الشركة'), findsNothing);
    expect(fake.selected, <String>['co-2']);
  });

  testWidgets('الشيت بيتقفل بالدوسة برّه', (WidgetTester tester) async {
    await _open(tester, 2);
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(find.text('اختر الشركة'), findsNothing);
  });

  testWidgets('الشيت بيتقفل بزرار القفل', (WidgetTester tester) async {
    await _open(tester, 2);
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();
    expect(find.text('اختر الشركة'), findsNothing);
  });

  testWidgets('قايمة طويلة: الشيت مابياخدش الشاشة كلها', (
    WidgetTester tester,
  ) async {
    await _open(tester, 15);
    final Rect title = tester.getRect(find.text('اختر الشركة'));
    expect(title.top, greaterThan(_screen.height * 0.3));

    // وأول صف لسه بيتضغط.
    await tester.tapAt(tester.getRect(find.text('شركة رقم 1').last).center);
    await tester.pumpAndSettle();
    expect(find.text('اختر الشركة'), findsNothing);
  });
}
