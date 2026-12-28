// test/features/companies/branch_required_view_test.dart
//
// الباج: شركة بأكتر من فرع ومفيش اختيار محفوظ → المخزون/المشتريات/البيع
// كانوا بيقفوا على رسالة «لم يتم اختيار فرع» من غير أي طريقة تختار.
// الاختبارات دي بتثبت:
//   • الرسالة بقى فيها زرار «اختيار الفرع» بيفتح المنتقي ويحفظ الاختيار،
//   • فلتر الفرع في لوحة التحكم بيتابع الاختيار العام (نفس مصدر الحقيقة).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/companies/presentation/widgets/branch_required_view.dart';
import 'package:hesabi/features/dashboard/presentation/providers/dashboard_providers.dart';

Branch _branch(String id, String name) => Branch(
      id: id,
      companyId: 'co-1',
      name: name,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

class _FakeContext extends CompanyContextNotifier {
  _FakeContext(this.branches);

  final List<Branch> branches;
  final List<String> selected = <String>[];

  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        branches: branches,
      );

  @override
  Future<void> selectBranch(Branch branch) async {
    selected.add(branch.id);
    state = state.copyWith(currentBranch: branch);
  }
}

void main() {
  testWidgets('زرار «اختيار الفرع» بيفتح المنتقي ويحفظ الاختيار',
      (WidgetTester tester) async {
    final _FakeContext fake = _FakeContext(<Branch>[
      _branch('b-1', 'الفرع الرئيسي'),
      _branch('b-2', 'فرع مراجعة'),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          companyContextProvider.overrideWith(() => fake),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: BranchRequiredView(
                message: 'المخزون بيتحسب لكل فرع لوحده.',
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('لم يتم اختيار فرع'), findsOneWidget);
    expect(find.text('اختيار الفرع'), findsOneWidget);

    await tester.tap(find.text('اختيار الفرع'));
    await tester.pumpAndSettle();

    // المنتقي فتح وفيه الفروع.
    expect(find.text('الفرع الرئيسي'), findsOneWidget);
    expect(find.text('فرع مراجعة'), findsOneWidget);

    await tester.tap(find.text('فرع مراجعة'));
    await tester.pumpAndSettle();

    expect(fake.selected, <String>['b-2']);
  });

  test('فلتر لوحة التحكم بيتابع الاختيار العام للفرع', () async {
    final _FakeContext fake = _FakeContext(<Branch>[
      _branch('b-1', 'الفرع الرئيسي'),
      _branch('b-2', 'فرع مراجعة'),
    ]);
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        companyContextProvider.overrideWith(() => fake),
      ],
    );
    addTearDown(container.dispose);

    // قبل الاختيار: اللوحة على «كل الفروع».
    expect(container.read(dashboardFilterProvider).branchId, isNull);

    // اختيار فرع من أي شاشة = الاختيار العام، واللوحة تتبعه.
    await container.read(companyContextProvider.notifier).selectBranch(
          fake.branches[1],
        );
    expect(container.read(dashboardFilterProvider).branchId, 'b-2');

    // «كل الفروع» في اللوحة فلتر تجميع بس: مش بيمسح فرع الشغل.
    container.read(dashboardFilterProvider.notifier).setBranch(null);
    expect(container.read(dashboardFilterProvider).branchId, isNull);
    expect(container.read(companyContextProvider).currentBranch?.id, 'b-2');
  });
}
