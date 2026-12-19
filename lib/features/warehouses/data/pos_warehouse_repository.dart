// lib/features/warehouses/data/pos_warehouse_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/logger.dart';
import '../../warehouse_transfer/domain/entities/warehouse_option.dart';

/// قراءة واختيار المخزن اللي نقطة البيع بتشتغل عليه.
///
/// المخزون بقى لكل مخزن (`warehouse_balances`)، فالشاشات لازم تعرف مخزنها قبل
/// ما تسأل عن رصيد. الدوال الجديدة (`set_sale_warehouse`,
/// `set_stock_count_warehouse`) لسه ممكن مش موجودة على قاعدة قديمة — كل نداء
/// بيرجع `false` بهدوء في الحالة دي والتطبيق بيكمل على السلوك القديم.
class PosWarehouseRepository {
  PosWarehouseRepository(this._db);

  final SupabaseClient _db;

  /// المخازن الرئيسية النشطة للفرع، مع علامة الافتراضي.
  ///
  /// `is_default` اتضاف مع ميجريشن المخازن (202612191000)؛ لو القاعدة لسه
  /// قديمة الاستعلام بيرجع خطأ عمود، فبنعيد من غيره والمخزن الأقدم بيبقى
  /// الافتراضي — نفس قاعدة القاعدة نفسها.
  Future<List<WarehouseOption>> listBranchWarehouses({
    required String companyId,
    required String branchId,
  }) async {
    final List<Map<String, dynamic>> rows;
    try {
      rows = await _db
          .from('warehouses')
          .select('id, name, kind, branch_id, is_default, created_at')
          .eq('company_id', companyId)
          .eq('branch_id', branchId)
          .eq('kind', 'main')
          .eq('is_active', true)
          .order('created_at', ascending: true);
    } on PostgrestException catch (error) {
      AppLogger.warning(
        'warehouses.is_default is not available yet (${error.code}); '
        'falling back to the oldest main warehouse.',
      );
      final List<Map<String, dynamic>> plain = await _db
          .from('warehouses')
          .select('id, name, kind, branch_id, created_at')
          .eq('company_id', companyId)
          .eq('branch_id', branchId)
          .eq('kind', 'main')
          .eq('is_active', true)
          .order('created_at', ascending: true);
      return plain
          .map(WarehouseOption.fromMap)
          .toList(growable: false);
    }

    return rows.map(WarehouseOption.fromMap).toList(growable: false);
  }

  /// رصيد المخزن لكل صنف، مرة واحدة للشاشة.
  ///
  /// المصدر `warehouse_balances` — view على دفتر الحركات، فيها رصيد كل
  /// (مخزن، صنف). مفيش جدول رصيد موازي، فالرقم هنا هو نفس رقم الدفتر.
  ///
  /// لو الـview مش موجودة (قاعدة قديمة) بيرجع `null` عشان الشاشة ترجع
  /// لرصيد الفرع بدل ما تفضل فاضية.
  Future<Map<String, double>?> stockMap(String warehouseId) async {
    if (warehouseId.isEmpty) return null;
    try {
      final List<Map<String, dynamic>> rows = await _db
          .from('warehouse_balances')
          .select('product_id, quantity_on_hand')
          .eq('warehouse_id', warehouseId);
      return <String, double>{
        for (final Map<String, dynamic> row in rows)
          row['product_id'] as String:
              (row['quantity_on_hand'] as num?)?.toDouble() ?? 0,
      };
    } on PostgrestException catch (error) {
      AppLogger.warning(
        'warehouse_balances is not available yet (${error.code}); '
        'falling back to the branch balance.',
      );
      return null;
    }
  }

  /// تثبيت مخزن الفاتورة قبل تأكيدها. بترجع `false` لو الدالة لسه مش موجودة.
  Future<bool> setSaleWarehouse({
    required String saleId,
    required String warehouseId,
  }) async {
    try {
      await _db.rpc(
        'set_sale_warehouse',
        params: <String, dynamic>{
          'p_sale_id': saleId,
          'p_warehouse_id': warehouseId,
        },
      );
      return true;
    } on PostgrestException catch (error, stackTrace) {
      if (_isMissingFunction(error)) {
        AppLogger.warning(
          'set_sale_warehouse is not deployed yet; the sale keeps the '
          'branch default warehouse.',
        );
        return false;
      }
      AppLogger.error('تعذّر تثبيت مخزن الفاتورة', error, stackTrace);
      return false;
    }
  }

  /// تحويل جلسة الجرد لمخزن قبل ما تتقفل. بترجع `false` لو الدالة مش موجودة.
  Future<bool> setStockCountWarehouse({
    required String sessionId,
    required String warehouseId,
  }) async {
    try {
      await _db.rpc(
        'set_stock_count_warehouse',
        params: <String, dynamic>{
          'p_session_id': sessionId,
          'p_warehouse_id': warehouseId,
        },
      );
      return true;
    } on PostgrestException catch (error, stackTrace) {
      if (_isMissingFunction(error)) {
        AppLogger.warning(
          'set_stock_count_warehouse is not deployed yet; the count stays '
          'on the branch balance.',
        );
        return false;
      }
      AppLogger.error('تعذّر تثبيت مخزن الجرد', error, stackTrace);
      rethrow;
    }
  }

  bool _isMissingFunction(PostgrestException error) {
    if (error.code == 'PGRST202' || error.code == 'PGRST203') return true;
    final String text = error.message.toLowerCase();
    return text.contains('could not find the function') ||
        text.contains('no function matches');
  }
}
