// lib/features/warehouses/data/warehouse_admin_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/logger.dart';
import '../../warehouse_transfer/domain/entities/warehouse_option.dart';

class WarehouseAdminException implements Exception {
  WarehouseAdminException(this.message, {this.cause});
  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

/// رسالة الخطأ اللي تطلع للمستخدم. رسائل `create_warehouse` عربية وفيها اسم
/// المخزن، فبنمرّرها زي ما هي لو جاية من السيرفر.
String translateWarehouseError(Object error) {
  if (error is WarehouseAdminException) return error.message;
  if (error is PostgrestException) {
    final String message = error.message.trim();
    if (message.isNotEmpty) return message;
    return 'تعذّر حفظ المخزن';
  }
  return 'تعذّر حفظ المخزن';
}

/// إنشاء مخزن — الواجهة اللي الديالوج بيتعامل معاها، عشان الاختبارات ما
/// تحتاجش عميل Supabase حقيقي.
abstract interface class WarehouseCreator {
  Future<WarehouseOption> createWarehouse({
    required String companyId,
    required String branchId,
    required String name,
  });
}

/// المخازن: قراءة كل مخازن الشركة، وإنشاء مخزن رئيسي في فرع.
///
/// الإنشاء بيمر على `create_warehouse`: دالة security definer بتتأكد من
/// الصلاحية ومن إن الفرع تابع للشركة، وبتضيف `kind = 'main'`، وبترفض الاسم
/// المكرر جوه نفس الفرع.
class WarehouseAdminRepository implements WarehouseCreator {
  WarehouseAdminRepository(this._db);

  final SupabaseClient _db;

  Future<List<WarehouseOption>> listWarehouses(String companyId) async {
    try {
      final dynamic res = await _db.rpc(
        'admin_list_warehouses',
        params: <String, dynamic>{'p_company_id': companyId},
      );
      return (res as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(WarehouseOption.fromMap)
          .toList(growable: false);
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل المخازن', error, stackTrace);
      throw WarehouseAdminException(
        translateWarehouseError(error),
        cause: error,
      );
    }
  }

  @override
  Future<WarehouseOption> createWarehouse({
    required String companyId,
    required String branchId,
    required String name,
  }) async {
    try {
      final dynamic res = await _db.rpc(
        'create_warehouse',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_branch_id': branchId,
          'p_name': name,
        },
      );
      final Map<String, dynamic> map =
          (res as Map<String, dynamic>?) ?? <String, dynamic>{};
      return WarehouseOption(
        id: (map['warehouse_id'] as String?) ?? '',
        name: (map['name'] as String?) ?? name,
        kind: (map['kind'] as String?) ?? 'main',
        branchId: (map['branch_id'] as String?) ?? branchId,
      );
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر إضافة المخزن', error, stackTrace);
      throw WarehouseAdminException(
        translateWarehouseError(error),
        cause: error,
      );
    }
  }
}
