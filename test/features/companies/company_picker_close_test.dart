// test/features/companies/company_picker_close_test.dart
//
// شيت اختيار الشركة أول حاجة المستخدم بيدوس عليها. لو القايمة طويلة والشيت
// خد الشاشة كلها، المساحة اللي برّه بتختفي والمستخدم يبقى محبوس.
// التيست ده بيثبت إن الشيت بيفضل شيت مهما طالت القايمة، وبيتقفل بالدوسة برّه.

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
}

Future<void> _openPicker(WidgetTester tester, int count) async {
  tester.view.physicalSize = _screen;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        companyContextProvider.overrideWith(() => _FakeContext(count)),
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
  await tester.tap(find.text('شركة رقم 1'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('قايمة طويلة: الشيت مابياخدش الشاشة كلها', (
    WidgetTester tester,
  ) async {
    await _openPicker(tester, 15);

    final Rect title = tester.getRect(find.text('اختر الشركة'));
    // على الأقل تلت الشاشة فاضل برّه الشيت عشان المستخدم يدوس ويقفل.
    expect(title.top, greaterThan(_screen.height * 0.3));
  });

  testWidgets('بيتقفل بالدوسة برّه مهما طالت القايمة', (
    WidgetTester tester,
  ) async {
    await _openPicker(tester, 15);
    expect(find.text('اختر الشركة'), findsOneWidget);

    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(find.text('اختر الشركة'), findsNothing);
  });

  testWidgets('بيتقفل بالسحب من المقبض', (WidgetTester tester) async {
    await _openPicker(tester, 15);
    expect(find.text('اختر الشركة'), findsOneWidget);

    await tester.drag(find.text('اختر الشركة'), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.text('اختر الشركة'), findsNothing);
  });

  testWidgets('اختيار شركة بيرجّع الاختيار', (WidgetTester tester) async {
    await _openPicker(tester, 3);
    await tester.tap(find.text('شركة رقم 2'));
    await tester.pumpAndSettle();
    expect(find.text('اختر الشركة'), findsNothing);
  });
}
