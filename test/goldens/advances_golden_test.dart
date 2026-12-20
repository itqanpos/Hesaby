// Golden لشاشة «السلف» على 390: 3 سلف بحالات مختلفة.
//
// البيانات مزيّفة — الغرض تثبيت الشكل مش الأرقام.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/employees/domain/entities/employee_advance.dart';
import 'package:hesabi/features/employees/domain/entities/payroll_totals.dart';
import 'package:hesabi/features/employees/presentation/pages/advances_page.dart';
import 'package:hesabi/features/employees/presentation/providers/payroll_providers.dart';

import 'golden_harness.dart';

EmployeeAdvance _advance(
  String id,
  String employee,
  double amount,
  double remaining,
  AdvanceStatus status,
) =>
    EmployeeAdvance(
      id: id,
      companyId: 'c1',
      employeeId: 'e-$id',
      employeeName: employee,
      amount: amount,
      remainingAmount: remaining,
      advanceDate: DateTime(2026, 12, 10),
      status: status,
      createdAt: DateTime(2026, 12, 10),
      updatedAt: DateTime(2026, 12, 10),
    );

class _FakeAdvances extends AdvancesNotifier {
  @override
  Future<List<EmployeeAdvance>> build() async => <EmployeeAdvance>[
        _advance('1', 'أحمد مصطفي', 2000, 2000, AdvanceStatus.open),
        _advance('2', 'محمود عبد الله', 1500, 500, AdvanceStatus.partiallyDeducted),
        _advance('3', 'سيد إبراهيم', 800, 0, AdvanceStatus.deducted),
      ];
}

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('السلف — 3 سلف 390', (WidgetTester tester) async {
    await pumpGolden(
      tester,
      const AdvancesPage(),
      overrides: <Override>[
        advancesProvider.overrideWith(_FakeAdvances.new),
        advancesTotalsProvider.overrideWith(
          (Ref ref) async => const AdvancesTotals(
            advancesCount: 3,
            openCount: 2,
            openRemaining: 2500,
            totalPaid: 4300,
          ),
        ),
      ],
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/advances_390.png'),
    );
  });
}
