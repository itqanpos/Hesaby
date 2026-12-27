// test/product_import_test.dart

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException;
import 'package:hesabi/features/product_import/data/import_error_text.dart';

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
import 'package:hesabi/features/product_import/domain/services/import_match_source.dart';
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
      // سعر مش رقم = خطأ. الاسم المكرر والباركود المكرر تحذير (الصف بيتجاهل)
      // مش خطأ: بيانات الصف نفسه سليمة.
      expect(plan.errorCount, 1);
      expect(plan.duplicateCount, 2);
      expect(plan.addCount, 243);

      // الصف المكرر بيقول هو مكرر لسطر كام، ومش بيتحسب خطأ.
      final List<ImportRow> duplicates = plan.rows
          .where((ImportRow row) => row.status == ImportRowStatus.duplicate)
          .toList();
      expect(duplicates, hasLength(2));
      for (final ImportRow row in duplicates) {
        expect(row.problems, isEmpty);
        expect(
          row.notes.any((String note) => note.contains('مكرر لسطر')),
          isTrue,
          reason: row.notes.join(' | '),
        );
      }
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
      expect(duplicateName.status, ImportRowStatus.duplicate);
      expect(duplicateName.problems, isEmpty);
      expect(duplicateName.notes.first, contains('مكرر لسطر'));

      final ImportRow duplicateBarcode = plan.rows.firstWhere(
        (ImportRow row) => row.name == 'بهارات',
      );
      expect(duplicateBarcode.status, ImportRowStatus.duplicate);
      expect(duplicateBarcode.problems, isEmpty);
      expect(duplicateBarcode.notes.first, contains('مكرر لسطر'));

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
          'الصنف موجود — الكمية مش هتتسجل (اخترت تجاهل)',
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

  group('xlsx زي ما بيتولد من برامج تانية', () {
    test('مسار الشيت مطلق (زي openpyxl) بيتقرا', () {
      final ParsedTable table = const TableFileReader().read(ImportFile(
        name: 'أصناف.xlsx',
        bytes: _buildXlsx(absoluteTarget: true, inlineStrings: false),
      ));
      expect(table.headers, <String>['الاسم', 'الوحدة', 'سعر البيع']);
      expect(table.rows.length, 1);
      expect(table.rows.first.first, 'شاي العروسة');
      expect(table.rows.first[2], '25.5');
    });

    test('نصوص inline بدل sharedStrings بتتقرا', () {
      final ParsedTable table = const TableFileReader().read(ImportFile(
        name: 'أصناف.xlsx',
        bytes: _buildXlsx(absoluteTarget: false, inlineStrings: true),
      ));
      expect(table.headers.first, 'الاسم');
      expect(table.rows.first.first, 'شاي العروسة');
      expect(table.rows.first[2], '25.5');
    });
  });

  group('تنفيذ الاستيراد', () {
    test('لو الحركة فشلت، الصنف اللي اتخلق بيتشال ومفيش صف بيتحسب', () async {
      final _RecordingProducts products = _RecordingProducts();
      final _RecordingUnits unitsRepo = _RecordingUnits(
        existing: <Unit>[_unit(id: 'u1', name: 'قطعة')],
      );
      final _RecordingInventory inventory = _RecordingInventory(failOnCall: 2);
      final SupabaseProductImportExecutor executor =
          SupabaseProductImportExecutor(
        products: products,
        units: unitsRepo,
        inventory: inventory,
      );

      final ParsedTable table = _table(
        'الاسم,الوحدة,سعر البيع,التكلفة,الكمية\n'
        'شاي,قطعة,20,15,10\n'
        'زيت,قطعة,60,50,2\n',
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

      expect(result.added, 1);
      expect(result.failed, 1);
      expect(result.failures.single.rowNumber, 3);
      // الاتنين اتخلقوا، والتاني اتشال: مفيش صنف سايب بلا كمية.
      expect(products.created, <String>['شاي', 'زيت']);
      expect(products.deleted, <String>['new-2']);
      expect(products.rows.map((Product p) => p.name), <String>['شاي']);
      expect(inventory.movements.length, 1);
    });

    test('إعادة المحاولة بعد فشل جزئي مش بتكرر اللي اتسجل', () async {
      final List<Unit> units = <Unit>[_unit(id: 'u1', name: 'قطعة')];
      final ParsedTable table = _table(
        'الاسم,الوحدة,سعر البيع,التكلفة,الباركود,الكمية\n'
        'شاي,قطعة,20,15,111,10\n'
        'زيت,قطعة,60,50,222,2\n'
        'سكر,قطعة,30,25,333,5\n',
      );

      // المحاولة الأولى: الصف التالت بيفشل في الحركة.
      final _RecordingProducts products = _RecordingProducts();
      final _RecordingInventory failing = _RecordingInventory(failOnCall: 3);
      final SupabaseProductImportExecutor first =
          SupabaseProductImportExecutor(
        products: products,
        units: _RecordingUnits(existing: units),
        inventory: failing,
      );
      final ImportPlan planA = const ProductImportPlanner().buildPlan(
        table: table,
        mapping: guessMapping(table.headers),
        existingProducts: const <Product>[],
        existingUnits: units,
        updateExisting: false,
      );
      final ImportExecutionResult runA = await first.execute(
        companyId: 'co1',
        branchId: 'b1',
        warehouseId: 'w1',
        plan: planA,
        existingUnits: units,
        fileName: 'أصناف.csv',
      );
      expect(runA.added, 2);
      expect(runA.failed, 1);
      expect(products.rows.length, 2);

      // المحاولة التانية: نفس الملف على نفس الأصناف اللي اتسجلت.
      final ImportPlan planB = const ProductImportPlanner().buildPlan(
        table: table,
        mapping: guessMapping(table.headers),
        existingProducts: products.rows,
        existingUnits: units,
        updateExisting: true,
      );
      expect(planB.addCount, 1);
      expect(planB.duplicateCount, 0);
      expect(planB.updateCount, 2);
      // الموجود مش بيتكتب عليه مخزون تاني.
      expect(planB.movementCount, 1);

      final _RecordingInventory second = _RecordingInventory();
      final SupabaseProductImportExecutor retry =
          SupabaseProductImportExecutor(
        products: products,
        units: _RecordingUnits(existing: units),
        inventory: second,
      );
      final ImportExecutionResult runB = await retry.execute(
        companyId: 'co1',
        branchId: 'b1',
        warehouseId: 'w1',
        plan: planB,
        existingUnits: units,
        fileName: 'أصناف.csv',
      );

      expect(runB.added, 1);
      expect(runB.updated, 2);
      expect(runB.failed, 0);
      // حركة واحدة بس في المحاولة التانية، للصف اللي كان ناقص.
      expect(second.movements.length, 1);
      // ومجموع الحركات على الصنفين الأولانيين فضل واحدة لكل واحد.
      expect(
        failing.movements.length + second.movements.length,
        3,
      );
      expect(products.rows.length, 3);
    });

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

  group('مطابقة الأصناف على كتالوج كبير', () {
    const ImportMapping mapping = ImportMapping.empty();
    final ImportMapping shopMapping = guessMapping(<String>[
      'الاسم',
      'الوحدة',
      'سعر البيع',
      'التكلفة',
      'الباركود',
      'الكمية',
    ]);

    test('المطابقة بتسأل عن مفاتيح الملف بس، مش كتالوج الشركة', () async {
      final _BigCatalogue catalogue = _BigCatalogue(count: 10000);
      final ParsedTable table = _table(
        'الاسم,الوحدة,سعر البيع,التكلفة,الباركود,الكمية\n'
        'صنف 5000,قطعة,20,15,bc-005000,0\n'
        'صنف جديد,قطعة,20,15,bc-999999,0\n'
        'صنف 7000,قطعة,20,15,,0\n',
      );

      final ({List<String> barcodes, List<String> names}) keys =
          collectMatchKeys(table: table, mapping: shopMapping);
      expect(keys.barcodes, <String>['bc-005000', 'bc-999999']);
      expect(keys.names, <String>['صنف 5000', 'صنف جديد', 'صنف 7000']);

      final List<Product> matches = await catalogue.findMatches(
        companyId: 'co1',
        barcodes: keys.barcodes,
        names: keys.names,
      );

      // اللي اتسأل عنه: مفاتيح الملف بس، وطلب واحد.
      expect(catalogue.askedBarcodes, <String>['bc-005000', 'bc-999999']);
      expect(catalogue.askedNames, <String>['صنف 5000', 'صنف جديد', 'صنف 7000']);
      expect(catalogue.requestCount, 1);
      expect(catalogue.count, 10000);

      expect(matches.length, 2);
      expect(matches.map((Product p) => p.name).toList(),
          <String>['صنف 5000', 'صنف 7000']);

      final ImportPlan plan = const ProductImportPlanner().buildPlan(
        table: table,
        mapping: shopMapping,
        existingProducts: matches,
        existingUnits: <Unit>[_unit(id: 'u1', name: 'قطعة')],
        updateExisting: false,
      );
      expect(
        plan.rows.map((ImportRow row) => row.status).toList(),
        <ImportRowStatus>[
          ImportRowStatus.duplicate,
          ImportRowStatus.add,
          ImportRowStatus.duplicate,
        ],
      );
      expect(plan.writeCount, 1);
    });

    test('ملف ١٨٠٠ صف: المفاتيح بعدد الصفوف وبس', () {
      final StringBuffer csv = StringBuffer('الاسم,الوحدة,سعر البيع,التكلفة,الباركود,الكمية\n');
      for (int i = 1; i <= 1800; i++) {
        csv.writeln('صنف $i,قطعة,10,7,bc-${i.toString().padLeft(6, '0')},0');
      }
      final ParsedTable table = _table(csv.toString());
      final ({List<String> barcodes, List<String> names}) keys =
          collectMatchKeys(table: table, mapping: shopMapping);
      expect(keys.barcodes.length, 1800);
      expect(keys.names.length, 1800);
      expect(table.rows.length, 1800);
    });

    test('مفاتيح المطابقة بتتكرر مرة واحدة لو الاسم مكرر', () {
      final ParsedTable table = _table(
        'الاسم,الوحدة,سعر البيع,التكلفة,الباركود,الكمية\n'
        'شاي,قطعة,20,15,111,0\n'
        'شاي ,قطعة,20,15,111,0\n',
      );
      final ({List<String> barcodes, List<String> names}) keys =
          collectMatchKeys(table: table, mapping: shopMapping);
      expect(keys.barcodes, <String>['111']);
      expect(keys.names, <String>['شاي']);
    });

    test('ربط ناقص من غير عمود اسم أو باركود مش بيكسر', () {
      final ParsedTable table = _table('الوحدة,سعر البيع\nقطعة,20\n');
      final ({List<String> barcodes, List<String> names}) keys =
          collectMatchKeys(table: table, mapping: mapping);
      expect(keys.barcodes, isEmpty);
      expect(keys.names, isEmpty);
    });
  });

  group('كمية الصنف الموجود: القرار مش صامت', () {
    final ImportMapping mapping = guessMapping(<String>[
      'الاسم',
      'الوحدة',
      'سعر البيع',
      'التكلفة',
      'الباركود',
      'الكمية',
    ]);
    final ParsedTable table = _table(
      'الاسم,الوحدة,سعر البيع,التكلفة,الباركود,الكمية\n'
      'جبنة رومي,قطعة,300,240,6221031001234,50\n'
      'صنف جديد,قطعة,20,15,6221031009999,10\n',
    );
    final List<Product> existing = <Product>[
      _product(id: 'p1', name: 'جبنة رومي', barcode: '6221031001234'),
    ];
    final List<Unit> units = <Unit>[_unit(id: 'u1', name: 'قطعة')];

    ImportPlan planFor(ImportQuantityMode mode, {bool update = true}) =>
        const ProductImportPlanner().buildPlan(
          table: table,
          mapping: mapping,
          existingProducts: existing,
          existingUnits: units,
          updateExisting: update,
          existingQuantities: <String, double>{'p1': 12},
          quantityMode: mode,
        );

    test('رصيد فعلي: الحركة = رقم الملف − الرصيد الحالي', () {
      final ImportPlan plan = planFor(ImportQuantityMode.setActual);
      final ImportRow existingRow = plan.rows.first;
      expect(existingRow.status, ImportRowStatus.update);
      expect(existingRow.existingQuantity, 12);
      expect(existingRow.quantityToWrite, 38);
      expect(existingRow.quantityIsOpening, isFalse);
      expect(plan.existingTargetTotal, 50);
      expect(plan.existingCurrentTotal, 12);
      expect(plan.existingDeltaTotal, 38);
      expect(existingRow.notes.join(' '), contains('38'));
    });

    test('رصيد فعلي: الرصيد الحالي أكبر من الملف ← حركة بالسالب', () {
      final ImportPlan plan = const ProductImportPlanner().buildPlan(
        table: table,
        mapping: mapping,
        existingProducts: existing,
        existingUnits: units,
        updateExisting: true,
        existingQuantities: <String, double>{'p1': 80},
        quantityMode: ImportQuantityMode.setActual,
      );
      expect(plan.rows.first.quantityToWrite, -30);
      expect(plan.existingDeltaTotal, -30);
    });

    test('إضافة للمخزون: الحركة = رقم الملف زي ما هو', () {
      final ImportPlan plan = planFor(ImportQuantityMode.addToStock);
      expect(plan.rows.first.quantityToWrite, 50);
      expect(plan.rows.first.notes.join(' '), contains('+50'));
    });

    test('تجاهل: مفيش حركة، والملاحظة بتقول كده', () {
      final ImportPlan plan = planFor(ImportQuantityMode.ignore);
      expect(plan.rows.first.quantityToWrite, 0);
      expect(plan.rows.first.notes.join(' '), contains('اخترت تجاهل'));
    });

    test('من غير تحديث: الصنف الموجود ملاحظته بتقول الكمية مش هتتسجل', () {
      final ImportPlan plan = planFor(ImportQuantityMode.addToStock, update: false);
      expect(plan.rows.first.status, ImportRowStatus.duplicate);
      expect(plan.rows.first.quantityToWrite, 0);
      expect(plan.rows.first.notes.join(' '), contains('مش هتتسجل'));
    });

    test('الصنف الجديد بياخد رصيد افتتاحي زي الأول', () {
      final ImportPlan plan = planFor(ImportQuantityMode.setActual);
      final ImportRow fresh = plan.rows[1];
      expect(fresh.status, ImportRowStatus.add);
      expect(fresh.quantityToWrite, 10);
      expect(fresh.quantityIsOpening, isTrue);
      expect(plan.newStockTotal, 10);
      expect(plan.movementCount, 2);
    });

    test('التنفيذ: تسوية إضافة على صنف موجود + رصيد افتتاحي للجديد', () async {
      final _RecordingProducts products = _RecordingProducts();
      final _RecordingInventory inventory = _RecordingInventory();
      final SupabaseProductImportExecutor executor =
          SupabaseProductImportExecutor(
        products: products,
        units: _RecordingUnits(existing: units),
        inventory: inventory,
      );
      final ImportPlan plan = planFor(ImportQuantityMode.setActual);
      await executor.execute(
        companyId: 'co1',
        branchId: 'b1',
        warehouseId: 'w1',
        plan: plan,
        existingUnits: units,
        fileName: 'أصناف.csv',
      );
      expect(inventory.movements.length, 2);
      expect(inventory.movements.first.movementType,
          StockMovementType.adjustmentIn);
      expect(inventory.movements.first.quantity, 38);
      expect(inventory.movements.first.productId, 'p1');
      expect(inventory.movements.last.movementType,
          StockMovementType.openingBalance);
      expect(inventory.movements.last.quantity, 10);
    });

    test('سقف الباقة من غير hint: الرسالة بتتبني من الكود والنص', () {
      final PlanLimitError? byCode = PlanLimitError.from(
        const PostgrestException(
          message: 'باقة basic تسمح بحد أقصى 500 منتجًا، ولديك 1122 بالفعل.',
          code: '23514',
        ),
      );
      expect(byCode, isNotNull);
      expect(byCode!.message, contains('500'));

      // العلامة في details بدل hint.
      final PlanLimitError? byDetails = PlanLimitError.from(
        const PostgrestException(
          message: 'check_violation',
          code: '23514',
          details: 'PLAN_LIMIT:products usage=1122 limit=500',
        ),
      );
      expect(byDetails?.kind, 'products');

      // رفض عادي مش سقف باقة.
      expect(
        PlanLimitError.from(
          const PostgrestException(message: 'duplicate key', code: '23505'),
        ),
        isNull,
      );
    });

    test('سقف الباقة: الاستيراد بيوقف برسالة السيرفر بدل فشل صف صف', () async {
      final _PlanLimitProducts products = _PlanLimitProducts();
      final SupabaseProductImportExecutor executor =
          SupabaseProductImportExecutor(
        products: products,
        units: _RecordingUnits(existing: units),
        inventory: _RecordingInventory(),
      );
      final ImportPlan plan = const ProductImporterForTest().plan();

      await expectLater(
        executor.execute(
          companyId: 'co1',
          branchId: 'b1',
          warehouseId: 'w1',
          plan: plan,
          existingUnits: units,
          fileName: 'أصناف.csv',
        ),
        throwsA(isA<ImportException>().having(
          (ImportException e) => e.message,
          'message',
          contains('500'),
        )),
      );
      // وقف عند أول صف: مفيش محاولات بعد كده.
      expect(products.attempts, 1);
    });

    test('التنفيذ: رصيد فعلي أقل من الحالي ← حركة خارج بالسالب', () async {
      final _RecordingInventory inventory = _RecordingInventory();
      final SupabaseProductImportExecutor executor =
          SupabaseProductImportExecutor(
        products: _RecordingProducts(),
        units: _RecordingUnits(existing: units),
        inventory: inventory,
      );
      final ImportPlan plan = const ProductImportPlanner().buildPlan(
        table: _table('الاسم,الوحدة,سعر البيع,التكلفة,الباركود,الكمية\n'
            'جبنة رومي,قطعة,300,240,6221031001234,5\n'),
        mapping: mapping,
        existingProducts: existing,
        existingUnits: units,
        updateExisting: true,
        existingQuantities: <String, double>{'p1': 80},
        quantityMode: ImportQuantityMode.setActual,
      );
      await executor.execute(
        companyId: 'co1',
        branchId: 'b1',
        warehouseId: 'w1',
        plan: plan,
        existingUnits: units,
        fileName: 'أصناف.csv',
      );
      expect(inventory.movements.single.movementType,
          StockMovementType.adjustmentOut);
      expect(inventory.movements.single.quantity, -75);
    });

    test('التنفيذ: تجاهل الكميات ← مفيش حركة للصنف الموجود', () async {
      final _RecordingInventory inventory = _RecordingInventory();
      final SupabaseProductImportExecutor executor =
          SupabaseProductImportExecutor(
        products: _RecordingProducts(),
        units: _RecordingUnits(existing: units),
        inventory: inventory,
      );
      await executor.execute(
        companyId: 'co1',
        branchId: 'b1',
        warehouseId: 'w1',
        plan: planFor(ImportQuantityMode.ignore),
        existingUnits: units,
        fileName: 'أصناف.csv',
      );
      expect(inventory.movements.single.productId, isNot('p1'));
      expect(inventory.movements.single.movementType,
          StockMovementType.openingBalance);
    });
  });

}

// -----------------------------------------------------------------------------
// بدائل تسجيل: بتسجّل اللي اتحفظ بدل ما تكلّم Supabase
// -----------------------------------------------------------------------------

/// كتالوج كبير في الذاكرة بيرجّع بس اللي بيتسأل عنه — زي القاعدة.
class _BigCatalogue implements ImportMatchSource {
  _BigCatalogue({required this.count}) {
    for (int i = 1; i <= count; i++) {
      _rows.add(_product(
        id: 'p$i',
        name: 'صنف $i',
        barcode: 'bc-${i.toString().padLeft(6, '0')}',
      ));
    }
  }

  final int count;
  final List<Product> _rows = <Product>[];
  final List<String> askedBarcodes = <String>[];
  final List<String> askedNames = <String>[];
  int requestCount = 0;

  /// رصيد افتراضي لكل صنف موجود (افتراضي صفر).
  final Map<String, double> stock = <String, double>{};
  int previousRuns = 0;

  @override
  Future<Map<String, double>> findStockQuantities({
    required String companyId,
    required String branchId,
    required Iterable<String> productIds,
  }) async {
    return <String, double>{
      for (final String id in productIds)
        if (stock.containsKey(id)) id: stock[id]!,
    };
  }

  @override
  Future<int> countPreviousRuns({
    required String companyId,
    required String fileName,
  }) async =>
      previousRuns;

  @override
  Future<List<Product>> findMatches({
    required String companyId,
    required Iterable<String> barcodes,
    required Iterable<String> names,
  }) async {
    requestCount++;
    final List<String> barcodeKeys = barcodes.toList(growable: false);
    final List<String> nameKeys = names.toList(growable: false);
    askedBarcodes.addAll(barcodeKeys);
    askedNames.addAll(nameKeys);
    final Set<String> barcodeSet = barcodeKeys.toSet();
    final Set<String> nameSet = nameKeys.toSet();
    return _rows
        .where((Product product) =>
            (product.barcode != null && barcodeSet.contains(product.barcode)) ||
            nameSet.contains(product.name))
        .toList(growable: false);
  }
}

class _RecordingProducts implements ProductRepository {
  final List<String> created = <String>[];
  final List<String> updated = <String>[];
  final List<String> deleted = <String>[];
  final List<Product> rows = <Product>[];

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
    double? minStock,
    String productType = 'standard',
    int cartonCapacity = 0,
  }) async {
    created.add(name);
    final Product product = _product(
      id: 'new-${created.length}',
      name: name,
      barcode: barcode,
      cost: costPrice,
      sale: sellingPrice,
      unitId: defaultUnitId,
    );
    rows.add(product);
    return product;
  }

  @override
  Future<void> deleteProduct(String productId) async {
    deleted.add(productId);
    rows.removeWhere((Product product) => product.id == productId);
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
    double? minStock,
    bool clearMinStock = false,
    bool? isActive,
    String? productType,
    int? cartonCapacity,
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
  _RecordingInventory({this.failOnCall});

  /// رقم الاستدعاء اللي بيفشل (يبدأ من 1)، عشان نجرّب فشل في نص الاستيراد.
  final int? failOnCall;
  int calls = 0;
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
    calls++;
    if (failOnCall == calls) {
      throw const InventoryException(type: InventoryFailureType.network);
    }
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


/// xlsx مصغّر بيتولد هنا، عشان نجرّب الشكلين اللي بيطلعوا من برامج مختلفة:
/// مسار شيت مطلق (openpyxl) أو نسبي (Excel)، ونصوص inline أو sharedStrings.
Uint8List _buildXlsx({
  required bool absoluteTarget,
  required bool inlineStrings,
}) {
  const String ns =
      'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const String relNs =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

  final String workbook = '<workbook xmlns="$ns" '
      'xmlns:r="$relNs"><sheets>'
      '<sheet name="S1" sheetId="1" state="visible" r:id="rId1"/>'
      '</sheets></workbook>';
  final String rels = '<Relationships xmlns="http://schemas.openxmlformats.org/'
      'package/2006/relationships">'
      '<Relationship Id="rId1" Type="$relNs/worksheet" '
      'Target="${absoluteTarget ? '/xl/worksheets/sheet1.xml' : 'worksheets/sheet1.xml'}"/>'
      '</Relationships>';

  String cell(String ref, String text, {int sharedIndex = 0}) {
    if (inlineStrings) {
      return '<c r="$ref" t="inlineStr"><is><t>$text</t></is></c>';
    }
    return '<c r="$ref" t="s"><v>$sharedIndex</v></c>';
  }

  String number(String ref, String value) =>
      '<c r="$ref"><v>$value</v></c>';

  final String sheet = '<worksheet xmlns="$ns"><sheetData>'
      '<row r="1">${cell('A1', 'الاسم', sharedIndex: 0)}'
      '${cell('B1', 'الوحدة', sharedIndex: 1)}'
      '${cell('C1', 'سعر البيع', sharedIndex: 2)}</row>'
      '<row r="2">${cell('A2', 'شاي العروسة', sharedIndex: 3)}'
      '${cell('B2', 'قطعة', sharedIndex: 4)}'
      '${number('C2', '25.5')}</row>'
      '</sheetData></worksheet>';

  final String shared = '<sst xmlns="$ns" count="5" uniqueCount="5">'
      '<si><t>الاسم</t></si><si><t>الوحدة</t></si><si><t>سعر البيع</t></si>'
      '<si><t>شاي العروسة</t></si><si><t>قطعة</t></si></sst>';

  final Archive archive = Archive();
  void add(String name, String content) {
    final List<int> bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/'
      'package/2006/content-types"/>');
  add('xl/workbook.xml', workbook);
  add('xl/_rels/workbook.xml.rels', rels);
  add('xl/worksheets/sheet1.xml', sheet);
  if (!inlineStrings) add('xl/sharedStrings.xml', shared);

  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

/// خطة صفين جدد، عشان نتأكد إن الاستيراد بيوقف عند أول رفض سقف.
class ProductImporterForTest {
  const ProductImporterForTest();

  ImportPlan plan() => const ProductImportPlanner().buildPlan(
        table: _table('الاسم,الوحدة,سعر البيع,التكلفة,الباركود,الكمية\n'
            'صنف أ,قطعة,10,8,,1\n'
            'صنف ب,قطعة,20,15,,2\n'),
        mapping: guessMapping(<String>[
          'الاسم',
          'الوحدة',
          'سعر البيع',
          'التكلفة',
          'الباركود',
          'الكمية',
        ]),
        existingProducts: const <Product>[],
        existingUnits: const <Unit>[],
        updateExisting: false,
      );
}

/// بيرفض الإضافة بسقف الباقة بنفس شكل السيرفر: hint = PLAN_LIMIT:products.
class _PlanLimitProducts extends _RecordingProducts {
  int attempts = 0;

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
    double? minStock,
    String productType = 'standard',
    int cartonCapacity = 0,
  }) async {
    attempts++;
    throw ProductException(
      type: ProductFailureType.unknown,
      cause: const PostgrestException(
        message: 'باقة basic تسمح بحد أقصى 500 منتجًا، ولديك 1122 بالفعل.',
        code: '23514',
        hint: 'PLAN_LIMIT:products',
      ),
    );
  }
}
