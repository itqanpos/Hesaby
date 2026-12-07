// test/features/warehouses/add_warehouse_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/warehouse_transfer/domain/entities/warehouse_option.dart';
import 'package:hesabi/features/warehouses/data/warehouse_admin_repository.dart';
import 'package:hesabi/features/warehouses/presentation/dialogs/add_warehouse_dialog.dart';

const WarehouseOption _main1 = WarehouseOption(
  id: 'wh-1',
  name: 'المخزن الرئيسي - المنصورة',
  kind: 'main',
  branchId: 'b-1',
);
const WarehouseOption _main2 = WarehouseOption(
  id: 'wh-2',
  name: 'مخزن طلخا',
  kind: 'main',
  branchId: 'b-2',
);
const WarehouseOption _custody = WarehouseOption(
  id: 'wh-3',
  name: 'عهدة المندوب',
  kind: 'rep_custody',
  branchId: 'b-1',
);

final Branch _branch = Branch(
  id: 'b-1',
  companyId: 'c-1',
  name: 'المنصورة',
  isActive: true,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

class _FakeWarehouseRepository implements WarehouseCreator {

  String? lastName;
  String? lastBranchId;

  @override
  Future<WarehouseOption> createWarehouse({
    required String companyId,
    required String branchId,
    required String name,
  }) async {
    lastName = name;
    lastBranchId = branchId;
    return WarehouseOption(
      id: 'wh-new',
      name: name,
      kind: 'main',
      branchId: branchId,
    );
  }
}

void main() {
  group('inBranch', () {
    test('keeps only main warehouses of that branch', () {
      final List<WarehouseOption> result = AddWarehouseDialog.inBranch(
        <WarehouseOption>[_main1, _main2, _custody],
        'b-1',
      );
      expect(result.map((WarehouseOption w) => w.id), <String>['wh-1']);
    });
  });

  group('nameError', () {
    test('empty and whitespace-only are rejected', () {
      expect(AddWarehouseDialog.nameError('', <WarehouseOption>[]),
          'اسم المخزن مطلوب');
      expect(AddWarehouseDialog.nameError('   ', <WarehouseOption>[]),
          'اسم المخزن مطلوب');
    });

    test('a duplicate name in the same branch is rejected', () {
      expect(
        AddWarehouseDialog.nameError('المخزن الرئيسي - المنصورة', <WarehouseOption>[_main1]),
        'فيه مخزن في الفرع ده بنفس الاسم',
      );
    });

    test('duplicate detection ignores extra spaces and case', () {
      expect(
        AddWarehouseDialog.nameError('  المخزن   الرئيسي - المنصورة ',
            <WarehouseOption>[_main1]),
        'فيه مخزن في الفرع ده بنفس الاسم',
      );
    });

    test('a name longer than the limit is rejected', () {
      expect(
        AddWarehouseDialog.nameError('م' * 61, <WarehouseOption>[]),
        'الاسم أطول من 60 حرف',
      );
    });

    test('a new name passes', () {
      expect(
        AddWarehouseDialog.nameError('مخزن المنصورة الجديد', <WarehouseOption>[_main1]),
        isNull,
      );
    });
  });

  group('dialog', () {
    Future<_FakeWarehouseRepository> pumpDialog(
      WidgetTester tester, {
      List<WarehouseOption> existing = const <WarehouseOption>[_main1],
    }) async {
      final _FakeWarehouseRepository repo = _FakeWarehouseRepository();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: AddWarehouseDialog(
                companyId: 'c-1',
                branch: _branch,
                existing: existing,
                repository: repo,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return repo;
    }

    testWidgets('save is disabled until a valid name is typed', (tester) async {
      await pumpDialog(tester);

      final FilledButton save = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'إضافة'),
      );
      expect(save.onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'مخزن طلخا');
      await tester.pumpAndSettle();

      final FilledButton enabled = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'إضافة'),
      );
      expect(enabled.onPressed, isNotNull);
    });

    testWidgets('a duplicate name blocks save and shows the error',
        (tester) async {
      await pumpDialog(tester);

      await tester.enterText(find.byType(TextField), 'المخزن الرئيسي - المنصورة');
      await tester.pumpAndSettle();

      expect(find.text('فيه مخزن في الفرع ده بنفس الاسم'), findsOneWidget);
      final FilledButton save = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'إضافة'),
      );
      expect(save.onPressed, isNull);
    });

    testWidgets('saving sends the trimmed name and the branch', (tester) async {
      final _FakeWarehouseRepository repo = await pumpDialog(tester);

      await tester.enterText(find.byType(TextField), '  مخزن   طلخا  ');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'إضافة'));
      await tester.pumpAndSettle();

      expect(repo.lastName, 'مخزن طلخا');
      expect(repo.lastBranchId, 'b-1');
    });
  });
}
