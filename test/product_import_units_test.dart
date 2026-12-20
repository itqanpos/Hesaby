// test/product_import_units_test.dart
//
// الاستيراد بقى يدعم أكتر من وحدة للصنف: صفوف بنفس اسم الصنف بتتجمع في صنف
// واحد، الأول = الوحدة الأساسية، والباقي وحدات بمعامل تحويل.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/product_import/domain/entities/import_field.dart';
import 'package:hesabi/features/product_import/domain/entities/import_mapping.dart';
import 'package:hesabi/features/product_import/domain/entities/import_plan.dart';
import 'package:hesabi/features/product_import/domain/entities/parsed_table.dart';
import 'package:hesabi/features/product_import/domain/services/product_import_planner.dart';

const ImportMapping _mapping = ImportMapping(<ImportField, int?>{
  ImportField.name: 0,
  ImportField.unit: 1,
  ImportField.conversionFactor: 2,
  ImportField.salePrice: 3,
  ImportField.costPrice: 4,
  ImportField.openingQuantity: 5,
  ImportField.barcode: 6,
});

ParsedTable _table(List<List<String>> rows) => ParsedTable(
      fileName: 'أصناف.xlsx',
      headers: const <String>[
        'الاسم',
        'الوحدة',
        'معامل التحويل',
        'سعر البيع',
        'التكلفة',
        'الكمية',
        'الباركود',
      ],
      rows: rows,
    );

ImportPlan _plan(List<List<String>> rows) => const ProductImportPlanner()
    .buildPlan(
      table: _table(rows),
      mapping: _mapping,
      existingProducts: const <Never>[],
      existingUnits: const <Never>[],
      updateExisting: false,
    );

void main() {
  test('صفوف نفس الاسم بتتجمع في صنف واحد بوحدات', () {
    final ImportPlan plan = _plan(<List<String>>[
      <String>['أرز مصري', 'كيس', '1', '30', '26', '10', '62210001000001'],
      <String>['أرز مصري', 'كرتونة', '12', '340', '', '5', ''],
      <String>['أرز مصري', 'شيكارة', '24', '650', '', '', ''],
    ]);

    expect(plan.rows.length, 1);
    final ImportRow row = plan.rows.single;
    expect(row.status, ImportRowStatus.add);
    expect(row.unitName, 'كيس');
    expect(row.salePrice, 30);
    // الكمية الافتتاحية من صف الوحدة الأساسية بس.
    expect(row.quantityToWrite, 10);
    expect(row.extraUnits.length, 2);
    expect(row.extraUnits.map((ImportUnitLine u) => u.unitName),
        <String>['كرتونة', 'شيكارة']);
    expect(row.extraUnits.map((ImportUnitLine u) => u.conversionFactor),
        <double>[12, 24]);
    expect(row.extraUnits.map((ImportUnitLine u) => u.sellingPrice),
        <double>[340, 650]);
    expect(row.writableExtraUnits.length, 2);
    // كمية صف الوحدة الإضافية مش بتتحول لحركة مخزون.
    expect(row.notes.join(' '), contains('الكمية الافتتاحية بتتاخد من صف الوحدة'));
  });

  test('وحدة مكررة لنفس الصنف بتتخطى بسبب واضح', () {
    final ImportPlan plan = _plan(<List<String>>[
      <String>['سكر', 'كيس', '1', '20', '', '', ''],
      <String>['سكر', 'كرتونة', '12', '220', '', '', ''],
      <String>['سكر', 'كرتونة', '12', '230', '', '', ''],
    ]);

    final ImportRow row = plan.rows.single;
    expect(row.extraUnits.length, 2);
    expect(row.extraUnits[0].isValid, isTrue);
    expect(row.extraUnits[1].isValid, isFalse);
    expect(row.extraUnits[1].problem, contains('مكررة'));
    expect(row.writableExtraUnits.length, 1);
  });

  test('معامل التحويل فاضي في وحدة إضافية بيمنعها', () {
    final ImportPlan plan = _plan(<List<String>>[
      <String>['زيت', 'لتر', '1', '80', '', '', ''],
      <String>['زيت', 'جركن', '', '900', '', '', ''],
    ]);

    final ImportRow row = plan.rows.single;
    expect(row.writableExtraUnits, isEmpty);
    expect(row.extraUnits.single.problem, contains('معامل التحويل'));
    expect(row.notes.join(' '), contains('اتخطت'));
  });

  test('صنفين مختلفين بيفضلوا صفين', () {
    final ImportPlan plan = _plan(<List<String>>[
      <String>['أرز', 'كيس', '1', '30', '', '5', ''],
      <String>['زيت', 'لتر', '1', '80', '', '', ''],
    ]);

    expect(plan.rows.length, 2);
    expect(plan.rows.every((ImportRow r) => r.extraUnits.isEmpty), isTrue);
  });

  test('معامل التحويل على الوحدة الأساسية بيتخطى بملاحظة', () {
    final ImportPlan plan = _plan(<List<String>>[
      <String>['دقيق', 'كيس', '5', '40', '', '', ''],
    ]);

    final ImportRow row = plan.rows.single;
    expect(row.unitName, 'كيس');
    expect(row.extraUnits, isEmpty);
    expect(row.notes.join(' '), contains('معاملها 1'));
  });
}
