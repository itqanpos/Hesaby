// lib/features/assistant/data/assistant_repository.dart
//
// الاستعلامين اللي مالهمش تقرير جاهز في التطبيق، بيتنادوا من الدوال اللي
// في القاعدة (نفس مصدر الأرقام اللي التقارير بتقرا منه):
//   • report_rep_sales   — مبيعات كل مندوب في فترة.
//   • report_collections — تحصيلات الشركة في فترة.

import 'package:supabase_flutter/supabase_flutter.dart';


/// صف واحد من `report_rep_sales`.
class RepSalesRow {
  const RepSalesRow({
    required this.salesRepId,
    required this.repName,
    required this.total,
    required this.count,
  });

  final String? salesRepId;
  final String repName;
  final double total;
  final int count;
}

/// إجمالي التحصيلات في فترة.
class CollectionsResult {
  const CollectionsResult({required this.total, required this.count});

  final double total;
  final int count;
}

class AssistantRepository {
  AssistantRepository(this._client);

  final SupabaseClient? _client;

  SupabaseClient _require() {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw StateError('Supabase is not configured.');
    }
    return client;
  }

  Future<List<RepSalesRow>> repSales({
    required String companyId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    final dynamic result = await _require().rpc(
      'report_rep_sales',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_from_date': _date(fromDate),
        'p_to_date': _date(toDate),
      },
    );
    final List<dynamic> rows = result is List ? result : const <dynamic>[];
    return rows.map((dynamic raw) {
      final Map<String, dynamic> row = Map<String, dynamic>.from(raw as Map);
      return RepSalesRow(
        salesRepId: row['sales_rep_id'] as String?,
        repName: (row['rep_name'] as String?) ?? 'بدون مندوب',
        total: (row['sales_total'] as num?)?.toDouble() ?? 0,
        count: (row['sales_count'] as num?)?.toInt() ?? 0,
      );
    }).toList(growable: false);
  }

  Future<CollectionsResult> collections({
    required String companyId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    final dynamic result = await _require().rpc(
      'report_collections',
      params: <String, dynamic>{
        'p_company_id': companyId,
        'p_from_date': _date(fromDate),
        'p_to_date': _date(toDate),
      },
    );
    final List<dynamic> rows = result is List ? result : const <dynamic>[];
    if (rows.isEmpty) {
      return const CollectionsResult(total: 0, count: 0);
    }
    final Map<String, dynamic> row = Map<String, dynamic>.from(rows.first as Map);
    return CollectionsResult(
      total: (row['collections_total'] as num?)?.toDouble() ?? 0,
      count: (row['collections_count'] as num?)?.toInt() ?? 0,
    );
  }

  static String? _date(DateTime? value) {
    if (value == null) return null;
    final String m = value.month.toString().padLeft(2, '0');
    final String d = value.day.toString().padLeft(2, '0');
    return '${value.year}-$m-$d';
  }
}
