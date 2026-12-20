// Golden + قاعدة الزرار الواحد لشاشة الموردين على 390.
//
// القاعدة: الإضافة الأساسية فوق القايمة (في صف الفلاتر) — والزرار مايتكررش.
// لما القايمة فاضية بيختفي زرار صف الفلاتر ويبقى زرار الحالة الفاضية بس.
//
// البيانات مزيّفة — الغرض تثبيت الشكل والقاعدة مش الأرقام.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier.dart';
import 'package:hesabi/features/suppliers/presentation/pages/suppliers_page.dart';
import 'package:hesabi/features/suppliers/presentation/providers/supplier_providers.dart';
import 'package:hesabi/features/suppliers/presentation/providers/supplier_stats_providers.dart';

import 'golden_harness.dart';

Supplier _supplier(String id, String name, String code) => Supplier(
      id: id,
      companyId: 'co-1',
      name: name,
      code: code,
      phone: '0105555000$id',
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

class _FakeSuppliers extends SuppliersNotifier {
  _FakeSuppliers(this._rows);

  final List<Supplier> _rows;

  @override
  Future<List<Supplier>> build() async => _rows;
}

List<Override> _overrides(List<Supplier> rows) => <Override>[
      suppliersProvider.overrideWith(() => _FakeSuppliers(rows)),
      supplierCountsProvider.overrideWith(
        (Ref ref) async => SupplierCounts(
          total: rows.length,
          active: rows.length,
          inactive: 0,
        ),
      ),
      supplierBalancesProvider.overrideWith(
        (Ref ref) async => <String, SupplierBalance>{},
      ),
    ];

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('الموردون — الزرار في صف الفلاتر على 390', (
    WidgetTester tester,
  ) async {
    await pumpGolden(
      tester,
      const SuppliersPage(),
      overrides: _overrides(<Supplier>[
        _supplier('1', 'مورد أول', 'SUP-001'),
        _supplier('2', 'مورد تاني', 'SUP-002'),
      ]),
    );

    // زرار واحد بس، وفوق القايمة — مش مدفون في ⋮.
    expect(find.text('إضافة مورد'), findsOneWidget);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/suppliers_390.png'),
    );
  });

  testWidgets('الموردون — قايمة فاضية: زرار واحد بس', (
    WidgetTester tester,
  ) async {
    await pumpGolden(
      tester,
      const SuppliersPage(),
      overrides: _overrides(const <Supplier>[]),
    );

    // الحالة الفاضية عندها زرارها، وصف الفلاتر بيسيب مكانه — مفيش تكرار.
    expect(find.text('إضافة مورد'), findsOneWidget);
    expect(find.text('لا يوجد موردون'), findsOneWidget);
  });
}
