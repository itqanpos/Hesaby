// lib/features/product_import/data/services/supabase_import_match_source.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../products/domain/entities/product.dart';
import '../../domain/services/import_match_source.dart';

/// مطابقة الأصناف الموجودة من القاعدة: بالباركود وبالاسم، على دفعات.
///
/// الكتالوج مش بيتسحب في الذاكرة. كل طلب بيسأل عن مجموعة مفاتيح محدودة
/// (باركود أو اسم) طالعة من الملف نفسه، فحجم الشغل بيكبر مع حجم الملف مش
/// مع حجم كتالوج الشركة.
class SupabaseImportMatchSource implements ImportMatchSource {
  const SupabaseImportMatchSource({this.client, this.batchSize = 100});

  /// عميل جاهز — الاختبارات بتمرّره بدل `Supabase.instance`.
  final SupabaseClient? client;

  /// عدد المفاتيح في الطلب الواحد.
  final int batchSize;

  /// الأعمدة اللي المطابقة محتاجاها بس. سحب صفوف الأصناف كاملة هنا كان
  /// بيكسر شاشة الاستيراد على كتالوج كبير، ومش محتاجينه.
  static const String _columns =
      'id,name,barcode,default_unit_id,selling_price,cost_price,is_active';

  @override
  Future<List<Product>> findMatches({
    required String companyId,
    required Iterable<String> barcodes,
    required Iterable<String> names,
  }) async {
    final SupabaseClient supabase = client ?? Supabase.instance.client;
    final Map<String, Product> found = <String, Product>{};

    for (final List<String> batch in _batches(_clean(barcodes))) {
      final List<Map<String, dynamic>> rows = await supabase
          .from('products')
          .select(_columns)
          .eq('company_id', companyId)
          .eq('is_active', true)
          .inFilter('barcode', batch);
      _collect(rows, companyId, found);
    }

    for (final List<String> batch in _batches(_clean(names))) {
      final List<Map<String, dynamic>> rows = await supabase
          .from('products')
          .select(_columns)
          .eq('company_id', companyId)
          .eq('is_active', true)
          .inFilter('name', batch);
      _collect(rows, companyId, found);
    }

    return found.values.toList(growable: false);
  }

  @override
  Future<Map<String, double>> findStockQuantities({
    required String companyId,
    required String branchId,
    required Iterable<String> productIds,
  }) async {
    final SupabaseClient supabase = client ?? Supabase.instance.client;
    final Map<String, double> out = <String, double>{};
    for (final List<String> batch in _batches(_clean(productIds))) {
      final List<Map<String, dynamic>> rows = await supabase
          .from('inventory_balances')
          .select('product_id,quantity_on_hand')
          .eq('company_id', companyId)
          .eq('branch_id', branchId)
          .inFilter('product_id', batch);
      for (final Map<String, dynamic> row in rows) {
        final Object? id = row['product_id'];
        if (id is String && id.isNotEmpty) {
          out[id] = _number(row['quantity_on_hand']);
        }
      }
    }
    return out;
  }

  @override
  Future<int> countPreviousRuns({
    required String companyId,
    required String fileName,
  }) async {
    final SupabaseClient supabase = client ?? Supabase.instance.client;
    final PostgrestResponse<dynamic> res = await supabase
        .from('stock_movements')
        .select('id')
        .eq('company_id', companyId)
        .eq('notes', 'استيراد من $fileName')
        .count(CountOption.exact);
    return res.count;
  }

  /// بينضّف المفاتيح: فاضي ومكرر لآخر. ترتيب أول ظهور محفوظ عشان الطلبات
  /// تبقى ثابتة في الاختبارات.
  static List<String> _clean(Iterable<String> keys) {
    final Set<String> seen = <String>{};
    final List<String> out = <String>[];
    for (final String key in keys) {
      final String trimmed = key.trim();
      if (trimmed.isEmpty) continue;
      if (seen.add(trimmed)) out.add(trimmed);
    }
    return out;
  }

  List<List<String>> _batches(List<String> keys) {
    final int size = batchSize < 1 ? 1 : batchSize;
    final List<List<String>> out = <List<String>>[];
    for (int start = 0; start < keys.length; start += size) {
      final int end = start + size > keys.length ? keys.length : start + size;
      out.add(keys.sublist(start, end));
    }
    return out;
  }

  /// تحويل متسامح: المطابقة محتاجة المعرّف والاسم والباركود بس، فأي صف
  /// ناقص عمود مش بيرمي استثناء ويكسر الشاشة.
  static void _collect(
    List<Map<String, dynamic>> rows,
    String companyId,
    Map<String, Product> into,
  ) {
    for (final Map<String, dynamic> row in rows) {
      final Object? id = row['id'];
      final Object? name = row['name'];
      if (id is! String || id.isEmpty) continue;
      if (name is! String || name.isEmpty) continue;
      if (into.containsKey(id)) continue;
      final Object? barcode = row['barcode'];
      final Object? unitId = row['default_unit_id'];
      final DateTime epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      into[id] = Product(
        id: id,
        companyId: companyId,
        defaultUnitId: unitId is String ? unitId : '',
        name: name,
        costPrice: _number(row['cost_price']),
        sellingPrice: _number(row['selling_price']),
        isActive: row['is_active'] != false,
        barcode: barcode is String && barcode.isNotEmpty ? barcode : null,
        createdAt: epoch,
        updatedAt: epoch,
      );
    }
  }

  /// PostgREST بيرجّع `numeric` كنص عشان الدقة، فبنتعامل مع الاتنين.
  static double _number(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }
}
