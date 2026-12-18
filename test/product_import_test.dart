// test/product_import_test.dart

import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/inventory/domain/entities/stock_movement.dart';
import 'package:hesabi/features/inventory/domain/repositories/inventory_repository.dart';
import 'package:hesabi/features/product_import/data/product_import_executor.dart';
import 'package:hesabi/features/product_import/data/services/table_file_reader.dart';
import 'package:hesabi/features/product_import/domain/entities/import_field.dart';
import 'package:hesabi/features/product_import/domain/entities/import_mapping.dart';
import 'package:hesabi/features/product_import/domain/entities/import_plan.dart';
import 'package:hesabi/features/product_import/domain/entities/parsed_table.dart';
import 'package:hesabi/features/product_import/domain/services/delimited_text_reader.dart';
import 'package:hesabi/features/product_import/domain/services/import_cell_reader.dart';
import 'package:hesabi/features/product_import/domain/services/product_import_planner.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/domain/repositories/product_repository.dart';
import 'package:hesabi/features/products/domain/repositories/unit_repository.dart';

Product _product({
  required String id,
  required String name,
  String? barcode,
  double cost = 10,
  double sale = 15,
  String unitId = 'u1',
}) {
  return Product(
    id: id,
    companyId: 'co1',
    defaultUnitId: unitId,
    name: name,
    costPrice: cost,
    sellingPrice: sale,
    isActive: true,
    barcode: barcode,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

Unit _unit({required String id, required String name}) {
  return Unit(
    id: id,
    companyId: 'co1',
    name: name,
    isActive: true,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

ParsedTable _table(String csv, {String fileName = 'أصناف.csv'}) {
  return const TableFileReader().fromDelimitedText(csv, fileName: fileName);
}

void main() {
  group('قراءة CSV', () {
    test('فاصلة جوّه التنصيص وسطر جوّه الخلية وBOM وCRLF', () {
      final DelimitedText parsed = readDelimitedText(
        '\uFEFFالاسم,السعر\r\n"شاي, أكياس كبيرة",12.50\r\n"ملاحظة\r\nسطرين",3\r\n',
      );
      expect(parsed.delimiter, ',');
      expect(parsed.rows.length, 3);
      expect(parsed.rows[1][0], 'شاي, أكياس كبيرة');
      expect(parsed.rows[2][0], 'ملاحظة\r\nسطرين');
    });

    test('فاصل سيمي كولون وTSV', () {
      expect(readDelimitedText('a;b;c\n1;2;3').delimiter, ';');
      expect(readDelimitedText('a\tb\tc\n1\t2\t3').delimiter, '\t');
      expect(readDelimitedText('a;b;c\n1;2;3').rows[1], <String>['1', '2', '3']);
    });

    test('السطور الفاضية بتتشال', () {
      final DelimitedText parsed = readDelimitedText('a,b\n1,2\n,\n\n3,4\n');
      expect(parsed.rows.length, 3);
    });
  });

  group('قراءة الأرقام', () {
    test('أرقام عربية ولاتينية وفاصلة عشرية', () {
      expect(readCellAmount('٢٥', label: 'س').value, 25);
      expect(readCellAmount('25.5', label: 'س').value, 25.5);
      expect(readCellAmount('25,50', label: 'س').value, 25.5);
      expect(readCellAmount('1,250.50', label: 'س').value, 1250.5);
      expect(readCellAmount('1,250', label: 'س').value, 1250);
      expect(readCellAmount('25 ج.م', label: 'س').value, 25);
      expect(readCellAmount(' 12 ', label: 'س').value, 12);
    });

    test('المرفوض بيقول سببه', () {
      expect(readCellAmount('', label: 'سعر البيع').isBlank, isTrue);
      expect(readCellAmount('مش متاح', label: 'سعر البيع').problem,
          'سعر البيع مش رقم');
      expect(readCellAmount('-5', label: 'سعر البيع').problem, 'سعر البيع سالب');
      expect(readCellAmount('1.2.3', label: 'سعر البيع').problem,
          'سعر البيع مش رقم');
    });

    test('الباركود الرقمي من Excel بيتشال منه العشري', () {
      expect(readBarcode('6221031.0'), '6221031');
      expect(readBarcode(' 6221031 '), '6221031');
      expect(readBarcode('ABC-12'), 'ABC-12');
      expect(readBarcode(''), isNull);
    });
  });

  group('تخمين ربط الأعمدة', () {
    test('ملف عربي بأسماء مختلفة', () {
      final ImportMapping mapping = guessMapping(<String>[
        'كود الصنف',
        'اسم الصنف',
        'الوحدة',
        'سعر الشراء',
        'سعر البيع',
        'الرصيد الافتتاحي',
      ]);
      expect(mapping.columnFor(ImportField.barcode), 0);
      expect(mapping.columnFor(ImportField.name), 1);
      expect(mapping.columnFor(ImportField.unit), 2);
      expect(mapping.columnFor(ImportField.costPrice), 3);
      expect(mapping.columnFor(ImportField.salePrice), 4);
      expect(mapping.columnFor(ImportField.openingQuantity), 5);
      expect(mapping.isComplete, isTrue);
    });

    test('ملف إنجليزي', () {
      final ImportMapping mapping = guessMapping(<String>[
        'Item',
        'Unit',
        'Cost',
        'Price',
        'Barcode',
        'Qty',
      ]);
      expect(mapping.columnFor(ImportField.name), 0);
      expect(mapping.columnFor(ImportField.costPrice), 2);
      expect(mapping.columnFor(ImportField.salePrice), 3);
      expect(mapping.columnFor(ImportField.barcode), 4);
      expect(mapping.columnFor(ImportField.openingQuantity), 5);
    });

    test('عمود واحد ميتستخدمش مرتين، والغامض بيفضل فاضي', () {
      final ImportMapping mapping = guessMapping(<String>['الاسم', 'الوحدة']);
      expect(mapping.columnFor(ImportField.name), 0);
      expect(mapping.columnFor(ImportField.unit), 1);
      expect(mapping.columnFor(ImportField.salePrice), isNull);
      expect(mapping.missingRequired, <ImportField>[ImportField.salePrice]);
    });
  });

  group('خطة الاستيراد', () {
    const ProductImportPlanner planner = ProductImportPlanner();
    final List<Unit> units = <Unit>[
      _unit(id: 'u1', name: 'قطعة'),
      _unit(id: 'u2', name: 'كرتونة'),
    ];

    test('ملف محل حقيقي: 250 صف، فاضي، عربي بمسافات، عشري، باركود مكرر', () {
      final StringBuffer csv = StringBuffer(
        'الاسم,الوحدة,سعر البيع,التكلفة,الباركود,الكمية\n',
      );
      for (int i = 1; i <= 240; i++) {
        csv.writeln('صنف رقم $i,قطعة,${(i + 0.5).toStringAsFixed(2)},'
            '${(i - 0.5).toStringAsFixed(2)},62210$i,$i');
      }
      // اسم فيه مسافات زيادة — يتسجل بمسافة واحدة
      csv.writeln('شاي  العروسة   الكبير,كرتونة,120.50,100,,24');
      // صف فاضي
      csv.writeln(',,,,,');
      // سعر مش رقم
      csv.writeln('سكر,قطعة,مش متاح,10,,5');
      // اسم مكرر
      csv.writeln('صنف رقم 1,قطعة,5,4,,1');
      // باركود مكرر
      csv.writeln('بهارات,قطعة,20,15,622101,2');
      // وحدة مش موجودة
      csv.writeln('زيت,جالون,60,50,,3');
      // كمية فاضية وتكلفة فاضية
      csv.writeln('خل,قطعة,12,,,');
      // المجموع: 240 + 7 = 247 صف بيانات
      final ParsedTable table = _table(csv.toString());
      final ImportPlan plan = planner.buildPlan(
        table: table,
        mapping: guessMapping(table.headers),
        existingProducts: const <Product>[],
        existingUnits: units,
        updateExisting: false,
      );

      // السطر الفاضي بيتشال وقت القراءة نفسها، مش بيتحسب صف في الخطة.
      expect(plan.totalRows, 246);
      expect(plan.emptyCount, 0);
      // سعر مش رقم + اسم مكرر + باركود مكرر
      expect(plan.errorCount, 3);
      expect(plan.addCount, 243);
      expect(plan.newUnits, <String>['جالون']);
      // «خل» مفيش لها كمية افتتاحية، فمفيش حركة مخزون
      expect(plan.movementCount, 242);

      final ImportRow tea = plan.rows.firstWhere(
        (ImportRow row) => row.name.startsWith('شاي'),
      );
      expect(tea.name, 'شاي العروسة الكبير');
      expect(tea.salePrice, 120.5);
      expect(tea.openingQuantity, 24);
      expect(tea.status, ImportRowStatus.add);

      final ImportRow sugar = plan.rows.firstWhere(
        (ImportRow row) => row.name == 'سكر',
      );
      expect(sugar.problems, <String>['سعر البيع مش رقم']);

      final ImportRow duplicateName = plan.rows.lastWhere(
        (ImportRow row) => row.name == 'صنف رقم 1',
      );
      expect(duplicateName.problems.first, contains('الاسم مكرر في الملف'));

      final ImportRow duplicateBarcode = plan.rows.firstWhere(
        (ImportRow row) => row.name == 'بهارات',
      );
      expect(duplicateBarcode.problems.first, contains('باركود مكرر في الملف'));

      final ImportRow vinegar = plan.rows.firstWhere(
        (ImportRow row) => row.name == 'خل',
      );
      expect(vinegar.notes, <String>['التكلفة فاضية — هتتسجل صفر']);
      expect(vinegar.costPrice, 0);
    });

    test('الصنف الموجود: باركود الأول وبعده الاسم، ومش بيتكتب من غير اختيار', () {
      final ParsedTable table = _table(
        'الاسم,الوحدة,سعر البيع,الباركود\n'
        'شاي,قطعة,20,111\n'
        'سكر,قطعة,30,\n'
        'ملح,قطعة,5,999\n',
      );
      final List<Product> existing = <Product>[
        _product(id: 'p1', name: 'شاي العروسة', barcode: '111'),
        _product(id: 'p2', name: 'سكر'),
      ];

      final ImportPlan skip = planner.buildPlan(
        table: table,
        mapping: guessMapping(table.headers),
        existingProducts: existing,
        existingUnits: units,
        updateExisting: false,
      );
      expect(skip.duplicateCount, 2);
      expect(skip.addCount, 1);
      expect(skip.writeCount, 1);

      final ImportPlan update = planner.buildPlan(
        table: table,
        mapping: guessMapping(table.headers),
        existingProducts: existing,
        existingUnits: units,
        updateExisting: true,
      );
      expect(update.updateCount, 2);
      expect(update.rows.first.existingProductId, 'p1');
      expect(update.rows[1].existingProductId, 'p2');
      expect(update.writeCount, 3);
    });

    test('الكمية الافتتاحية للصنف الموجود بتتقال كملاحظة مش بتتكتب', () {
      final ParsedTable table = _table(
        'الاسم,الوحدة,سعر البيع,الكمية\nشاي,قطعة,20,7\n',
      );
      final ImportPlan plan = planner.buildPlan(
        table: table,
        mapping: guessMapping(table.headers),
        existingProducts: <Product>[_product(id: 'p1', name: 'شاي')],
        existingUnits: units,
        updateExisting: true,
      );
      expect(
        plan.rows.single.notes,
        containsAll(<String>[
          'التكلفة فاضية — هتتسجل صفر',
          'الصنف موجود — الكمية الافتتاحية مش هتتسجل',
        ]),
      );
      expect(plan.movementCount, 0);
    });
  });

  group('قراءة xlsx', () {
    test('ملف Excel بيتقرا زي CSV', () {
      final Excel book = Excel.createExcel();
      final Sheet sheet = book['Sheet1'];
      sheet.appendRow(<CellValue>[
        TextCellValue('اسم الصنف'),
        TextCellValue('الوحدة'),
        TextCellValue('سعر البيع'),
        TextCellValue('الكمية'),
      ]);
      sheet.appendRow(<CellValue>[
        TextCellValue('شاي'),
        TextCellValue('قطعة'),
        DoubleCellValue(12.5),
        IntCellValue(24),
      ]);
      final List<int>? encoded = book.encode();
      final ParsedTable table = const TableFileReader().read(
        ImportFile(
          name: 'أصناف.xlsx',
          bytes: Uint8List.fromList(encoded!),
        ),
      );
      expect(table.headers.first, 'اسم الصنف');
      expect(table.rows.length, 1);
      expect(table.rows.first[2], '12.5');
      expect(table.rows.first[3], '24');
    });

    test('ملف مش UTF-8 بيترفض برسالة واضحة', () {
      final Uint8List bytes = Uint8List.fromList(<int>[
        0xC7,
        0xE1,
        0xC7,
        0xD3,
        0xE3,
        0x0A,
      ]);
      expect(
        () => const TableFileReader()
            .read(ImportFile(name: 'أصناف.csv', bytes: bytes)),
        throwsA(isA<ImportException>().having(
          (ImportException e) => e.message,
          'message',
          contains('UTF-8'),
        )),
      );
    });
  });

  group('تنفيذ الاستيراد', () {
    test('بيضيف الأصناف ويكتب حركة افتتاحية في المخزن المختار', () async {
      final _RecordingProducts products = _RecordingProducts();
      final _RecordingUnits unitsRepo = _RecordingUnits(
        existing: <Unit>[_unit(id: 'u1', name: 'قطعة')],
      );
      final _RecordingInventory inventory = _RecordingInventory();
      final SupabaseProductImportExecutor executor =
          SupabaseProductImportExecutor(
        products: products,
        units: unitsRepo,
        inventory: inventory,
      );

      final ParsedTable table = _table(
        'الاسم,الوحدة,سعر البيع,التكلفة,الباركود,الكمية\n'
        'شاي,قطعة,20,15,111,10\n'
        'زيت,جالون,60,50,,2\n',
      );
      final ImportPlan plan = const ProductImportPlanner().buildPlan(
        table: table,
        mapping: guessMapping(table.headers),
        existingProducts: const <Product>[],
        existingUnits: <Unit>[_unit(id: 'u1', name: 'قطعة')],
        updateExisting: false,
      );

      final ImportExecutionResult result = await executor.execute(
        companyId: 'co1',
        branchId: 'b1',
        warehouseId: 'w1',
        plan: plan,
        existingUnits: <Unit>[_unit(id: 'u1', name: 'قطعة')],
        fileName: 'أصناف.csv',
      );

      expect(result.added, 2);
      expect(result.failed, 0);
      expect(products.created, <String>['شاي', 'زيت']);
      expect(unitsRepo.created, <String>['جالون']);
      expect(inventory.movements.length, 2);
      expect(inventory.movements.first.movementType,
          StockMovementType.openingBalance);
      expect(inventory.movements.first.quantity, 10);
      expect(inventory.movements.first.warehouseId, 'w1');
      expect(inventory.movements.first.unitCost, 15);
    });
  });
}

// -----------------------------------------------------------------------------
// بدائل تسجيل: بتسجّل اللي اتحفظ بدل ما تكلّم Supabase
// -----------------------------------------------------------------------------

class _RecordingProducts implements ProductRepository {
  final List<String> created = <String>[];
  final List<String> updated = <String>[];

  @override
  Future<Product> createProduct({
    required String companyId,
    required String name,
    required String defaultUnitId,
    required double costPrice,
    required double sellingPrice,
    String? categoryId,
    String? sku,
    String? barcode,
    String? description,
    double? minSellingPrice,
    double? taxRate,
  }) async {
    created.add(name);
    return _product(
      id: 'new-${created.length}',
      name: name,
      barcode: barcode,
      cost: costPrice,
      sale: sellingPrice,
      unitId: defaultUnitId,
    );
  }

  @override
  Future<Product> updateProduct({
    required String productId,
    String? name,
    String? defaultUnitId,
    String? categoryId,
    bool clearCategory = false,
    String? sku,
    bool clearSku = false,
    String? barcode,
    bool clearBarcode = false,
    String? description,
    bool clearDescription = false,
    double? costPrice,
    double? sellingPrice,
    double? minSellingPrice,
    bool clearMinSellingPrice = false,
    double? taxRate,
    bool clearTaxRate = false,
    bool? isActive,
  }) async {
    updated.add(productId);
    return _product(id: productId, name: name ?? productId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _RecordingUnits implements UnitRepository {
  _RecordingUnits({required this.existing});

  final List<Unit> existing;
  final List<String> created = <String>[];

  @override
  Future<List<Unit>> listUnits(String companyId) async => existing;

  @override
  Future<Unit> createUnit({
    required String companyId,
    required String name,
    String? symbol,
  }) async {
    created.add(name);
    return _unit(id: 'unit-${created.length}', name: name);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _RecordingMovement {
  _RecordingMovement({
    required this.productId,
    required this.movementType,
    required this.quantity,
    required this.warehouseId,
    required this.unitCost,
  });

  final String productId;
  final String movementType;
  final double quantity;
  final String? warehouseId;
  final double? unitCost;
}

class _RecordingInventory implements InventoryRepository {
  final List<_RecordingMovement> movements = <_RecordingMovement>[];

  @override
  Future<StockMovement> recordMovement({
    required String companyId,
    required String branchId,
    required String productId,
    required String movementType,
    required double quantity,
    String? unitId,
    String? warehouseId,
    double? unitCost,
    String? referenceType,
    String? referenceId,
    String? notes,
  }) async {
    movements.add(_RecordingMovement(
      productId: productId,
      movementType: movementType,
      quantity: quantity,
      warehouseId: warehouseId,
      unitCost: unitCost,
    ));
    return StockMovement(
      id: 'm${movements.length}',
      companyId: companyId,
      branchId: branchId,
      productId: productId,
      movementType: movementType,
      quantity: quantity,
      createdAt: DateTime.utc(2026, 1, 1),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
