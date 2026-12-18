// lib/features/product_import/domain/entities/import_plan.dart

import 'package:equatable/equatable.dart';

/// مصير كل صف في الملف قبل أي كتابة.
enum ImportRowStatus {
  /// صنف جديد هيتضاف.
  add,

  /// صنف موجود، والمستخدم اختار تحديثه.
  update,

  /// صنف موجود والمستخدم مش مختار التحديث — هيتخطى.
  duplicate,

  /// فيه مشكلة بتمنع كتابة الصف.
  error,

  /// صف فاضي في الملف.
  empty,
}

/// صف واحد بعد التفسير والتحقق.
class ImportRow extends Equatable {
  const ImportRow({
    required this.rowNumber,
    required this.status,
    required this.name,
    required this.unitName,
    required this.salePrice,
    required this.costPrice,
    required this.openingQuantity,
    required this.problems,
    required this.notes,
    this.barcode,
    this.existingProductId,
  });

  /// رقم الصف زي ما هو في Excel (العناوين سطر 1).
  final int rowNumber;

  final ImportRowStatus status;
  final String name;
  final String unitName;
  final double salePrice;
  final double costPrice;
  final double openingQuantity;
  final String? barcode;

  /// سبب المنع بالعربي، سطر لكل سبب. فاضي لو الصف سليم.
  final List<String> problems;

  /// حاجات مش بتمنع الكتابة، بس لازم تتقال قبل التأكيد.
  final List<String> notes;

  /// الصنف الموجود اللي الصف ده بيشاور عليه، لو فيه.
  final String? existingProductId;

  bool get isWritable =>
      status == ImportRowStatus.add || status == ImportRowStatus.update;

  bool get hasProblem => problems.isNotEmpty;

  @override
  List<Object?> get props => <Object?>[
        rowNumber,
        status,
        name,
        unitName,
        salePrice,
        costPrice,
        openingQuantity,
        barcode,
        problems,
        notes,
        existingProductId,
      ];
}

/// خطة الاستيراد كاملة: كل صف بمصيره، وأسماء الوحدات اللي هتتعمل.
class ImportPlan extends Equatable {
  const ImportPlan({
    required this.rows,
    required this.newUnits,
    required this.totalRows,
  });

  final List<ImportRow> rows;

  /// أسماء وحدات مش موجودة في الشركة وهتتعمل وقت الاستيراد.
  final List<String> newUnits;

  /// عدد صفوف البيانات في الملف، بما فيها الفاضي والمكرر.
  final int totalRows;

  int _count(ImportRowStatus status) =>
      rows.where((ImportRow r) => r.status == status).length;

  int get addCount => _count(ImportRowStatus.add);
  int get updateCount => _count(ImportRowStatus.update);
  int get duplicateCount => _count(ImportRowStatus.duplicate);
  int get errorCount => _count(ImportRowStatus.error);
  int get emptyCount => _count(ImportRowStatus.empty);

  /// عدد حركات المخزون اللي هتتكتب: صف جديد بكمية افتتاحية موجبة.
  int get movementCount => rows
      .where((ImportRow r) =>
          r.status == ImportRowStatus.add && r.openingQuantity > 0)
      .length;

  int get noteCount =>
      rows.where((ImportRow r) => r.notes.isNotEmpty).length;

  /// عدد الأصناف اللي هتتكتب فعلاً (جديد + تحديث).
  int get writeCount => addCount + updateCount;

  bool get canImport => writeCount > 0;

  List<ImportRow> get errorRows => rows
      .where((ImportRow r) => r.status == ImportRowStatus.error)
      .toList(growable: false);

  List<ImportRow> get noteRows =>
      rows.where((ImportRow r) => r.notes.isNotEmpty).toList(growable: false);

  @override
  List<Object?> get props => <Object?>[rows, newUnits, totalRows];
}

/// نتيجة التنفيذ بعد التأكيد.
class ImportExecutionResult extends Equatable {
  const ImportExecutionResult({
    required this.added,
    required this.updated,
    required this.failures,
  });

  final int added;
  final int updated;
  final List<ImportFailure> failures;

  int get failed => failures.length;

  @override
  List<Object?> get props => <Object?>[added, updated, failures];
}

class ImportFailure extends Equatable {
  const ImportFailure({required this.rowNumber, required this.message});

  final int rowNumber;
  final String message;

  @override
  List<Object?> get props => <Object?>[rowNumber, message];
}

/// خطأ بيمنع الاستيراد كله (ملف مش مقروء، مفيش شركة، ...).
class ImportException implements Exception {
  const ImportException(this.message);

  final String message;

  @override
  String toString() => message;
}
