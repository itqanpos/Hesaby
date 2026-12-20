// lib/features/product_import/domain/services/product_import_planner.dart

import '../../../products/domain/entities/product.dart';
import '../../../products/domain/entities/unit.dart';
import '../entities/import_field.dart';
import '../entities/import_mapping.dart';
import '../entities/import_plan.dart';
import '../entities/parsed_table.dart';
import 'import_cell_reader.dart';

/// مفتاح مقارنة اسم الصنف: المسافات المتعددة و«أ/ا» و«ى/ي» و«ة/ه» مش فروق.
///
/// الاسم اللي بيتسجل في القاعدة بيفضل زي ما هو في الملف — المفتاح ده
/// للمطابقة بس.
String normalizeProductKey(String name) => normalizeArabicKey(name);

/// مفاتيح المطابقة اللي الملف بيسأل عنها: الباركود والاسم بعد التنضيف.
///
/// الاستيراد بيسأل القاعدة عن الأصناف دي بس — مش بيسحب كتالوج الشركة كله.
({List<String> barcodes, List<String> names}) collectMatchKeys({
  required ParsedTable table,
  required ImportMapping mapping,
}) {
  final Set<String> barcodes = <String>{};
  final Set<String> names = <String>{};
  final int? nameColumn = mapping.columnFor(ImportField.name);
  final int? barcodeColumn = mapping.columnFor(ImportField.barcode);
  for (int index = 0; index < table.rows.length; index++) {
    final List<String> raw = table.rows[index];
    final String? barcode = readBarcode(table.cell(raw, barcodeColumn));
    if (barcode != null) barcodes.add(barcode);
    final String name =
        table.cell(raw, nameColumn).replaceAll(RegExp(r'\s+'), ' ').trim();
    if (name.isNotEmpty) names.add(name);
  }
  return (
    barcodes: barcodes.toList(growable: false),
    names: names.toList(growable: false),
  );
}

/// بيحوّل ملف + ربط أعمدة لخطة كاملة قبل أي كتابة.
///
/// كل حكم على صف بيتاخد هنا، والشاشة بتعرضه قبل التأكيد. مفيش أي كتابة في
/// القاعدة من الكلاس ده.
class ProductImportPlanner {
  const ProductImportPlanner();

  ImportPlan buildPlan({
    required ParsedTable table,
    required ImportMapping mapping,
    required List<Product> existingProducts,
    required List<Unit> existingUnits,
    required bool updateExisting,
    Map<String, double> existingQuantities = const <String, double>{},
    ImportQuantityMode quantityMode = ImportQuantityMode.ignore,
  }) {
    final Map<String, Product> byBarcode = <String, Product>{};
    final Map<String, Product> byName = <String, Product>{};
    for (final Product product in existingProducts) {
      final String? barcode = product.barcode?.trim();
      if (barcode != null && barcode.isNotEmpty) {
        byBarcode.putIfAbsent(barcode, () => product);
      }
      byName.putIfAbsent(normalizeProductKey(product.name), () => product);
    }

    final Map<String, Unit> unitsByKey = <String, Unit>{
      for (final Unit unit in existingUnits)
        normalizeArabicKey(unit.name): unit,
    };

    // اسم الصنف → مكان صفه في الخطة. صف تاني بنفس الاسم بيبقى وحدة إضافية
    // على نفس الصنف، مش صف مكرر.
    final Map<String, int> primaryIndexByName = <String, int>{};
    final Map<String, int> seenBarcodes = <String, int>{};
    final Map<String, String> newUnits = <String, String>{};
    final List<ImportRow> rows = <ImportRow>[];

    for (int index = 0; index < table.rows.length; index++) {
      final List<String> raw = table.rows[index];
      final int rowNumber = ParsedTable.sheetRowNumber(index);

      final String name = table.cell(raw, mapping.columnFor(ImportField.name));
      final String unitName =
          table.cell(raw, mapping.columnFor(ImportField.unit));
      final String saleRaw =
          table.cell(raw, mapping.columnFor(ImportField.salePrice));
      final String costRaw =
          table.cell(raw, mapping.columnFor(ImportField.costPrice));
      final String barcodeRaw =
          table.cell(raw, mapping.columnFor(ImportField.barcode));
      final String quantityRaw =
          table.cell(raw, mapping.columnFor(ImportField.openingQuantity));
      final String factorRaw =
          table.cell(raw, mapping.columnFor(ImportField.conversionFactor));

      final bool allBlank = <String>[
        name,
        unitName,
        saleRaw,
        costRaw,
        barcodeRaw,
        quantityRaw,
        factorRaw,
      ].every((String value) => value.isEmpty);
      if (allBlank) {
        rows.add(ImportRow(
          rowNumber: rowNumber,
          status: ImportRowStatus.empty,
          name: '',
          unitName: '',
          salePrice: 0,
          costPrice: 0,
          openingQuantity: 0,
          problems: const <String>[],
          notes: const <String>[],
        ));
        continue;
      }

      final List<String> problems = <String>[];
      final List<String> notes = <String>[];

      final String cleanName = name.replaceAll(RegExp(r'\s+'), ' ').trim();
      final String nameKey = normalizeProductKey(cleanName);
      // التكرار جوه نفس الملف تحذير مش خطأ: الصف بيتجاهل ومفيش حاجة غلط
      // في بياناته. رسالة «سطر 2» على الصف التالت كانت بتتقري كأن رقم
      // السطر غلط، فبقى الكلام صريح: الصف ده مكرر لسطر كذا.
      final String cleanUnit = unitName.replaceAll(RegExp(r'\s+'), ' ').trim();

      // صف بنفس اسم صنف سابق = وحدة إضافية لنفس الصنف.
      final int? primaryIndex =
          nameKey.isEmpty ? null : primaryIndexByName[nameKey];
      if (primaryIndex != null) {
        final ImportRow primary = rows[primaryIndex];
        final CellAmount factor =
            readCellAmount(factorRaw, label: 'معامل التحويل');
        final CellAmount extraPrice = readCellAmount(saleRaw, label: 'سعر البيع');
        final CellAmount extraQty =
            readCellAmount(quantityRaw, label: 'الكمية الافتتاحية');

        final String unitKey = normalizeArabicKey(cleanUnit);
        final bool alreadyListed = primary.extraUnits.any((ImportUnitLine u) =>
            normalizeArabicKey(u.unitName) == unitKey);

        // نفس الاسم ونفس الوحدة الأساسية = صف مكرر حقيقي، مش وحدة إضافية.
        if (unitKey.isNotEmpty &&
            unitKey == normalizeArabicKey(primary.unitName)) {
          rows.add(ImportRow(
            rowNumber: rowNumber,
            status: ImportRowStatus.duplicate,
            name: cleanName,
            unitName: cleanUnit,
            salePrice: extraPrice.value ?? 0,
            costPrice: 0,
            openingQuantity: extraQty.value ?? 0,
            problems: const <String>[],
            notes: <String>[
              'الصف ده مكرر لسطر ${primary.rowNumber} في نفس الملف — '
                  'مش هيتضاف تاني',
            ],
            barcode: readBarcode(barcodeRaw),
          ));
          continue;
        }

        String? problem;
        if (cleanUnit.isEmpty) {
          problem = 'الوحدة فاضية';
        } else if (alreadyListed) {
          problem = 'الوحدة دي مكررة لنفس الصنف';
        } else if (factor.isBlank) {
          problem = 'معامل التحويل فاضي';
        } else if (factor.problem != null) {
          problem = factor.problem;
        } else if ((factor.value ?? 0) <= 0) {
          problem = 'معامل التحويل لازم يكون أكبر من صفر';
        }

        final List<String> primaryNotes = <String>[...primary.notes];
        if (problem != null) {
          primaryNotes.add('سطر $rowNumber: وحدة '
              '«${cleanUnit.isEmpty ? '—' : cleanUnit}» اتخطت — $problem');
        }
        if ((extraQty.value ?? 0) > 0) {
          primaryNotes.add('سطر $rowNumber: الكمية الافتتاحية بتتاخد من صف '
              'الوحدة الأساسية بس');
        }
        if (readBarcode(barcodeRaw) != null) {
          primaryNotes.add('سطر $rowNumber: الباركود بيتسجل من صف الوحدة '
              'الأساسية بس');
        }

        rows[primaryIndex] = primary.copyWith(
          notes: primaryNotes,
          extraUnits: <ImportUnitLine>[
            ...primary.extraUnits,
            ImportUnitLine(
              rowNumber: rowNumber,
              unitName: cleanUnit,
              conversionFactor: factor.value ?? 0,
              sellingPrice: extraPrice.problem == null
                  ? (extraPrice.value ?? 0)
                  : 0,
              problem: problem,
            ),
          ],
        );
        continue;
      }

      if (cleanName.isEmpty) {
        problems.add('الاسم فاضي');
      } else {
        primaryIndexByName[nameKey] = rows.length;
      }

      if (cleanUnit.isEmpty) problems.add('الوحدة فاضية');

      final CellAmount sale = readCellAmount(saleRaw, label: 'سعر البيع');
      if (sale.isBlank) {
        problems.add('سعر البيع فاضي');
      } else if (sale.problem != null) {
        problems.add(sale.problem!);
      }

      final CellAmount cost = readCellAmount(costRaw, label: 'التكلفة');
      if (cost.problem != null) {
        problems.add(cost.problem!);
      } else if (cost.isBlank) {
        notes.add('التكلفة فاضية — هتتسجل صفر');
      }

      final CellAmount quantity =
          readCellAmount(quantityRaw, label: 'الكمية الافتتاحية');
      if (quantity.problem != null) {
        problems.add(quantity.problem!);
      }

      final String? barcode = readBarcode(barcodeRaw);
      int? duplicateBarcodeRow;
      if (barcode != null) {
        if (seenBarcodes.containsKey(barcode)) {
          duplicateBarcodeRow = seenBarcodes[barcode];
        } else {
          seenBarcodes[barcode] = rowNumber;
        }
      }

      // المطابقة: الباركود الأول، وبعده الاسم.
      final Product? existing =
          (barcode != null ? byBarcode[barcode] : null) ??
              (nameKey.isEmpty ? null : byName[nameKey]);

      final double salePrice = sale.value ?? 0;
      final double costPrice = cost.value ?? 0;
      final double openingQuantity = quantity.value ?? 0;

      ImportRowStatus status;
      if (problems.isNotEmpty) {
        status = ImportRowStatus.error;
      } else if (duplicateBarcodeRow != null) {
        status = ImportRowStatus.duplicate;
      } else if (existing != null) {
        status = updateExisting
            ? ImportRowStatus.update
            : ImportRowStatus.duplicate;
      } else {
        status = ImportRowStatus.add;
      }

      // الكمية: الجديد بياخد رصيده الافتتاحي زي الأول. الموجود بيمشي على
      // قرار المستخدم — ومفيش قرار صامت: كل حالة ليها ملاحظة بتقول النتيجة.
      final double currentQuantity =
          existing == null ? 0 : (existingQuantities[existing.id] ?? 0);
      double quantityToWrite = 0;
      bool quantityIsOpening = false;
      if (status == ImportRowStatus.add) {
        if (openingQuantity > 0) {
          quantityToWrite = openingQuantity;
          quantityIsOpening = true;
        }
      } else if (status == ImportRowStatus.update && openingQuantity > 0) {
        switch (quantityMode) {
          case ImportQuantityMode.addToStock:
            quantityToWrite = openingQuantity;
            notes.add('الصنف موجود — الكمية هتتضاف للمخزون: '
                '+${_number(openingQuantity)}');
          case ImportQuantityMode.setActual:
            quantityToWrite = openingQuantity - currentQuantity;
            notes.add(
                'الصنف موجود — رصيده ${_number(currentQuantity)}، '
                'والملف بيقول ${_number(openingQuantity)}، '
                'الفرق ${_signed(quantityToWrite)}');
          case ImportQuantityMode.ignore:
            notes.add('الصنف موجود — الكمية مش هتتسجل (اخترت تجاهل)');
        }
      } else if (status == ImportRowStatus.duplicate) {
        if (duplicateBarcodeRow != null) {
          notes.add('الباركود ده مكرر لسطر $duplicateBarcodeRow في نفس '
              'الملف — الصف مش هيتضاف');
        }
        if (existing != null && openingQuantity > 0) {
          notes.add('الصنف موجود — مش هيتحدث، وكميته مش هتتسجل. '
              'شغّل «تحديث الأصناف الموجودة» لو عايز تسجلها');
        }
      }

      // معامل تحويل الوحدة الأساسية دايمًا 1 — أي رقم في الملف بيتخطى.
      final CellAmount baseFactor = readCellAmount(factorRaw, label: 'معامل التحويل');
      if (baseFactor.problem == null &&
          baseFactor.value != null &&
          (baseFactor.value! - 1).abs() > 0.000001) {
        notes.add('الوحدة الأساسية معاملها 1 دايمًا — الرقم '
            '${_number(baseFactor.value!)} في الملف اتخطى');
      }

      if (status != ImportRowStatus.error && cleanUnit.isNotEmpty) {
        final String unitKey = normalizeArabicKey(cleanUnit);
        if (!unitsByKey.containsKey(unitKey)) {
          newUnits.putIfAbsent(unitKey, () => cleanUnit);
        }
      }

      rows.add(ImportRow(
        rowNumber: rowNumber,
        status: status,
        name: cleanName,
        unitName: cleanUnit,
        salePrice: salePrice,
        costPrice: costPrice,
        openingQuantity: openingQuantity,
        barcode: barcode,
        problems: problems,
        notes: notes,
        existingProductId: existing?.id,
        existingQuantity: currentQuantity,
        quantityToWrite: quantityToWrite,
        quantityIsOpening: quantityIsOpening,
      ));
    }

    return ImportPlan(
      rows: rows,
      newUnits: newUnits.values.toList(growable: false),
      totalRows: table.rows.length,
    );
  }
}

/// رقم من غير كسور زايدة: 12 بدل 12.0.
String _number(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toString();
}

/// رقم بإشارة صريحة: +5 / -3 / 0.
String _signed(double value) {
  if (value > 0) return '+${_number(value)}';
  return _number(value);
}
