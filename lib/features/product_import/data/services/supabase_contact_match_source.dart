// lib/features/product_import/data/services/supabase_contact_match_source.dart

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/contact_import.dart';
import '../../domain/services/contact_match_source.dart';

/// مطابقة العملاء/الموردين من القاعدة، على دفعات، وبأعمدة المطابقة بس.
class SupabaseContactMatchSource implements ContactMatchSource {
  const SupabaseContactMatchSource({this.client, this.batchSize = 100});

  final SupabaseClient? client;
  final int batchSize;

  @override
  Future<List<ExistingContact>> findMatches({
    required ContactImportKind kind,
    required String companyId,
    required Iterable<String> phones,
    required Iterable<String> names,
  }) async {
    final SupabaseClient supabase = client ?? Supabase.instance.client;
    final String table =
        kind == ContactImportKind.customer ? 'customers' : 'suppliers';
    final String columns = kind == ContactImportKind.customer
        ? 'id,name,phone,balance'
        : 'id,name,phone';

    final Map<String, ExistingContact> found = <String, ExistingContact>{};

    for (final List<String> batch in _batches(_clean(phones))) {
      final List<Map<String, dynamic>> rows = await supabase
          .from(table)
          .select(columns)
          .eq('company_id', companyId)
          .inFilter('phone', batch);
      _collect(rows, found);
    }

    for (final List<String> batch in _batches(_clean(names))) {
      final List<Map<String, dynamic>> rows = await supabase
          .from(table)
          .select(columns)
          .eq('company_id', companyId)
          .inFilter('name', batch);
      _collect(rows, found);
    }

    return found.values.toList(growable: false);
  }

  @override
  Future<int> countPreviousRuns({
    required ContactImportKind kind,
    required String companyId,
    required String fileName,
  }) async {
    final SupabaseClient supabase = client ?? Supabase.instance.client;
    final String table =
        kind == ContactImportKind.customer ? 'customers' : 'suppliers';
    final PostgrestResponse<dynamic> res = await supabase
        .from(table)
        .select('id')
        .eq('company_id', companyId)
        .eq('notes', 'استيراد من $fileName')
        .count(CountOption.exact);
    return res.count;
  }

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

  static void _collect(
    List<Map<String, dynamic>> rows,
    Map<String, ExistingContact> into,
  ) {
    for (final Map<String, dynamic> row in rows) {
      final Object? id = row['id'];
      final Object? name = row['name'];
      if (id is! String || id.isEmpty) continue;
      if (name is! String || name.isEmpty) continue;
      if (into.containsKey(id)) continue;
      final Object? phone = row['phone'];
      final Object? balance = row['balance'];
      into[id] = ExistingContact(
        id: id,
        name: name,
        phone: phone is String && phone.isNotEmpty ? phone : null,
        balance: balance is num
            ? balance.toDouble()
            : (balance is String ? double.tryParse(balance) ?? 0 : 0),
      );
    }
  }
}

/// كتابة الرصيد الافتتاحي للعميل كتسوية رصيد.
///
/// `customer_balance_adjustments` هو اللي `apply_customer_balance_adjustment`
/// بيسمع عليه، فبيحدّث `customers.balance` ويدخل في `customer_balance_expected`.
class SupabaseContactBalanceWriter implements ContactBalanceWriter {
  const SupabaseContactBalanceWriter({this.client});

  final SupabaseClient? client;

  @override
  Future<void> addCustomerBalance({
    required String companyId,
    required String customerId,
    required double amount,
    required String reason,
    required String notes,
  }) async {
    final SupabaseClient supabase = client ?? Supabase.instance.client;
    // `.select().single()` مقصود: الإدخال من غير قراءة راجعة بيعدّي بنجاح
    // حتى لو الصف مااتكتبش، والتطبيق كان بيقول «تم» والرصيد صفر. لو الصف
    // مش راجع، الاستثناء بيظهر للمستخدم بدل نجاح كاذب.
    await supabase
        .from('customer_balance_adjustments')
        .insert(<String, dynamic>{
          'company_id': companyId,
          'customer_id': customerId,
          'amount': amount,
          'reason': reason,
          'notes': notes,
        })
        .select('id')
        .single();
  }
}
