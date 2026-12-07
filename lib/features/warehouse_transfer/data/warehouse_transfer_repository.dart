// lib/features/warehouse_transfer/data/warehouse_transfer_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/logger.dart';
import '../domain/entities/warehouse_option.dart';

class WarehouseTransferException implements Exception {
  WarehouseTransferException(this.message, {this.cause});
  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

/// رسالة الخطأ اللي تطلع للكاشير. رسائل الدالة نفسها عربية وفيها الأرقام،
/// فبنمرّرها زي ما هي لو جاية من السيرفر.
String translateTransferError(Object error) {
  if (error is WarehouseTransferException) return error.message;
  if (error is PostgrestException) {
    final String message = error.message.trim();
    if (message.isNotEmpty) return message;
    return 'تعذّر إتمام التحويل';
  }
  return 'تعذّر إتمام التحويل';
}

class WarehouseTransferRepository {
  WarehouseTransferRepository(this._db);

  final SupabaseClient _db;

  /// المخازن الرئيسية للشركة.
  Future<List<WarehouseOption>> listMainWarehouses(String companyId) async {
    try {
      final dynamic res = await _db.rpc(
        'admin_list_warehouses',
        params: <String, dynamic>{'p_company_id': companyId},
      );
      final List<WarehouseOption> all = (res as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(WarehouseOption.fromMap)
          .toList(growable: false);
      return all.where((WarehouseOption w) => w.isMain).toList(growable: false);
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل المخازن', error, stackTrace);
      throw WarehouseTransferException(translateTransferError(error), cause: error);
    }
  }

  /// تحويل بين مخزنين. الدالة بتكتب transfer_out و transfer_in في ترانزاكشن
  /// واحدة، وبترفض قبل أي كتابة لو الكمية مش كافية.
  Future<Map<String, dynamic>> transfer({
    required String companyId,
    required String fromWarehouseId,
    required String toWarehouseId,
    required List<Map<String, dynamic>> items,
    String? notes,
  }) async {
    try {
      final dynamic res = await _db.rpc(
        'transfer_stock',
        params: <String, dynamic>{
          'p_company_id': companyId,
          'p_from_warehouse_id': fromWarehouseId,
          'p_to_warehouse_id': toWarehouseId,
          'p_items': items,
          'p_notes': notes,
        },
      );
      return (res as Map<String, dynamic>?) ?? <String, dynamic>{};
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر تحويل المخزون', error, stackTrace);
      throw WarehouseTransferException(translateTransferError(error), cause: error);
    }
  }
}
