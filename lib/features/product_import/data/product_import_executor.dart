// lib/features/product_import/data/product_import_executor.dart

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../inventory/domain/entities/stock_movement.dart';
import '../../inventory/domain/repositories/inventory_repository.dart';
import '../../products/domain/entities/product.dart';
import '../../products/domain/entities/product_unit.dart';
import '../../products/domain/entities/unit.dart';
import '../../products/domain/repositories/product_repository.dart';
import '../../products/domain/repositories/unit_repository.dart';
import '../domain/entities/import_mapping.dart';
import 'import_error_text.dart';
import '../domain/entities/import_plan.dart';

/// كتابة الخطة على القاعدة بعد تأكيد المستخدم.
abstract interface class ProductImportExecutor {
  Future<ImportExecutionResult> execute({
    required String companyId,
    required String branchId,
    required String? warehouseId,
    required ImportPlan plan,
    required List<Unit> existingUnits,
    required String fileName,
    void Function(int done, int total)? onProgress,
  });
}

/// التنفيذ على Supabase: وحدات ناقصة ← أصناف ← حركة مخزون افتتاحية.
///
/// الترتيب مقصود: الصنف بيتكتب الأول وبعده الحركة، عشان لو الحركة فشلت
/// الصنف يفضل موجود بكمية صفر بدل ما تبقى حركة على صنف مش موجود.
class SupabaseProductImportExecutor implements ProductImportExecutor {
  SupabaseProductImportExecutor({
    required ProductRepository products,
    required UnitRepository units,
    required InventoryRepository inventory,
  })  : _products = products,
        _units = units,
        _inventory = inventory;

  final ProductRepository _products;
  final UnitRepository _units;
  final InventoryRepository _inventory;

  @override
  Future<ImportExecutionResult> execute({
    required String companyId,
    required String branchId,
    required String? warehouseId,
    required ImportPlan plan,
    required List<Unit> existingUnits,
    required String fileName,
    void Function(int done, int total)? onProgress,
  }) async {
    final List<ImportRow> writable =
        plan.rows.where((ImportRow row) => row.isWritable).toList();
    final Map<String, Unit> unitCache = <String, Unit>{
      for (final Unit unit in existingUnits)
        normalizeArabicKey(unit.name): unit,
    };
    final List<ImportFailure> failures = <ImportFailure>[];
    int added = 0;
    int updated = 0;

    for (int index = 0; index < writable.length; index++) {
      final ImportRow row = writable[index];
      try {
        final Unit unit = await _resolveUnit(
          companyId: companyId,
          name: row.unitName,
          cache: unitCache,
        );

        if (row.status == ImportRowStatus.update) {
          final String? productId = row.existingProductId;
          if (productId == null) {
            throw const ImportException('الصنف الموجود مش معروف.');
          }
          final Product updatedProduct = await _products.updateProduct(
            productId: productId,
            defaultUnitId: unit.id,
            costPrice: row.costPrice,
            sellingPrice: row.salePrice,
            barcode: row.barcode,
          );
          // وحدات الصنف: بتتقرأ الحالية وتتحدث بدل ما تتكرر.
          await _syncUnits(
            companyId: companyId,
            product: updatedProduct,
            baseUnit: unit,
            row: row,
            unitCache: unitCache,
            failures: failures,
          );
          updated++;
          // كمية الصنف الموجود: المستخدم اختار في شاشة التأكيد، فبنكتب الحركة
          // اللي طلعها المخطط (إضافة، أو تسوية بالفرق). صفر = مفيش حركة.
          if (row.quantityToWrite != 0) {
            try {
              await _inventory.recordMovement(
                companyId: companyId,
                branchId: branchId,
                warehouseId: warehouseId,
                productId: productId,
                movementType: row.quantityToWrite > 0
                    ? StockMovementType.adjustmentIn
                    : StockMovementType.adjustmentOut,
                quantity: row.quantityToWrite,
                unitId: unit.id,
                unitCost: row.quantityToWrite > 0 ? row.costPrice : null,
                notes: 'استيراد من $fileName',
              );
            } catch (error) {
              failures.add(ImportFailure(
                rowNumber: row.rowNumber,
                message: 'الصنف اتحدث بس الكمية ما اتسجلتش: '
                    '${_shortMessage(error)}',
              ));
            }
          }
        } else {
          final Product product = await _products.createProduct(
            companyId: companyId,
            name: row.name,
            defaultUnitId: unit.id,
            costPrice: row.costPrice,
            sellingPrice: row.salePrice,
            barcode: row.barcode,
          );
          // وحدات الصنف الإضافية — بعد ما الصنف اتخلق.
          await _syncUnits(
            companyId: companyId,
            product: product,
            baseUnit: unit,
            row: row,
            unitCache: unitCache,
            failures: failures,
          );
          if (row.quantityToWrite > 0) {
            try {
              await _inventory.recordMovement(
                companyId: companyId,
                branchId: branchId,
                warehouseId: warehouseId,
                productId: product.id,
                movementType: StockMovementType.openingBalance,
                quantity: row.quantityToWrite,
                unitId: unit.id,
                unitCost: row.costPrice,
                notes: 'استيراد من $fileName',
              );
            } catch (error) {
              // الصف مبيتسابش نص مكتوب: الصنف اللي لسه اتخلق بيتشال تاني،
              // عشان الصف يفضل «مش متسجل» ويترجع يتعمل لوحده في إعادة
              // المحاولة. لو المسح نفسه فشل، بنقول ده صريح في الخطأ.
              final bool discarded = await _discardProduct(product.id);
              failures.add(ImportFailure(
                rowNumber: row.rowNumber,
                message: discarded
                    ? 'الحركة ما اتسجلتش — الصنف اتشال تاني: '
                        '${_shortMessage(error)}'
                    : 'الحركة ما اتسجلتش والصنف سايب بلا كمية — '
                        'امسحه أو راجع حركات المخزون',
              ));
              onProgress?.call(index + 1, writable.length);
              continue;
            }
          }
          added++;
        }
      } catch (error) {
        // سقف الباقة مش خطأ في صف واحد: كل الصفوف هتفشل بنفس السبب، فبنوقف
        // الاستيراد كله ونعرض رسالة السيرفر العربية بدل ما نكررها 100 مرة.
        final PlanLimitError? limit = PlanLimitError.from(_causeOf(error));
        if (limit != null) {
          throw ImportException(limit.message);
        }
        failures.add(ImportFailure(
          rowNumber: row.rowNumber,
          message: 'مش قادر أحفظ الصف: ${_shortMessage(error)}',
        ));
      }
      onProgress?.call(index + 1, writable.length);
    }

    return ImportExecutionResult(
      added: added,
      updated: updated,
      failures: failures,
    );
  }

  /// بيسجّل وحدات الصنف الإضافية في `product_units`.
  ///
  /// للتحديث: بيقرا وحدات الصنف الحالية ويحدّث المعامل/السعر بدل ما يضيف
  /// صفوف مكررة (القاعدة بترفض التكرار بـ`product_units_product_unit_unique`).
  /// الوحدة الأساسية بتتخطى دايمًا — التريجر `trg_product_units_check_not_base`
  /// بيرفض أي صف ليها.
  Future<void> _syncUnits({
    required String companyId,
    required Product product,
    required Unit baseUnit,
    required ImportRow row,
    required Map<String, Unit> unitCache,
    required List<ImportFailure> failures,
  }) async {
    final List<ImportUnitLine> lines = row.writableExtraUnits;
    if (lines.isEmpty) return;

    Map<String, ProductUnit> existingByUnit = <String, ProductUnit>{};
    if (row.status == ImportRowStatus.update) {
      try {
        final List<ProductUnit> current =
            await _products.listProductUnits(product.id);
        existingByUnit = <String, ProductUnit>{
          for (final ProductUnit pu in current) pu.unitId: pu,
        };
      } catch (error) {
        failures.add(ImportFailure(
          rowNumber: row.rowNumber,
          message: 'الصنف اتحدث بس ما قدرتش أقرا وحداته الحالية: '
              '${_shortMessage(error)}',
        ));
        return;
      }
    }

    for (final ImportUnitLine line in lines) {
      try {
        final Unit unit = await _resolveUnit(
          companyId: companyId,
          name: line.unitName,
          cache: unitCache,
        );
        if (unit.id == baseUnit.id) continue;
        final double? price =
            line.sellingPrice > 0 ? line.sellingPrice : null;
        final ProductUnit? current = existingByUnit[unit.id];
        if (current != null) {
          await _products.updateProductUnit(
            productUnitId: current.id,
            conversionFactor: line.conversionFactor,
            sellingPrice: price,
          );
        } else {
          await _products.addProductUnit(
            productId: product.id,
            unitId: unit.id,
            conversionFactor: line.conversionFactor,
            sellingPrice: price,
          );
        }
      } catch (error) {
        final bool forbidden = _isPermissionError(error);
        failures.add(ImportFailure(
          rowNumber: line.rowNumber,
          message: forbidden
              ? 'مالكش صلاحية تسجيل وحدات الصنف — الاستيراد محتاج صلاحية '
                  'مدير أو أعلى.'
              : 'وحدة «${line.unitName}» ما اتسجلتش: ${_shortMessage(error)}',
        ));
      }
    }
  }

  /// خطأ صلاحيات من RLS (`product_units` لـowner/admin/manager بس).
  bool _isPermissionError(Object error) {
    if (error is PostgrestException) {
      if (error.code == '42501') return true;
      final String text = '${error.message} ${error.details ?? ''}';
      if (text.contains('row-level security')) return true;
    }
    return false;
  }

  /// بيمسح صنف لسه اتخلق في نفس الصف. بيرجع false لو المسح فشل.
  Future<bool> _discardProduct(String productId) async {
    try {
      await _products.deleteProduct(productId);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Unit> _resolveUnit({
    required String companyId,
    required String name,
    required Map<String, Unit> cache,
  }) async {
    final String key = normalizeArabicKey(name);
    final Unit? cached = cache[key];
    if (cached != null) return cached;

    try {
      final Unit created = await _units.createUnit(
        companyId: companyId,
        name: name,
      );
      cache[key] = created;
      return created;
    } on UnitException catch (error) {
      // الوحدة اتعملت من حد تاني بين القراءة والكتابة: بنقراها بدل ما نفشل.
      if (error.type == UnitFailureType.nameConflict) {
        final List<Unit> units = await _units.listUnits(companyId);
        for (final Unit unit in units) {
          if (normalizeArabicKey(unit.name) == key) {
            cache[key] = unit;
            return unit;
          }
        }
      }
      rethrow;
    }
  }

  /// الخطأ الأصلي جوه استثناء الطبقة اللي فوق.
  Object? _causeOf(Object error) {
    if (error is ProductException) return error.cause;
    if (error is InventoryException) return error.cause;
    if (error is UnitException) return error.cause;
    return error;
  }

  /// كود الخطأ في آخر الرسالة، عشان أي فشل جديد يتشخّص من الشاشة نفسها.
  String _codeOf(Object? cause) {
    if (cause is PostgrestException) {
      final String? code = cause.code;
      return code == null ? '' : ' ($code)';
    }
    return '';
  }

  String _shortMessage(Object error) {
    if (error is ImportException) return error.message;
    // خطأ سيرفر مش متصنّف: من غير الكود اللي جاي منه مفيش طريقة نعرف سببه
    // من على الجهاز، و«خطأ من السيرفر» لوحدها مش بتقول حاجة.
    if (error is PostgrestException) {
      return 'خطأ من السيرفر (${error.code ?? '?'})';
    }
    if (error is ProductException) {
      return switch (error.type) {
        ProductFailureType.barcodeConflict => 'الباركود مستخدم عند صنف تاني',
        ProductFailureType.skuConflict => 'الكود مستخدم عند صنف تاني',
        ProductFailureType.unauthorized => 'مالكش صلاحية تضيف صنف',
        ProductFailureType.network => 'الشبكة قطعت',
        _ => 'خطأ من السيرفر${_codeOf(error.cause)}',
      };
    }
    if (error is UnitException) {
      return switch (error.type) {
        UnitFailureType.unauthorized => 'مالكش صلاحية تضيف وحدة',
        UnitFailureType.nameConflict => 'الوحدة موجودة باسم تاني',
        _ => 'خطأ في الوحدة',
      };
    }
    if (error is InventoryException) {
      return 'الحركة ما اتسجلتش';
    }
    return 'خطأ غير متوقع';
  }
}
